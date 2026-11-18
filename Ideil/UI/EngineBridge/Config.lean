/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import Ideil.Project.Trust
import Ideil.UI.KeyMap

/-!
# Engine kind, configuration and guards

Which engine a tab gets and how it is created: `EngineKind` (embedded, external, supervised),
the bridge's `Config`, the guards that move a file to another engine (`#eval`, the embedded
engine's import limit, a foreign toolchain: `guardEngine`, `kindFor`), `createEngine`, and
`realOr`, the path resolution the build and navigation answers share.

`createEngine` is where every engine starts, so it is where workspace trust is applied to the
engine (`engineAllowed`): in restricted mode it throws `Trust.refusal .engine` before anything
runs. The document hooks (`onOpen`, `onDocSwitched`) ask the same question first, so a restricted
tab is shown as having no engine instead of failing.

The bottom of the `EngineBridge` modules: it needs none of the others.

## Implementation notes

The guards exist because the embedded engine runs in the editor's own process: a runaway
`#eval` cannot be stopped there, imported environments are never freed, and the process can only
import `.olean`s of its own toolchain. The supervised engine runs the same code in a worker
process that a restart replaces, so only the toolchain guard applies to it.

## References

* `docs/design/engine-worker.md`, `docs/design/engine-worker.md`,
  `docs/design/engine-worker.md`: the guards.
-/

namespace Ideil.UI

open Ideil.Core

/-- Which engine serves a tab. -/
inductive EngineKind where
  /-- Lean's frontend in the editor's own process (`Engine.Embedded`). -/
  | embedded
  /-- `lean --server` of the project's toolchain, over LSP (`Engine.External`). -/
  | external
  /-- The embedded engine in an `ideil-engine --serve` worker (`Engine.Supervised`), the
  default of both shells. -/
  | supervised
deriving BEq, Inhabited, Repr

namespace EngineKind

/-- The kind's name, as `IDEIL_ENGINE` and the engine label spell it. -/
def name : EngineKind → String
  | .embedded => "embedded"
  | .external => "external"
  | .supervised => "supervised"

