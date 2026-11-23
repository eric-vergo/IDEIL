/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Types
import Ideil.Engine.Embedded.Requests
import Ideil.Engine.Embedded.Goals
import Ideil.Engine.Embedded.GoTo
import Ideil.Engine.Embedded.GoalHover
import Ideil.Engine.Embedded.CodeActions
import Ideil.Engine.Embedded.Tokens
import Ideil.Engine.Embedded.Completion
import Ideil.Engine.Embedded.Status
import Ideil.Engine.Embedded.Plugins
import Ideil.Engine.SrcPath
import Ideil.Rt.Interp.Env
import Ideil.Rt.Interp.Value
import Ideil.Rt.Interp.Eval
import Ideil.Rt.Permit
import Ideil.Kernel.Verify
import Std.Time

/-!
# Embedded engine

Elaborates in this process with `Lean.Language.Lean.process`, wrapped in
`Lean.Language.mkIncrementalProcessor` so unchanged prefixes (and an unchanged
header, i.e. the imported environment) are reused across `update`s. A header
change makes `process` re-import from scratch on its own.

Each version gets a *reporter*: a dedicated background task that walks the
snapshot tree in preorder, waiting on each child task, converting messages with
the same toolchain code the language server uses
(`Widget.msgToInteractiveDiagnostic` + `InteractiveDiagnostic.toDiagnostic`).
`diagnostics` and `status` only read refs the reporter fills.

Goal lookup reuses `Lean.Server.FileWorker.findGoalsAt?` on a synthetic
`EditableDocument`, and prints goals exactly like `$/lean/plainGoal`.
Editor requests (hover, structured goals, definition, references, rename,
outline, tokens, completion, declaration status, code actions) are in the
`Ideil.Engine.Embedded.*` modules; every new version cancels the in-flight ones.

## Main definitions

* `create`: the embedded engine.
* `startRun`, `reportTree`: one version's elaboration and its reporter.
* `interpDiags`: the `#eval` display through IDEiL's IR interpreter.
* `headerAgain`: the header's messages again when Lean's processor reused the header.
* `evalScratch`: the scratchpad.
* `importCount`: how often this process imported a header.

## Implementation notes

Imports come straight from the header (`setupImports`), without `lake setup-file`: the editor
resolves the project's search path itself before it creates the engine. The search path is
process-global, so the last `create` wins.

Imported environments are never freed in-process, so each header change keeps its memory; the
editor counts imports (`importCount`) and switches engines past a limit. The supervised engine
avoids the problem by replacing its worker instead.

## References

* `docs/design/engine-worker.md`: imports from the header only.
* `docs/design/engine-worker.md`: memory of repeated imports.
* `docs/design/engine-worker.md`: the `#eval` display.
* `docs/design/engine-worker.md`: what cancellation cannot stop.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Language Lean.Server

-- `DocState`, `ReportState`, `State` and `toEditableDocument` are in
-- `Ideil.Engine.Embedded.Requests` (shared with the request modules).

/-- The elaboration options, built as the language server builds a file worker's
(`Lean.Server.FileWorker.setupImports`): the project's options from Lake (`project`, the
`leanOptions` of the lakefile that `lake setup-file` reports), `Elab.async` on unless they set it,
`Elab.inServer` always. `IDEIL_ELAB_ASYNC=0` turns asynchronous elaboration off (one thread, the
old message order). Lean's kernel checks every declaration as it is elaborated, as in the language
server; a file that sets `debug.skipKernelTC` itself keeps its declarations from it, which only
the re-check after a save notices. -/
def elabOpts (project : LeanOptions := {}) : IO Options := do
  let opts := project.toOptions
  let opts := if (← IO.getEnv "IDEIL_ELAB_ASYNC") == some "0" then Elab.async.set opts false
    else Elab.async.setIfNotSet opts true
  -- Same as the language server: affects `#eval`, initializers, etc.
  let opts := Elab.inServer.set opts true
  return opts

/-- How many times this process has imported a header. Imported environments are never freed
in-process (the language server restarts its worker on a header change instead), so each new
import keeps its memory, about 0.4 GB for `Init` alone; `Ideil.UI.EngineBridge` switches to the
external engine past `IDEIL_EMBEDDED_MAX_IMPORTS`. -/
builtin_initialize importCount : IO.Ref Nat ← IO.mkRef 0

