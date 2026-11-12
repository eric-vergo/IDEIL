/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines

/-!
# Engine kind, configuration and guards

Which engine a tab gets and how it is created: `EngineKind` (embedded, external, supervised),
the bridge's `Config`, the guards that move a file to another engine (`#eval`, the embedded
engine's import limit, a foreign toolchain: `guardEngine`, `kindFor`), `createEngine`, and
`realOr`, the path resolution the build and navigation answers share.

The bottom of the `EngineBridge` modules: it needs none of the others.
-/

namespace Ideil.UI

open Ideil.Core

inductive EngineKind where
  | embedded
  | external
  /-- E4b: the embedded engine in an `ideil-engine --serve` worker (`Engine.Supervised`), the
  default of both shells. -/
  | supervised
deriving BEq, Inhabited, Repr

namespace EngineKind

def name : EngineKind → String
  | .embedded => "embedded"
  | .external => "external"
  | .supervised => "supervised"

def parse? : String → Option EngineKind
  | "embedded" => some .embedded
  | "external" => some .external
  | "supervised" => some .supervised
  | _ => none

end EngineKind

namespace EngineBridge

/-! ## Engine guards (moved from `Main.lean`, WP2-C) -/

/-- Whether a line of `text` starts (after indentation) with `#eval`. -/
def hasEval (text : String) : Bool :=
  (text.splitOn "\n").any fun l => (l.trimAsciiStart.copy).startsWith "#eval"

/-- The `IDEIL_EVAL_GUARD=warn` message (the default; docs/decisions/WP2-C-eval-guard-default.md). -/
def evalWarnMessage : String :=
  "#eval runs inside the editor; a runaway #eval cannot be stopped by Ctrl-R (IDEIL_EVAL_GUARD=external for the old behaviour)"

/-- F1a (QA5-17): the embedded engine may import at most this many headers in one process
(`IDEIL_EMBEDDED_MAX_IMPORTS`, default 4, 0 = no limit): every header change, tab switch to
another file and restart re-imports, and imported environments are never freed. -/
def maxImports : IO Nat := return ((← IO.getEnv "IDEIL_EMBEDDED_MAX_IMPORTS").bind String.toNat?).getD 4

def importGuardMessage (n : Nat) : String :=
  s!"Imports loaded {n} times (memory is not freed): using the external engine (IDEIL_EMBEDDED_MAX_IMPORTS)"

/-- F-A (QA6-A11): the message when `ws` is on a toolchain other than IDEiL's (the editor then
uses the external engine, which runs that toolchain's `lean`); `none` on IDEiL's own. -/
def foreignToolchainMessage? (ws : Project.Workspace) : Option String :=
  ws.foreignToolchain?.map fun t =>
    s!"Project toolchain {Project.Workspace.shortToolchain t} differs from IDEiL's {Project.Workspace.shortToolchain Project.ideilToolchain}: using the external engine"

/--
Engine guards for the embedded engine (docs/decisions/WP-08-eval-guard.md,
WP-08-memory-guard.md, WP2-C-eval-guard-default.md), used by both mains and on every tab
switch: a file with more than `IDEIL_EMBEDDED_MAX_LINES` lines (default 10000, 0 = no
limit; QA1-02) is opened with the external engine. A file with `#eval` follows
`IDEIL_EVAL_GUARD`: `warn` (default) stays embedded and says so once, `external` uses the
external engine (a deep recursion there aborts only a `lean` child, QA1-01, and Ctrl-R
stops a runaway loop, QA1-06), `off` says nothing. Returns the engine name to use and a
message for the message line.
-/
def guardEngine (name : String) (path : System.FilePath) : IO (String × String) := do
  if name != "embedded" && name != "supervised" then return (name, "")
  -- F-A (QA6-A11): a project on another toolchain has oleans this process (and the supervised
  -- worker, built with the same toolchain) cannot import: only the external engine works there
  if let some ws ← Project.engineWorkspace? path then  -- F-12 (QA8-112)
    if let some msg := foreignToolchainMessage? ws then return ("external", msg)
  -- E4b: the supervised engine imports in its worker and frees that memory on every respawn,
  -- so the import cap is the embedded engine's only
  if name == "embedded" then
    let maxI ← maxImports
    let n ← Ideil.Engine.Embedded.importCount.get
    if maxI > 0 && n ≥ maxI then return ("external", importGuardMessage n)
  let text ← try Ideil.Rt.IO.readFile path catch _ => pure ""
  let maxLines := ((← IO.getEnv "IDEIL_EMBEDDED_MAX_LINES").bind String.toNat?).getD 10000
  let lines := (text.splitOn "\n").length - (if text.endsWith "\n" then 1 else 0)
  if maxLines > 0 && lines > maxLines then
    return ("external", s!"{lines} lines > IDEIL_EMBEDDED_MAX_LINES={maxLines}: using the external engine")
  let guard := (← IO.getEnv "IDEIL_EVAL_GUARD").getD "warn"
  if guard == "off" || !hasEval text then return (name, "")
  if guard == "external" then
    return ("external", s!"File has #eval: using the external engine (IDEIL_EVAL_GUARD=off keeps {name})")  -- F-2 (QA6-216)
  -- E4b: a runaway `#eval` in the worker dies with it on Ctrl-R (QA1-06): nothing to warn about
  if name == "supervised" then return (name, "")
  return (name, evalWarnMessage)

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
  /-- On-save verified re-check (WP-07). -/
  checker : Kernel.Verify.Checker := .conLeche
  checkTimeoutMs : Nat := 30000
  /-- Who type-checks declarations in the embedded engine (WP-07). -/
  kernel : Kernel.Route.Mode := .cpp

/-- The engine for a tab on `path`: `cfg.kind` after `guardEngine`, plus its message. -/
def kindFor (cfg : Config) (path : System.FilePath) : IO (EngineKind × String) := do
  let (name, msg) ← guardEngine cfg.kind.name path
  return ((EngineKind.parse? name).getD cfg.kind, msg)

/-- Create the engine of `kind` for `path`, Lake-project aware (WP-05). `.supervised` throws
when the worker cannot be started (`openOp` then falls back to embedded). -/
def createEngine (cfg : Config) (kind : EngineKind) (path : System.FilePath) :
    IO (Engine.Engine × Project.ProjectInfo) := do
  match kind with
  | .embedded =>
    -- WP-11: show `#eval` results computed by `Ideil.Rt.Interp` (IDEIL_INTERP=off disables)
    Engine.Embedded.interpDisplay.set true
    let (eng, info) ← Project.createEmbedded path (skipKernelTC := cfg.kernel.skipsCpp)
    -- FV (QA7-502): this engine runs in the app's process: the scratchpad refuses `#eval`
    -- (a runaway one would grow the app without a cap; `ideil-engine --engine embedded` keeps it)
    return ({ eng with evalScratch := Engine.guardEmbeddedScratch eng.evalScratch }, info)
  | .external => Project.createExternal path
  -- E4b: the worker shows `#eval` results the same way (`--interp`; it inherits IDEIL_INTERP)
  | .supervised => Project.createSupervised path (skipKernelTC := cfg.kernel.skipsCpp) (interp := true)

/-- E4b: the message when the supervised engine cannot be started. -/
def supervisedFallbackMessage (e : String) : String :=
  s!"Supervised engine unavailable ({(e.splitOn "\n").headD e}): using the embedded engine"

/-- `realPath`, or the path itself when that fails. -/
def realOr (p : System.FilePath) : IO System.FilePath :=
  try IO.FS.realPath p catch _ => pure p

end EngineBridge

end Ideil.UI