/-- The kind named `s` (`EngineKind.name`'s inverse). -/
def parse? : String → Option EngineKind
  | "embedded" => some .embedded
  | "external" => some .external
  | "supervised" => some .supervised
  | _ => none

end EngineKind

namespace EngineBridge

/-! ## Engine guards -/

/-- Whether the line `l` starts (after indentation) with `#eval`. -/
def lineHasEval (l : String) : Bool := (l.trimAsciiStart.copy).startsWith "#eval"

/-- Whether a line of `text` starts (after indentation) with `#eval`. -/
def hasEval (text : String) : Bool :=
  (text.splitOn "\n").any lineHasEval

/-- The `IDEIL_EVAL_GUARD=warn` message (the default), naming Restart Engine's key in the
terminal (`gui` false) or the GUI (`KeyMap.keyName`). -/
def evalWarnMessage (gui : Bool := false) : String :=
  s!"#eval runs inside the editor; a runaway #eval cannot be stopped by \
    {KeyMap.keyName gui .restartEngine} (IDEIL_EVAL_GUARD=external checks such a file with the \
    external engine)"

/-- The embedded engine may import at most this many headers in one process
(`IDEIL_EMBEDDED_MAX_IMPORTS`, default 4, 0 = no limit): every header change, tab switch to
another file and restart re-imports, and imported environments are never freed. -/
def maxImports : IO Nat :=
  return ((← IO.getEnv "IDEIL_EMBEDDED_MAX_IMPORTS").bind String.toNat?).getD 4

/-- The message when the embedded engine has imported `n` times, past `maxImports`. -/
def importGuardMessage (n : Nat) : String :=
  s!"Imports loaded {n} times (memory is not freed): \
    using the external engine (IDEIL_EMBEDDED_MAX_IMPORTS)"

/-- Why no engine may start for `path`: its project names no toolchain and elan gives none, or
one that is not installed (`Project.noEngineWhy?`); `none` when one may (a loose file too). -/
def toolchainRefusal? (path : System.FilePath) : IO (Option String) := do
  match ← Project.engineWorkspace? path with
  | some ws => Project.noEngineWhy? ws
  | none => return none

/--
Engine guards for the embedded and supervised engines, used by both mains and on every tab
switch. A project on another toolchain gets the external engine, without a message here: the
bridge says what that means once per project (`Engine.External.Limits.banner`). The embedded
engine past `maxImports` gets the external engine. A file with more than `IDEIL_EMBEDDED_MAX_LINES`
lines (default 10000, 0 = no limit) is opened with the external engine. A file with `#eval` follows
`IDEIL_EVAL_GUARD`: `warn` (default) stays embedded and says so once, `external` uses the
external engine (a deep recursion there aborts only a `lean` child, and Ctrl-R stops a runaway
loop), `off` says nothing; the supervised engine needs no warning. Returns the engine name to
use and a message for the message line. `lines?` is the file's text as the tab holds it, one
entry per line (a tab's `Buffer.lines`); without it the file is read from the disk.
-/
def guardEngine (name : String) (path : System.FilePath) (gui : Bool := false)
    (lines? : Option (Array String) := none) : IO (String × String) := do
  if name != "embedded" && name != "supervised" then return (name, "")
  -- a project on another toolchain has oleans this process (and the supervised worker, built
  -- with the same toolchain) cannot import: only the external engine works there; the
  -- workspace is the one of the file's package
  if let some ws ← Project.engineWorkspace? path then
    if ws.foreignToolchain?.isSome then return ("external", "")
  -- the supervised engine imports in its worker and frees that memory on every respawn,
  -- so the import cap is the embedded engine's only
  if name == "embedded" then
    let maxI ← maxImports
    let n ← Ideil.Engine.Embedded.importCount.get
    if maxI > 0 && n ≥ maxI then return ("external", importGuardMessage n)
  -- the tab's own lines when it has them (the file was read and decoded for it already)
  let text ← if lines?.isSome then pure "" else try Ideil.Rt.IO.readFile path catch _ => pure ""
  let maxLines := ((← IO.getEnv "IDEIL_EMBEDDED_MAX_LINES").bind String.toNat?).getD 10000
  -- (counted, not split: a large file is not made into a list of its lines here)
  let lines := match lines? with
    | some ls => ls.size
    | none => Ideil.Core.Buffer.newlines text + 1 - (if text.endsWith "\n" then 1 else 0)
  if maxLines > 0 && lines > maxLines then
    return ("external",
      s!"{lines} lines > IDEIL_EMBEDDED_MAX_LINES={maxLines}: using the external engine")
  let guard := (← IO.getEnv "IDEIL_EVAL_GUARD").getD "warn"
  let eval := match lines? with
    | some ls => ls.any lineHasEval
    | none => hasEval text
  if guard == "off" || !eval then return (name, "")
  if guard == "external" then
    return ("external",
      s!"File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps {name})")
  -- a runaway `#eval` in the worker dies with it on Ctrl-R: nothing to warn about
  if name == "supervised" then return (name, "")
  return (name, evalWarnMessage gui)

/-- The bridge's configuration, fixed for the run (from the command line and the environment). -/
structure Config where
  /-- The engine asked for (flag / `IDEIL_ENGINE`); each tab's engine is this after the
  guards (`kindFor`). -/
  kind : EngineKind := .embedded
  /-- Wait this long after the last edit before sending the text. -/
  debounceMs : Nat := 200
  /-- Delay before the one automatic restart after an external engine failure. -/
  autoRestartDelayMs : Nat := 1000
  /-- While elaboration runs longer than this, show its partial diagnostics. -/
  progressiveAfterMs : Nat := 1000
  /-- Diagnostics poll interval while the engine is idle (every tick while busy). -/
  idlePollMs : Nat := 500
  /-- How often (ms) the engines are asked whether the build products their checks imported are
  still the ones on disk (`Engine.inputs`); the active engine is also asked once before its
  document is reported checked, and every engine when a build ends. -/
  inputsPollMs : Nat := 2000
  /-- How long (ms) a round of questions about the inputs waits for an engine's answer. An engine
  that has not answered by then (its worker is stopped, or hangs) counts as unable to say: what
  it said is not confirmed, and the other engines' answers are not held up by it. -/
  inputsAnswerMs : Nat := 1500
  /-- How often (ms) the statements of the engines of the tabs that are not the followed one are
  read again from the engines themselves and the tabs' paths resolved again (`publish`), whatever
  happened: how long such a tab may keep its mark after its engine's process ended or began
  another run by itself, or after a link on its path was given another target. A change the
  bridge makes itself is published at the next poll. -/
  holdMs : Nat := 250
  /-- How many tracked build products (`Engine.InputsState.unchanged`'s count) the engines of the
  tabs that are not the followed one may be asked to look at in one round of questions about the
  inputs: the engines are asked in turn until their counts reach this, at least one a round, so
  with no more tracked files than this in all of them each is asked every round. -/
  inputsBudget : Nat := 20000
  /-- On-save verified re-check. -/
  checker : Kernel.Verify.Checker := .conLeche
  /-- The verified re-check's time bound, in ms. -/
  checkTimeoutMs : Nat := 30000
  /-- Who type-checks declarations in the embedded engine. -/
  kernel : Kernel.Route.Mode := .cpp
  /-- The GUI shell (its key names in the bridge's messages, `KeyMap.keyName`). -/
  gui : Bool := false
  /-- What makes an engine of a kind for a path in place of `createEngine`'s own starts (`none`:
  the product's engines). The gates around it are `createEngine`'s either way. For a caller that
  drives the bridge over engines of its own. -/
  spawn? : Option (EngineKind → System.FilePath → IO (Engine.Engine × Project.ProjectInfo)) :=
    none

/-- The engine for a tab on `path`: `cfg.kind` after `guardEngine`, plus its message; `lines?`
is the tab's text (`guardEngine`). -/
def kindFor (cfg : Config) (path : System.FilePath) (lines? : Option (Array String) := none) :
    IO (EngineKind × String) := do
  let (name, msg) ← guardEngine cfg.kind.name path cfg.gui lines?
  return ((EngineKind.parse? name).getD cfg.kind, msg)

/-- Workspace trust at the engine's start path: an engine may elaborate `path` (its Lake
workspace's root, else the loose file, is not in restricted mode: `Project.Trust.forWorkspace`). -/
def engineAllowed (path : System.FilePath) : IO Bool := do
  Project.Trust.lets (← Project.Trust.forWorkspace path) .engine

/-- The trust gate of an engine for `path`: the proof that workspace trust allows an engine there
now (`Ideil.Rt.Permit.ask .engine`, the process's trust decision), or the throw of
`Trust.refusal .engine`. Asked again (the path made canonical at that moment) before every start
of the engine's process, every restart and every text it elaborates, so a trusted folder replaced
by a link to an untrusted one runs nothing from then on; the starts themselves take the permit it
returns (`Engine.Supervised.State.gate`, `Engine.External.Config.gate`, `Engine.Embedded.create`),
so an engine start without this check does not compile. -/
def engineGate (path : System.FilePath) : IO (Ideil.Rt.Permit .engine) :=
  Ideil.Rt.Permit.ask .engine path

/-- Why the editor's own process must not elaborate a file of the project `info` describes with the
embedded engine: its imports bring precompiled libraries (Lake's plugins, `extern_lib`s) that a
process without the shared Lean runtime cannot load (`ProjectInfo.hostsPlugins`), so their code
would be interpreted, and Lean ends the whole process when interpreted code calls a function only
the compiled library defines. `precompiles`: the workspace has precompiled libraries
(`Project.workspacePrecompiles`), which counts when Lake's lookup of the file gave no answer (not
built yet), since the file's own libraries are then unknown. `none` when there is nothing to fear
(no such library, or a process that loads them). The supervised engine's worker takes the same
file safely: a stop ends the worker only. -/
def embeddedRefusal? (info : Project.ProjectInfo) (precompiles : Bool := false) :
    Option String :=
  if info.hostsPlugins then none else
  let libs := (info.setup?.map fun r => r.plugins.size + r.dynlibs.size).getD 0
  let unknown := precompiles && info.setup?.all (·.warning?.isSome)
  if libs == 0 && !unknown then none else
  some s!"the built-in engine cannot load this project's precompiled code inside IDEiL, \
    where running it could stop IDEiL; the supervised engine (IDEIL_ENGINE=supervised, the \
    default) checks this file"

/-- `createEngine` after its first check, whose permit (`permit`) the built-in engine and Lake's
lookup of the file take; the worker and server starts get their gate here. -/
private def createUngated (permit : Ideil.Rt.Permit .engine) (cfg : Config) (kind : EngineKind)
    (path : System.FilePath) : IO (Engine.Engine × Project.ProjectInfo) := do
  match kind with
  | .embedded =>
    -- show `#eval` results computed by `Ideil.Rt.Interp` (IDEIL_INTERP=off disables)
    Engine.Embedded.interpDisplay.set true
    let (eng, info) ← Project.createEmbedded permit path (skipKernelTC := cfg.kernel.skipsCpp)
    let precompiles ← match info.ws? with
      | some ws => Project.workspacePrecompiles ws
      | none => pure false
    if let some why := embeddedRefusal? info precompiles then
      eng.shutdown
      throw (IO.userError why)
    -- this engine runs in the app's process: the scratchpad refuses `#eval`
    -- (a runaway one would grow the app without a cap; `ideil-engine --engine embedded` keeps it)
    return ({ eng with evalScratch := Engine.guardEmbeddedScratch eng.evalScratch }, info)
  | .external => Project.createExternal permit path (gate := engineGate path)
  -- the worker shows `#eval` results the same way (`--interp`; it inherits IDEIL_INTERP)
  | .supervised =>
    Project.createSupervised permit path (skipKernelTC := cfg.kernel.skipsCpp) (interp := true)
      (gate := engineGate path)

/-- Create the engine of `kind` for `path`, Lake-project aware. Throws `Trust.refusal .engine`,
before anything runs, when `engineAllowed` says no; the engine asks the same gate
(`engineGate`) before every later start of its worker or server, before every restart and before
every text it is given to elaborate (`openDoc`, `update`).
`.supervised` throws when the worker cannot be started (`openOp` then falls back to embedded).
The embedded engine refuses a file whose
imports bring precompiled code it cannot load (`embeddedRefusal?`), before anything is elaborated:
it runs in the editor's own process. -/
def createEngine (cfg : Config) (kind : EngineKind) (path : System.FilePath) :
    IO (Engine.Engine × Project.ProjectInfo) := do
  let permit ← engineGate path
  let (eng, info) ← match cfg.spawn? with
    | some f => f kind path
    | none => createUngated permit cfg kind path
  -- a text given to an engine is elaborated (in IDEiL's own process for the built-in engine): a
  -- file reloaded after its folder was replaced by a link to an untrusted one is refused too
  return ({ eng with
    -- the document opened is asked about too: an engine is never handed a file of a folder that is
    -- restricted, whatever path the engine was made for
    openDoc := fun p t => do
      discard <| engineGate path
      discard <| engineGate p
      eng.openDoc p t
    update := fun v t => do discard <| engineGate path; eng.update v t
    restart := do discard <| engineGate path; eng.restart }, info)

/-- What differs while the embedded engine stands in for the supervised one, in the words of the
message below: Lean runs inside the editor's own process, which follows the shown tab (no engine
is kept for a hidden one), refuses `#eval` in the Scratchpad (`Engine.guardEmbeddedScratch`) and
ends with a crash of the file's code. -/
def embeddedDiffers : String :=
  "Lean runs inside the editor's own process: one file is checked at a time (a hidden tab is \
    checked again when shown), the Scratchpad runs no #eval, and a crash in a file's code ends the \
    editor"

/-- The message, said once, when the supervised engine cannot be started (`e`: why; for a terminal
editor with no worker beside it, as the one `scripts/bundle-app.sh` writes beside the app, that
`ideil-engine` was not found beside this program): which engine is used in its place and what
differs (`embeddedDiffers`). -/
def supervisedFallbackMessage (e : String) : String :=
  s!"Supervised engine unavailable ({(e.splitOn "\n").headD e}): using the embedded engine. \
    {embeddedDiffers}"

/-- The settings of the project of `path` that an engine reads once, when it is created, as one
number: the Lake workspace root of the file's package (none for a loose file) and every file of
the workspace's settings (`Project.settingsScan`: the `lean-toolchain`, `lakefile.lean`,
`lakefile.toml` and `lake-manifest.json` of the workspace's own folder and of every package Lake
has on local disk for it, a path dependency or a clone under `.lake/packages`), each with its
name, a hash of its text, its modification time and its size (a file the scan does not read is
told apart by those two alone). The texts are compared by a 64-bit hash that is not a
cryptographic one: two texts that differ give the same number with a chance of about one in
2⁶⁴, and nobody is defended against who makes such a pair on purpose. The bridge takes the
number before an engine is created and compares it with the present one on every round of
questions about the inputs: a statement of an engine created for other settings is not a verdict
of the project as it is. `0` for a loose file. -/
def settingsToken (path : System.FilePath) : IO UInt64 := do
  let ws? ← try Project.engineWorkspace? path (toolchain := false) catch _ => pure none
  let some ws := ws? | return 0
  let mut h : UInt64 := mixHash 7 (hash ws.root.toString)
  for f in ← Project.settingsScan ws.root do
    h := mixHash h (hash f.path.toString)
    -- (the text, not the file's time alone: a rewrite that keeps size and time is another text)
    h := mixHash h f.text
    -- (and its time and size, which still tell a file apart that the scan does not read)
    h := mixHash h (match f.stamp with
      | some (sec, nsec, size) => mixHash (hash sec) (mixHash (hash nsec) (hash size))
      | none => 1)
  -- never the loose file's number
  return if h == 0 then 1 else h

/-- `realPath`, or the path itself when that fails. -/
def realOr (p : System.FilePath) : IO System.FilePath :=
  try IO.FS.realPath p catch _ => pure p

end EngineBridge

end Ideil.UI