/-- Header callback: imports straight from the header, no `lake setup-file`. Counts the import
in `importCount` and runs `onImport` (the engine notes when the import started: `inputs`).
`plugins`: the project's plugin libraries (Lake's `plugins`), loaded by the
import as the language server's are when this process can host them, each once
(`Ideil.Engine.Embedded.Plugins`). -/
def setupImports (mod : Name) (opts : Options) (plugins : Array System.FilePath)
    (onImport : IO Unit) (stx : Elab.HeaderSyntax) :
    ProcessingT IO (Except Lean.Language.Lean.HeaderProcessedSnapshot
      Lean.Language.Lean.SetupImportsResult) := do
  -- `importModules` (via `withImporting`) resets the initializer flag when it
  -- finishes, so a second import in this process (header change, restart)
  -- needs it set again, as `Lean.Elab.runFrontend` sets it.
  unsafe Lean.enableInitializersExecution
  importCount.modify (· + 1)
  onImport
  let plugins ← takePlugins plugins
  return .ok {
    mainModuleName := mod
    isModule := stx.isModule
    imports := stx.imports
    opts
    plugins := plugins.map Lean.Plugin.ofFilePath
  }

/-- A fresh incremental processor for main module `mod`, with the project's options and
plugins (`create`); `onImport` runs as each import starts (`setupImports`). -/
def mkProcessor (mod : Name) (project : LeanOptions := {})
    (plugins : Array System.FilePath := #[]) (onImport : IO Unit := pure ()) :
    IO (Parser.InputContext → BaseIO Lean.InitialSnapshot) := do
  let opts ← elabOpts project
  Language.mkIncrementalProcessor (Language.Lean.process (setupImports mod opts plugins onImport))

-- `tagOf` and `convertMessages` (visible + tagged silent diagnostics) are in
-- `Ideil.Engine.Embedded.Status`, which `declStatus` shares.

/-- The 0-based line where a snapshot's reporting range starts, if it has one. -/
def rangeLine (text : FileMap) : SnapshotTask.ReportingRange → Option Nat
  | .some r => some (text.toPosition r.start).line.pred
  | _ => none

/-- Walks the tree in preorder, waiting on each child; stops once superseded. -/
partial def reportTree (st : State) (gen : Nat) (text : FileMap) (t : SnapshotTree) : IO Unit := do
  if (← st.report.get).gen != gen then return
  let (ds, silent) ← convertMessages text t.element.diagnostics.msgLog
  unless ds.isEmpty && silent.isEmpty do
    st.report.modify fun r =>
      if r.gen == gen then { r with diags := r.diags ++ ds, silent := r.silent ++ silent } else r
  for c in t.children do
    if (← st.report.get).gen != gen then return
    unless ← IO.hasFinished c.task do
      if let some l := rangeLine text c.reportingRange then
        st.report.modify fun r => if r.gen == gen then { r with progressLine := some l } else r
    let child ← IO.wait c.task
    reportTree st gen text child

/-- The header's messages again for a version whose header is unchanged. Lean's incremental
processor hands such a version the old header snapshots with the messages left out (it copies the
outer snapshot's empty log into the new leaf, not the old leaf's), so a deprecated import's
warning would vanish at the first edit after the header. A leaf the processor made afresh has an
info tree, a reused one none: the messages of a fresh one are kept with the header's text, and a
reused one with the same text gets them added to this generation's report. Waits for the header
to be processed (the reporter would wait for it first too). -/
def headerAgain (st : State) (gen : Nat) (text : FileMap) (snap : Lean.InitialSnapshot) :
    IO Unit := do
  let some ok := snap.result? | return
  let hdr := match snap.stx.getTailPos? with
    | some p => String.Pos.Raw.extract text.source 0 p
    | none => ""
  unless ← IO.hasFinished ok.processedSnap.task do
    st.report.modify fun r => if r.gen == gen then { r with progressLine := some 0 } else r
  let processed ← IO.wait ok.processedSnap.task
  if processed.result?.isNone then return
  let leaf ← IO.wait processed.metaSnap.task
  if leaf.infoTree?.isSome then
    let (ds, silent) ← convertMessages text leaf.diagnostics.msgLog
    st.headerDiags.set (hdr, ds, silent)
  else
    let (h, ds, silent) ← st.headerDiags.get
    if h == hdr && !(ds.isEmpty && silent.isEmpty) then
      st.report.modify fun r =>
        if r.gen == gen then { r with diags := r.diags ++ ds, silent := r.silent ++ silent }
        else r

/-! ### `#eval` through `Ideil.Rt.Interp`

After a version is fully reported, each `#eval t` is re-elaborated as
`def _ideil_interp_eval : String := Std.Format.pretty (repr (t))` (or `toString (t)` when `t`
has no `Repr`) in the command state *before* the `#eval` (so `open`s and namespaces apply),
and the IR of that declaration is run by `Ideil.Rt.Interp` with a fuel limit. When Lean's own
output on that line is the same text, its message is replaced by `interp: <value>`; otherwise
an `interp: <value>` info diagnostic is added on the `#eval` keyword. Anything the interpreter
does not support (IO, unknown externs, out of fuel) or that does not elaborate is skipped
silently. It is off unless the editor turned it on (`interpDisplay`, set by
`Ideil.UI.EngineBridge`), so `ideil-engine --diags` output stays Lean's own; `IDEIL_INTERP=off`
disables it in the editor too. -/

/-- Process-global switch for the `#eval` display; the editor sets it. -/
builtin_initialize interpDisplay : IO.Ref Bool ← IO.mkRef false

/-- The `#eval` display is on: the editor turned it on and `IDEIL_INTERP` is not `off`. -/
def interpEnabled : IO Bool := do
  return (← interpDisplay.get) && (← IO.getEnv "IDEIL_INTERP") != some "off"

/-- Elaborate `src` after command state `st`; the environment if it has no errors. -/
def elabAux (st : Elab.Command.State) (src : String) : IO (Option Environment) := do
  let inputCtx := Parser.mkInputContext src "<ideil-interp>"
  let st := { st with
    messages := {}
    scopes := st.scopes.map fun sc => { sc with opts := Elab.async.set sc.opts false } }
  let s ← Elab.IO.processCommands inputCtx {} st
  if (← IO.getEnv "IDEIL_INTERP_DEBUG").isSome then
    for m in s.commandState.messages.toList do IO.eprintln s!"interp elab: {← m.toString}"
  if s.commandState.messages.hasErrors then return none
  return some s.commandState.env

/-- Our interpreter's rendering of `#eval t`, if it fully supports it. -/
def interpEval (st : Elab.Command.State) (term : String) : IO (Option String) := do
  let n := `_ideil_interp_eval
  for wrap in [s!"Std.Format.pretty (repr ({term}))", s!"toString ({term})"] do
    if let some env ← elabAux st s!"def {n} : String := {wrap}\n" then
      return match Ideil.Rt.Interp.evalString env n { fuel := 2_000_000, maxDepth := 2000 } with
        | .ok v => some v
        | .error _ => none
  return none

/-- The `interp:` diagnostics for every `#eval` of a fully elaborated snapshot. -/
def interpDiags (snap : Lean.InitialSnapshot) (text : FileMap) (ds : Array Diagnostic) :
    IO (Array Diagnostic) := do
  let some parsed := snap.result? | return ds
  let some hps := parsed.processedSnap.get.result? | return ds
  let mut prev := hps.cmdState
  let mut cur := hps.firstCmdSnap.get
  let mut ds := ds
  repeat
    let stx := cur.stx
    if stx.getKind == ``Lean.Parser.Command.eval then
      if let (some p, some tp, some q) := (stx.getPos?, stx[1].getPos?, stx[1].getTailPos?) then
        let term := String.Pos.Raw.extract text.source tp q
        if let some v ← interpEval prev term then
          let pos := text.toPosition p
          let line := pos.line - 1
          let lean? := ds.findIdx? fun d =>
            d.severity == .info && d.range.start.line == line &&
              d.message.trimAscii.toString == v.trimAscii.toString
          match lean? with
          | some i => ds := ds.modify i fun d => { d with message := s!"interp: {v}" }
          | none =>
            let col := pos.column
            ds := ds.push { range := { start := ⟨line, col⟩, stop := ⟨line, col + 5⟩ },
                            severity := .info, message := s!"interp: {v}" }
    prev := cur.elabSnap.resultSnap.get.cmdState
    match cur.nextCmdSnap? with
    | some n => cur := n.get
    | none => break
  return ds

/-- Starts elaborating `text` as `version` of `path`: a new generation, the in-flight requests
cancelled, then (after the previous run returned) the processor and a reporter task. Returns at
once; `st.report.done` is set when the reporter finished. -/
def startRun (st : State) (path : System.FilePath) (version : Nat) (text : String) :
    IO Unit := do
  let gen ← st.genCounter.modifyGet fun g => (g + 1, g + 1)
  st.report.set { gen, done := false }
  -- superseded requests end with `requestCancelled` instead of burning CPU
  cancelInflight st
  let text := text.crlfToLf
  let uri ← pathToUri path
  let mod ← moduleFromDocumentUri uri
  let dm : DocumentMeta := {
    uri, mod, version, text := text.toFileMap, dependencyBuildMode := .never }
  let prev ← st.lastRun.get
  let prevImport ← st.lastImport.get
  -- Run the processor after the previous invocation returned (it is cheap:
  -- it only fast-forwards over reusable snapshots and spawns tasks) and after the previous
  -- run's import ended: a tab switch during an import must not start a second one.
  let run ← IO.mapTask (t := prev) (prio := .dedicated) fun _ => do
    let _ ← IO.wait prevImport
    try
      let snap ← (← st.processor.get) dm.mkInputContext
      st.doc.set (some { path, dmeta := dm, snap, gen })
      let _ ← IO.asTask (prio := .dedicated) do
        try
          headerAgain st gen dm.text snap
          reportTree st gen dm.text (toSnapshotTree snap)
        catch e =>
          st.lastError.set (some s!"reporter: {e}")
        if (← st.report.get).gen == gen && (← interpEnabled) then
          try
            let ds ← interpDiags snap dm.text (← st.report.get).diags
            st.report.modify fun r => if r.gen == gen then { r with diags := ds } else r
          catch e =>
            if (← IO.getEnv "IDEIL_INTERP_DEBUG").isSome then IO.eprintln s!"interp hook: {e}"
        -- the engine's statement that this version is checked: only here, at the end of a
        -- reporter that walked the whole tree
        let failed := (← st.lastError.get).isSome
        st.report.modify fun r =>
          if r.gen == gen then
            { r with done := true, finished := !failed, progressLine := none,
                     diags := sortDiagnostics r.diags }
          else r
      return snap.result?.map (·.processedSnap.task.map fun _ => ())
    catch e =>
      st.lastError.set (some s!"processor: {e}")
      st.report.modify fun r => if r.gen == gen then { r with done := true } else r
      return none
  st.lastRun.set (run.map fun _ => ())
  st.lastImport.set (run.bind fun
    | .ok (some header) => header
    | _ => .pure ())

/-- Mirrors `FileWorker.getInteractiveGoals` + `handlePlainGoal` (minus goal diffs). -/
def tacticGoals (d : DocState) (hoverPos : String.Pos.Raw) (timeoutMs : Nat) :
    IO (Option (Option Goals)) := do
  let doc ← toEditableDocument d
  let some rs? ← waitTimeout (FileWorker.findGoalsAt? doc hoverPos).task timeoutMs
    | return none
  let some rs := rs? | return some none
  let mut out := #[]
  for { ctxInfo := ci, tacticInfo := ti, useAfter, .. } in rs do
    let ci :=
      if useAfter then { ci with mctx := ti.mctxAfter } else { ci with mctx := ti.mctxBefore }
    let gs := List.toArray <| if useAfter then ti.goalsAfter else ti.goalsBefore
    let strs ← ci.runMetaM {} do
      gs.mapM fun g => return toString (← Widget.goalToInteractive g).pretty
    out := out ++ strs
  return some (some { goals := out })

/-- Mirrors `FileWorker.getInteractiveTermGoal`. -/
def termGoal (d : DocState) (hoverPos : String.Pos.Raw) (timeoutMs : Nat) :
    IO (Option Goals) := do
  let t := Language.Lean.findInfoTreeAtPos d.snap d.dmeta.text hoverPos (includeStop := true)
  let some (some infoTree) ← waitTimeout t timeoutMs | return none
  let some { ctx := ci, info := i@(Elab.Info.ofTermInfo ti), .. } := infoTree.termGoalAt? hoverPos
    | return none
  let ty ← ci.runMetaM i.lctx do
    instantiateMVars <| ti.expectedType?.getD (← Meta.inferType ti.expr)
  let lctx' := if ti.isBinder then i.lctx.pop else i.lctx
  let g ← ci.runMetaM lctx' do
    Widget.goalToInteractive (← Meta.mkFreshExprMVar ty).mvarId!
  return some { goals := #[toString g.pretty], isTermGoal := true }

/-- `Engine.goalsAt`: the tactic goals at `pos`, else the expected type of the term there; each
step waits up to the goal timeout. -/
def goalsAt (st : State) (pos : Pos) : IO (Option Goals) := do
  -- make sure the latest `update` has reached the processor
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let some d ← st.doc.get | return none
  let hoverPos := pos.toUtf8 d.dmeta.text
  try
    match ← tacticGoals d hoverPos st.goalTimeoutMs with
    | some (some g) => return some g
    | some none => termGoal d hoverPos st.goalTimeoutMs
    | none => return none
  catch e =>
    st.lastError.set (some s!"goalsAt: {e}")
    return none

/-- `Engine.waitIdle`: polls every 5 ms until the current version is fully reported. -/
def waitIdle (st : State) (timeoutMs : Nat) : IO Bool := do
  let deadline := (← IO.monoMsNow) + timeoutMs
  repeat
    if (← st.report.get).done then return true
    if (← IO.monoMsNow) ≥ deadline then return false
    IO.sleep 5
  return false

/-- The header environment and each command's environment of document `d`, once its version is
the one fully reported (all snapshot tasks have finished by then). -/
def elabResultOf (st : State) (d : DocState) : IO (Option Kernel.ElabResult) := do
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  let some parsed := d.snap.result? | return none
  let some hps := parsed.processedSnap.get.result? | return none
  let mut cmds : Array Kernel.CommandEnv := #[]
  let mut cur := hps.firstCmdSnap.get
  repeat
    let line := match cur.stx.getPos? with
      | some p => (d.dmeta.text.toPosition p).line - 1
      | none => 0
    cmds := cmds.push { line, env := cur.elabSnap.resultSnap.get.cmdState.env }
    match cur.nextCmdSnap? with
    | some n => cur := n.get
    | none => break
  return some { headerEnv := hps.cmdState.env, commands := cmds }

/-- `elabResultOf` the current document. -/
def elabResult (st : State) : IO (Option Kernel.ElabResult) := do
  let some d ← st.doc.get | return none
  elabResultOf st d

/-! ### Scratchpad

`evalScratch` elaborates the scratch text with `Elab.IO.processCommands` (as `elabAux` does for
the `#eval` display) in the command state after the last command of the current version, so
the file's `open`s, namespaces, variables and definitions are in scope; the header state when
the file has no command. Lean's messages are converted exactly like the file's (`convertMessages`)
with positions in the scratch text. `#eval` runs in this process (the worker when supervised):
the run is bounded by two goal timeouts, after which `scratchTimeoutMsg` is answered while the
task keeps running until the engine restarts (the supervised watchdog's stuck rule, Ctrl-R). -/

/-- The command state after the last command of the current, fully reported version (the header
state when the file has no command); `none` while elaborating or without a document. -/
def lastCmdState (st : State) : IO (Option Elab.Command.State) := do
  let some d ← st.doc.get | return none
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  let some parsed := d.snap.result? | return none
  let some hps := parsed.processedSnap.get.result? | return none
  let mut cs := hps.cmdState
  let mut cur := hps.firstCmdSnap.get
  repeat
    cs := cur.elabSnap.resultSnap.get.cmdState
    match cur.nextCmdSnap? with
    | some n => cur := n.get
    | none => break
  return some cs

/-- `Engine.evalScratch` (see the section above). -/
def evalScratch (st : State) (text : String) : IO (Array Diagnostic) := do
  -- the latest `update` reaches the processor, then the version finishes (one goal timeout)
  let _ ← waitTimeout (← st.lastRun.get) st.goalTimeoutMs
  let deadline := (← IO.monoMsNow) + st.goalTimeoutMs
  let mut cs? ← lastCmdState st
  while cs?.isNone && (← IO.monoMsNow) < deadline do
    IO.sleep 20
    cs? ← lastCmdState st
  let some cs := cs? | return #[scratchError scratchNotReadyMsg]
  let text := text.crlfToLf
  let inputCtx := Parser.mkInputContext text "<scratch>"
  let cs := { cs with
    messages := {}
    scopes := cs.scopes.map fun sc => { sc with opts := Elab.async.set sc.opts false } }
  let budget := 2 * st.goalTimeoutMs
  let task ← IO.asTask (prio := .dedicated) do
    let s ← Elab.IO.processCommands inputCtx {} cs
    let (ds, _) ← convertMessages text.toFileMap s.commandState.messages
    pure ds
  match ← waitTimeout task budget with
  | some (.ok ds) => return sortDiagnostics ds
  | some (.error e) => return #[scratchError s!"scratch: {e}"]
  | none => return #[scratchError (scratchTimeoutMsg budget)]

/-- The current time in ns since the Unix epoch (the clock file modification times use). -/
def nowNs : IO Nat :=
  return (← Std.Time.Timestamp.now).toNanosecondsSinceUnixEpoch.val.toNat

/-- A file's modification time (ns since the Unix epoch) and size; `none` when it cannot be
read. -/
def fileStamp (p : System.FilePath) : IO (Option (Nat × Nat)) := do
  try
    let m ← p.metadata
    return some (m.modified.sec.toNat * 1000000000 + m.modified.nsec.toNat, m.byteSize.toNat)
  catch _ => return none

/-- The modules whose `.olean` files are the toolchain's own (never rebuilt by a project): not
tracked by `inputs`. -/
def toolchainRoots : List Name := [`Init, `Std, `Lean, `Lake, `LeanSearchClient]

/-- The `.olean` files named by the messages of a header whose imports could not be loaded
("object file 'F' of module M does not exist"), as (module, file). -/
def missingObjects (msgs : List String) : Array (String × System.FilePath) := Id.run do
  let mut out := #[]
  for m in msgs do
    for part in (m.splitOn "object file '").drop 1 do
      match part.splitOn "' of module " with
      | file :: rest :: _ =>
        let mod := ((rest.splitOn " does not exist").headD "").trimAscii.toString
        out := out.push (mod, (file : System.FilePath))
      | _ => pure ()
  return out

/-- What a header whose imports could not be loaded looked for, outside the toolchain's library
(`sysLib`): for each module the header names, its `.olean` as the search path finds it now (with
its time and size when it exists, else as an absent file), or, when no entry of the search path
holds its package, the file it would be in each entry; and the files the header's messages name
as missing (`missingObjects`). Each absent file counts as changed once it appears, so a build that
finishes after the failed import is noticed by the next question about the inputs. -/
def listLookedFor (d : DocState) (msgs : List String) (sysLib : String) (importAt : Nat) :
    IO InputsBase := do
  let sp ← Lean.searchPathRef.get
  let mut files : Array InputFile := #[]
  let mut tainted? : Option String := none
  let absent (m : String) (path : System.FilePath) : InputFile :=
    { module := m, path, mtimeNs := 0, size := 0, absent := true }
  let named := (Lean.Elab.HeaderSyntax.imports ⟨d.snap.stx⟩ (includeInit := false)).map (·.module)
  for m in named do
    if toolchainRoots.contains m.getRoot then continue
    match ← sp.findWithExt "olean" m with
    | some path =>
      if path.toString.startsWith sysLib then continue
      match ← fileStamp path with
      | some (mtimeNs, size) =>
        if mtimeNs ≥ importAt && tainted?.isNone then tainted? := some (toString m)
        files := files.push { module := toString m, path, mtimeNs, size }
      | none => files := files.push (absent (toString m) path)
    | none =>
      for e in sp do
        if !e.toString.startsWith sysLib then
          files := files.push (absent (toString m) (Lean.modToFilePath e m "olean"))
  for (m, path) in missingObjects msgs do
    if !path.toString.startsWith sysLib && (← fileStamp path).isNone then
      files := files.push (absent m path)
  return { importAt, files, tainted? }

/-- The build products the finished header of `d` imported, outside the toolchain's library: each
module's `.olean` as the search path finds it now, with its modification time and size. A file
modified at or after `importAt` (the import's start) taints the list: the import may have read
either version. A header whose imports could not be loaded lists what it looked for
(`listLookedFor`). -/
def listInputs (d : DocState) (importAt : Nat) : IO InputsBase := do
  let some parsed := d.snap.result? | return { importAt }
  let sysLib := ((← Ideil.Rt.sysroot) / "lib" / "lean").toString
  let processed := parsed.processedSnap.get
  let some hps := processed.result? | do
    let msgs ← processed.diagnostics.msgLog.toList.mapM (·.data.toString)
    listLookedFor d msgs sysLib importAt
  let mut files : Array InputFile := #[]
  let mut tainted? : Option String := none
  for m in hps.cmdState.env.header.moduleNames do
    if toolchainRoots.contains m.getRoot then continue
    let some path ← (try some <$> Lean.findOLean m catch _ => pure none) | continue
    if path.toString.startsWith sysLib then continue
    match ← fileStamp path with
    | some (mtimeNs, size) =>
      if mtimeNs ≥ importAt && tainted?.isNone then tainted? := some (toString m)
      files := files.push { module := toString m, path, mtimeNs, size }
    | none => if tainted?.isNone then tainted? := some (toString m)
  return { importAt, files, tainted? }

/-- `Engine.inputs`: whether the `.olean` files the current, finished check imported are still
the ones on disk (`InputsState`). The list is made once per import (`listInputs`); every later call
is one `stat` per listed file. A file the import looked for and did not find (a header whose
imports could not be loaded) is listed as absent, and its appearance is a change. `untracked`
while elaborating or without a document. -/
def inputs (st : State) : IO InputsState := do
  let some d ← st.doc.get | return .untracked
  let r ← st.report.get
  unless r.finished && r.gen == d.gen do return .untracked
  let importAt ← st.importAt.get
  let base ← match ← st.inputsBase.get with
    | some b => if b.importAt == importAt then pure b else listInputs d importAt
    | none => listInputs d importAt
  st.inputsBase.set (some base)
  if let some m := base.tainted? then return .changed m
  for f in base.files do
    let now ← fileStamp f.path
    -- (a file the import looked for and did not find counts as changed once it is there)
    if f.absent then
      if now.isSome then return .changed f.module
    else if now != some (f.mtimeNs, f.size) then return .changed f.module
  return .unchanged (base.files.filter (!·.absent)).size

/-- Cancel all outstanding elaboration of `d` (in the background: `cancelRec`
walks the tree). Cancellation is cooperative: it stops elaboration at its next
`checkInterrupted`, but not interpreted `#eval` code that never returns to the
elaborator. -/
def cancelDoc (d : DocState) : IO Unit := do
  let _ ← IO.asTask (prio := .dedicated) do
    for t in (toSnapshotTree d.snap).children do t.cancelRec

private builtin_initialize initDone : IO.Ref Bool ← IO.mkRef false

/-- One-time process setup: search path and initializer execution. -/
def initProcess : IO Unit := do
  if ← initDone.get then return
  -- the root first: when it is not found the next engine start asks again
  Lean.initSearchPath (← Ideil.Rt.sysroot)
  if ← initDone.modifyGet (fun b => (b, true)) then return
  unsafe Lean.enableInitializersExecution

/-- `searchPath`: extra `.olean` roots (a Lake project's, from
`Ideil.Project.searchPath`), put before `LEAN_PATH` and the sysroot; the
search path is process-global, so the last `create` wins. `dynlibs` are
loaded once (precompiled modules of the project). `srcRoots`: source
directories of the project for go-to-definition (`Ideil.Engine.SrcPath.projectRoots`);
`LEAN_SRC_PATH` and the sysroot's `src/lean{/lake,}` are added around them. `options`: the
project's options from Lake (`elabOpts`); `plugins`: its plugin libraries (`setupImports`).
`permit`: the proof that workspace trust allows an engine for the folder whose files this engine
will elaborate (`Ideil.Rt.Permit.ask .engine`): an elaboration runs the file's code in this
process and loads the project's native code into it, so no embedded engine exists without it. -/
def create (permit : Ideil.Rt.Permit .engine) (goalTimeoutMs : Nat := 5000)
    (searchPath : Array System.FilePath := #[]) (dynlibs : Array System.FilePath := #[])
    (srcRoots : Array System.FilePath := #[]) (options : LeanOptions := {})
    (plugins : Array System.FilePath := #[]) :
    IO Engine := do
  initProcess
  unless searchPath.isEmpty do
    Lean.initSearchPath (← Ideil.Rt.sysroot) searchPath.toList
  for d in dynlibs do
    try permit.loadDynlib d catch _ => pure ()
  let importAt ← IO.mkRef 0
  let noteImport : IO Unit := do importAt.set (← nowNs)
  -- set by `shutdown`: a stopped engine never states a finished check
  let down ← IO.mkRef false
  let st : State := {
    processor := ← IO.mkRef (← mkProcessor `_root_ options plugins)
    importAt
    inputsBase := ← IO.mkRef none
    doc := ← IO.mkRef none
    report := ← IO.mkRef {}
    genCounter := ← IO.mkRef 0
    lastRun := ← IO.mkRef (.pure ())
    lastImport := ← IO.mkRef (.pure ())
    lastError := ← IO.mkRef none
    goalTimeoutMs
    inflight := ← IO.mkRef {}
    nextReq := ← IO.mkRef 0
    srcRoots := ← Ideil.Engine.SrcPath.roots srcRoots
    statusCache := ← IO.mkRef {}
    headerDiags := ← IO.mkRef ("", #[], #[])
  }
  let current : IO.Ref (Option (System.FilePath × Nat × String)) ← IO.mkRef none
  let run (path : System.FilePath) (version : Nat) (text : String) (fresh : Bool) : IO Unit := do
    if fresh then
      -- a fresh processor does not know the old snapshots: cancel them
      if let some d ← st.doc.get then cancelDoc d
      let mod ← moduleFromDocumentUri (← pathToUri path)
      st.processor.set (← mkProcessor mod options plugins noteImport)
    current.set (some (path, version, text))
    startRun st path version text
  return {
    openDoc := fun path text => run path 0 text (fresh := true)
    update := fun version text => do
      let some (path, _, _) ← current.get
        | throw <| .userError "Engine.update before openDoc"
      run path version text (fresh := false)
    status := do
      let r ← st.report.get
      let lastError ← st.lastError.get
      -- finished: the reporter of the current document's generation said so, and nothing failed
      let finished ← match ← st.doc.get, ← current.get with
        | some d, some (_, version, _) =>
          pure (if r.finished && r.gen == d.gen && lastError.isNone && !(← down.get) then
            some version else none)
        | _, _ => pure none
      return { busy := !r.done, progressLine := r.progressLine, lastError, label := "embedded",
               finished }
    inputs := inputs st
    diagnostics := return sortDiagnostics (← st.report.get).diags
    goalsAt := goalsAt st
    waitIdle := waitIdle st
    restart := do
      st.lastError.set none
      if let some (path, version, text) ← current.get then
        run path version text (fresh := true)
    shutdown := do
      down.set true
      if let some d ← st.doc.get then cancelDoc d
      st.genCounter.modify (· + 1)
      st.report.modify fun r => { r with gen := r.gen + 1000000, done := true }
    elabResult := elabResult st
    hoverAt := hoverAt st
    goalsStructuredAt := fun pos width spans => goalsStructuredAt st pos width spans
    definitionAt := definitionAt st
    referencesAt := referencesAt st
    renameAt := renameAt st
    symbols := symbols st
    semanticTokens := semanticTokens st
    completionsAt := fun pos maxItems resolveTop => completionsAt st pos maxItems resolveTop
    declStatus := declStatus st
    auditDecls := auditDecls st
    -- the on-save re-check on the in-process environment
    verify := fun checker timeoutMs => do
      let some d ← st.doc.get | return none
      let some r ← elabResultOf st d | return none
      let v ← Ideil.Kernel.Verify.check checker r.finalEnv timeoutMs
      -- what the export left out of this same version (no acceptance without knowing it)
      match ← Embedded.scopeOf st d with
      | some (judgedDecls, unjudged) => return some { v with judgedDecls, unjudged }
      | none =>
        return some { v with outcome := .error,
                             reason := "what the re-check leaves out of the file is not known" }
    hoverGoalTerm := fun pos g part line col width => hoverGoalTerm st pos g part line col width
    codeActionsAt := codeActionsAt st
    evalScratch := evalScratch st
  }

end Ideil.Engine.Embedded
