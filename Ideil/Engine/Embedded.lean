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
import Ideil.Core.Path
import Ideil.Kernel.Verify
import Std.Time

/-!
# Embedded engine

This engine elaborates in this process with `Lean.Language.Lean.process`, wrapped in
`Lean.Language.mkIncrementalProcessor`. Thus, `update`s use the unchanged prefixes again, and an
unchanged header (that is, the imported environment). After a change of the header, `process`
imports again from the start by itself.

Each version gets a *reporter*. This is a dedicated background task that walks the snapshot tree in
preorder and waits on each child task. It converts messages with the same toolchain code that the
language server uses (`Widget.msgToInteractiveDiagnostic` + `InteractiveDiagnostic.toDiagnostic`).
`diagnostics` and `status` only read refs that the reporter fills.

The goal lookup uses `Lean.Server.FileWorker.findGoalsAt?` on a synthetic `EditableDocument`, and
prints goals exactly as `$/lean/plainGoal` does. The editor requests are in the
`Ideil.Engine.Embedded.*` modules: hover, structured goals, definition, references, rename, outline,
tokens, completion, declaration status and code actions. Each new version cancels the requests that
are in progress.

## Main definitions

* `create`: the embedded engine.
* `startRun`, `reportTree`: the elaboration of one version, and its reporter.
* `interpDiags`: the `#eval` display through the IR interpreter of IDEiL.
* `headerAgain`: the messages of the header again, when the processor of Lean used the header again.
* `evalScratch`: the scratchpad.
* `importCount`: how often this process imported a header.

## Implementation notes

The imports come directly from the header (`setupImports`), without `lake setup-file`. The editor
resolves the search path of the project itself before it creates the engine. The search path is
global to the process, so the last `create` wins.

The process never frees imported environments. Thus, each change of the header keeps its memory. The
editor counts imports (`importCount`) and changes engines past a limit. The supervised engine does
not have this problem, because it replaces its worker.

## References

* `docs/design/engine-worker.md`: imports from the header only.
* `docs/design/engine-worker.md`: memory of repeated imports.
* `docs/design/engine-worker.md`: the `#eval` display.
* `docs/design/engine-worker.md`: what a cancellation cannot stop.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Language Lean.Server

-- `DocState`, `ReportState`, `State` and `toEditableDocument` are in
-- `Ideil.Engine.Embedded.Requests` (shared with the request modules).

/-- The elaboration options, built as the language server builds those of a file worker
(`Lean.Server.FileWorker.setupImports`):

* the options of the project from Lake (`project`, the `leanOptions` of the lakefile that
  `lake setup-file` reports);
* `Elab.async` on, unless the project options set it;
* `Elab.inServer`, always.

`IDEIL_ELAB_ASYNC=0` turns asynchronous elaboration off (one thread, with the message order of
synchronous elaboration). The kernel of Lean checks each declaration when it is elaborated, as in
the language server. If a file sets `debug.skipKernelTC` itself, its declarations do not go through
the kernel. Only the re-check after a save finds this. -/
def elabOpts (project : LeanOptions := {}) : IO Options := do
  let opts := project.toOptions
  let opts := if (← IO.getEnv "IDEIL_ELAB_ASYNC") == some "0" then Elab.async.set opts false
    else Elab.async.setIfNotSet opts true
  -- Same as the language server: affects `#eval`, initializers, etc.
  let opts := Elab.inServer.set opts true
  return opts

/-- The number of times that this process imported a header. The process never frees imported
environments (the language server restarts its worker on a change of the header instead). Thus, each
new import keeps its memory, about 0.4 GB for `Init` alone. `Ideil.UI.EngineBridge` changes to the
external engine past `IDEIL_EMBEDDED_MAX_IMPORTS`. -/
builtin_initialize importCount : IO.Ref Nat ← IO.mkRef 0

/-- The header callback. It imports directly from the header, without `lake setup-file`. It counts
the import in `importCount` and runs `onImport` (the engine records when the import started:
`inputs`). `plugins` are the plugin libraries of the project (the `plugins` of Lake). The import
loads them as the language server does when this process can host them, each one time
(`Ideil.Engine.Embedded.Plugins`). -/
def setupImports (mod : Name) (opts : Options) (plugins : Array System.FilePath)
    (importArts : NameMap ImportArtifacts) (onImport : IO Unit) (stx : Elab.HeaderSyntax) :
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
    importArts
  }

/-- A new incremental processor for the main module `mod`, with the options, plugins and build
products in Lake's artifact cache of the project (`create`). `onImport` runs when each import starts
(`setupImports`). -/
def mkProcessor (mod : Name) (project : LeanOptions := {})
    (plugins : Array System.FilePath := #[]) (importArts : NameMap ImportArtifacts := {})
    (onImport : IO Unit := pure ()) :
    IO (Parser.InputContext → BaseIO Lean.InitialSnapshot) := do
  let opts ← elabOpts project
  Language.mkIncrementalProcessor
    (Language.Lean.process (setupImports mod opts plugins importArts onImport))

/-- The build products of `SetupResult.importArts` as the import takes them: for each module, Lake's
two groups of files (`[[olean, olean.server?, olean.private?], [ir.sig, ir?]]`). -/
def importArtsOf (xs : Array (String × Array (Array System.FilePath))) :
    NameMap ImportArtifacts :=
  xs.foldl (init := {}) fun m (mod, groups) => m.insert mod.toName (.ofArrays groups)

-- `tagOf` and `convertMessages` (visible + tagged silent diagnostics) are in
-- `Ideil.Engine.Embedded.Status`, which `declStatus` shares.

/-- The 0-based line where the report range of a snapshot starts, if it has one. -/
def rangeLine (text : FileMap) : SnapshotTask.ReportingRange → Option Nat
  | .some r => some (text.toPosition r.start).line.pred
  | _ => none

/-- Walks the tree in preorder, and waits on each child. It stops when a newer version replaces it.
-/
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

/-- The messages of the header again, for a version whose header did not change.

The incremental processor of Lean gives such a version the old header snapshots without their
messages. (It copies the empty log of the outer snapshot into the new leaf, not the log of the old
leaf.) Thus, the warning of a deprecated import disappears at the first edit after the header.

A leaf that the processor made new has an info tree, and a leaf that it used again has none. The
function keeps the messages of a new leaf with the text of the header. A leaf used again with the
same text gets those messages added to the report of this generation. The function waits until the
header is processed (the reporter also waits for it first). -/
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

After a version is fully reported, each `#eval t` is elaborated again as `def _ideil_interp_eval :
String := Std.Format.pretty (repr (t))` (or `toString (t)` when `t` has no `Repr`). This occurs in
the command state *before* the `#eval`, so `open`s and namespaces apply. `Ideil.Rt.Interp` runs the
IR of that declaration with a fuel limit.

* When Lean's own output on that line is the same text, the message of Lean is replaced by
  `interp: <value>`.
* If not, an `interp: <value>` info diagnostic is added on the `#eval` keyword.
* All that the interpreter does not support (IO, unknown externs, out of fuel), and all that does
  not elaborate, is skipped silently.

It is off unless the editor turned it on (`interpDisplay`, set by `Ideil.UI.EngineBridge`). Thus,
the output of `ideil-engine --diags` stays Lean's own output. `IDEIL_INTERP=off` also turns it
off in the editor. -/

/-- The switch for the `#eval` display, global to the process. The editor sets it. -/
builtin_initialize interpDisplay : IO.Ref Bool ← IO.mkRef false

/-- True if the `#eval` display is on: the editor turned it on and `IDEIL_INTERP` is not `off`. -/
def interpEnabled : IO Bool := do
  return (← interpDisplay.get) && (← IO.getEnv "IDEIL_INTERP") != some "off"

/-- Elaborates `src` after the command state `st`. Returns the environment if there are no errors.
-/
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

/-- Starts the elaboration of `text` as `version` of `path`. The function makes a new generation and
cancels the requests that are in progress. Then, after the previous run returned, it starts the
processor and a reporter task. It returns at once. `st.report.done` is set when the reporter
finished. -/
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

/-- `Engine.goalsAt`: the tactic goals at `pos`, or else the expected type of the term there. Each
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

/-- The header environment and the environment of each command of document `d`, after its version is
the version that is fully reported. (All snapshot tasks are finished by then.) -/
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

`evalScratch` elaborates the scratch text with `Elab.IO.processCommands` (as `elabAux` does for the
`#eval` display). It does this in the command state after the last command of the current version.
Thus, the `open`s, namespaces, variables and definitions of the file are in scope. When the file has
no command, it uses the header state. The messages of Lean are converted exactly as those of the
file (`convertMessages`), with positions in the scratch text.

`#eval` runs in this process (the worker when supervised). Two goal timeouts limit the run. After
them, the engine answers `scratchTimeoutMsg`, and the task continues to run until the engine
restarts (the stuck rule of the supervised watchdog, Ctrl-R). -/

/-- The command state after the last command of the current version that is fully reported (the
header state when the file has no command). The result is `none` during the elaboration, or without
a document. -/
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

/-- The current time in ns after the Unix epoch (the clock that file modification times use). -/
def nowNs : IO Nat :=
  return (← Std.Time.Timestamp.now).toNanosecondsSinceUnixEpoch.val.toNat

/-- The real path of `p` (its symbolic links and `..` components resolved), or `none` when it
cannot be resolved (a file that is not there, a folder that cannot be read). -/
private def realPath? (p : System.FilePath) : IO (Option System.FilePath) :=
  try return some (← IO.FS.realPath p) catch _ => return none

/-- The library of the toolchain as `inToolchainLib` compares a file with it: the folder as the
search path spells it, and its real path (its symbolic links and `..` components resolved). -/
structure ToolchainLib where
  /-- The folder as the search path spells it (`<sysroot>/lib/lean`). -/
  spelled : String
  /-- Its real path, or `none` when it cannot be resolved. -/
  real? : Option String

/-- The library of the toolchain at `sysLib` (`<sysroot>/lib/lean`), with its real path resolved
one time. -/
def ToolchainLib.of (sysLib : String) : IO ToolchainLib := do
  return { spelled := sysLib, real? := (← realPath? sysLib).map (·.toString) }

/-- True if the file `p` is in the library of the toolchain `lib` or below it. Both tests must
pass, each by whole path components (`<sysroot>/lib/lean-x/F` is not in `<sysroot>/lib/lean`):

* `p` as it is spelled is under the folder as the search path spells it. Only such a path is
  examined further, so the files of a project cost no system call here;
* the real path of `p`, with its symbolic links and `..` components resolved, is under the real
  path of the folder. So a spelling such as `<sysroot>/lib/lean/../../../x/M.olean`, or a link in
  the folder to a folder outside it, does not make a file the toolchain's.

The answer is `false` when a real path cannot be resolved (a file that is not there, a folder that
cannot be read): such a file is listed and looked at again, never left out. -/
def inToolchainLib (lib : ToolchainLib) (p : System.FilePath) : IO Bool := do
  if !Ideil.Core.Path.within lib.spelled p.toString then return false
  let some real := lib.real? | return false
  let some rp ← realPath? p | return false
  return Ideil.Core.Path.within real rp.toString

/-- True if the build product `f` is of the part `InputsScope.packages` for the document whose
path is spelled in each of the ways `docs` (as written, as its real path): `f` is under
`A/.lake/packages/` for a folder `A` that holds the document in one of those spellings, and the
document is under `A/.lake/packages/` in none of them. The paths are compared by whole components,
as they are written. A path that is not absolute, or that names its folders in another way than
every spelling of the document's path, is of the part `own`, which is asked more often. Thus a
misread path is looked at more often, never less. -/
def inPackagesOfAny (docs : Array System.FilePath) (f : System.FilePath) : Bool := Id.run do
  if !f.toString.startsWith "/" then return false
  let fs := (f.toString.splitOn "/").toArray
  let dss := (docs.filter (·.toString.startsWith "/")).map fun d =>
    (d.toString.splitOn "/").toArray
  for h : i in [0:fs.size] do
    if fs[i] == ".lake" && fs[i + 1]? == some "packages" && i + 2 < fs.size then
      -- the spellings in which the folder `A` (the first `i` components) holds the document
      let holds := dss.filter fun ds => i < ds.size && fs.extract 0 i == ds.extract 0 i
      -- ... and in none of which the document is in the packages of `A`
      if !holds.isEmpty &&
          !holds.any (fun ds => ds[i]? == some ".lake" && ds[i + 1]? == some "packages") then
        return true
  return false

/-- `inPackagesOfAny` for the document's path in the one spelling `doc`: `f` is under
`A/.lake/packages/` for a folder `A` that holds the document, and the document is not under
`A/.lake/packages/`. -/
def inPackagesOf (doc f : System.FilePath) : Bool := inPackagesOfAny #[doc] f

/-- The files that an import of a module reads, from the `.olean` file `olean` that the search path
leads to (`Lean.importModules` in Lean 4.36: `readModuleDataPartsOfMod` and `readIRPartsOfMod` of
`Lean.Environment`):

* the `.olean` file itself;
* for a `module` file (`isModule`, which the `.olean` records), the parts of the other levels
  (`Lean.OLeanLevel.adjustFileName`): `.olean.server` and `.olean.private`, read with it whenever
  the module is one. For any other file the import reads the `.olean` alone, so they are not
  listed: a rebuild as a `module` file changes the `.olean` itself;
* the compiled code: `.ir.sig`, and `.ir` when `.ir.sig` is there (for any file: the import looks
  for `.ir.sig` by its existence).

The `.olean` file comes first, the compiled code last. A part that is not there is not read, and
its arrival is a change. -/
def importParts (olean : System.FilePath) (isModule : Bool := true) : Array System.FilePath :=
  if isModule then
    #[olean, OLeanLevel.server.adjustFileName olean, OLeanLevel.private.adjustFileName olean,
      olean.withExtension "ir.sig", olean.withExtension "ir"]
  else #[olean, olean.withExtension "ir.sig", olean.withExtension "ir"]

/-- The `.olean` files that the messages of a header name when its imports did not load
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

/-- The test of the part of a listed file for the document at `doc` (`inPackagesOfAny`), against
the document's path as written and as its real path. A document opened through a link of its folder
still finds the packages of its workspace. A file is of the part `packages` only when the document
is under that `.lake/packages` folder in neither spelling: a document of a package opened through
`A/.lake/packages/dep`, a link to a folder outside it, keeps the build products of its own package
in the part `own`. -/
def packagesTest (doc : System.FilePath) : IO (System.FilePath → Bool) := do
  return inPackagesOfAny #[doc, (← realPath? doc).getD doc]

/-- What a header whose imports did not load looked for, outside the library of the toolchain
(`lib`). A file is the toolchain's by the folder it is in, spelled and real (`inToolchainLib`),
never by the name of its module: a project may name its own modules under `Lean` or `Std`.

* for each module that the header names, its `.olean` as the search path finds it now. It has its
  time and size when it exists, or else it is an absent file;
* when no entry of the search path holds its package, the file that it is expected to be in, for
  each entry;
* the files that the messages of the header name as not there (`missingObjects`).

Each absent file counts as changed when it comes into existence. Thus, the next question about the
inputs finds a build that finishes after the failed import. -/
def listLookedFor (d : DocState) (msgs : List String) (lib : ToolchainLib) (importAt : Nat) :
    IO InputsBase := do
  let sp ← Lean.searchPathRef.get
  let inPkgs ← packagesTest d.path
  let mut files : Array InputFile := #[]
  let mut tainted? : Option String := none
  let absent (m : String) (path : System.FilePath) : InputFile :=
    { module := m, path, mtimeNs := 0, size := 0, absent := true, inPackages := inPkgs path }
  let named := (Lean.Elab.HeaderSyntax.imports ⟨d.snap.stx⟩ (includeInit := false)).map (·.module)
  for m in named do
    match ← sp.findWithExt "olean" m with
    | some path =>
      if ← inToolchainLib lib path then continue
      match ← fileStamp path with
      | some (mtimeNs, size) =>
        if mtimeNs ≥ importAt && tainted?.isNone then tainted? := some (toString m)
        files := files.push { module := toString m, path, mtimeNs, size,
                              inPackages := inPkgs path }
      | none => files := files.push (absent (toString m) path)
    | none =>
      for e in sp do
        if !(← inToolchainLib lib e) then
          files := files.push (absent (toString m) (Lean.modToFilePath e m "olean"))
  for (m, path) in missingObjects msgs do
    if !(← inToolchainLib lib path) && (← fileStamp path).isNone then
      files := files.push (absent m path)
  return { importAt, files, tainted? }

/-- Why the inputs of a check are not all listed when its header was not read. -/
def headerNotReadWhy : String := "its engine did not read the file's header"

/-- Why the inputs of a check are not all listed when the search path does not lead to the build
product of module `m`, which the import read. In Lean 4.36 this does not occur after an import that
loaded: `Lean.findOLean` answers from the folder of the module's package that it found for the
import, without a look at the file, so the reason is a defense. -/
def notFoundWhy (m : Name) : String := s!"no build product of {m} on the search path"

/-- Why the inputs of a check are not all listed when module `m` was imported from the files that
Lake names in its artifact cache and the search path leads to no record of Lake's build of it
(`<root>/M.trace`): a new build of `m` names other files, and nothing would tell. -/
def noTraceWhy (m : Name) : String := s!"no record of Lake's build of {m} on the search path"

/-- Why a check is not confirmed as current when the native library `p` of the project (a
`dynlib` or a plugin of Lake) changed after this process loaded it. A process loads a library one
time, so its code stays what was loaded until the process ends. -/
def libChangedWhy (p : System.FilePath) : String :=
  s!"{p.fileName.getD p.toString} changed after its engine loaded it"

/-- The build products that the finished header of `d` imported, outside the library of the
toolchain. For each module, these are the files that its import reads (`importParts`: the
`.olean`, the private and server parts of a `module` file, the compiled code, `.ir` only when
`.ir.sig` is there) as the search path finds them now, each with its modification time and size,
or as absent. A file is the toolchain's by the folder that it is in (the `lib/lean` of the
sysroot, spelled and real: `inToolchainLib`), never by the name of its module: a project may name
its own modules under `Lean`, `Std` or the name of a package that it depends on. A file modified
at or after `importAt` (the start of the import) taints the list, because it is possible that the
import read either version. A header whose imports did not load lists what it looked for
(`listLookedFor`).

A module of `arts` (Lake's artifact cache, `State.importArts`) was imported from the files that
Lake names, so those are listed, each present (a file of the cache is named by its content, so it
is not rewritten). Beside them is Lake's record of its build, `M.trace`, as the search path finds
it: Lake writes it again with every build of the module, which names other files in the cache. Its
change is a change of the inputs, so a new build is found although the files that were read stay
as they were.

Each file is marked with its part (`InputFile.inPackages`, `inPackagesOf`): the files under the
`.lake/packages` folder of the workspace, and the files of the cache of a module whose record is
there, are of the part `packages`; every other file is of the part `own`.

The list says why it is not complete (`InputsBase.gap?`) when the header was not read, when the
search path does not lead to the build product of a module that the import read, or, for a module
of the cache, to the record of its build (`noTraceWhy`). -/
def listInputs (d : DocState) (importAt : Nat) (arts : NameMap ImportArtifacts := {}) :
    IO InputsBase := do
  let some parsed := d.snap.result? | return { importAt, gap? := some headerNotReadWhy }
  let lib ← ToolchainLib.of ((← Ideil.Rt.sysroot) / "lib" / "lean").toString
  let processed := parsed.processedSnap.get
  let some hps := processed.result? | do
    let msgs ← processed.diagnostics.msgLog.toList.mapM (·.data.toString)
    listLookedFor d msgs lib importAt
  let mut files : Array InputFile := #[]
  let mut tainted? : Option String := none
  let mut gap? : Option String := none
  let header := hps.cmdState.env.header
  let sp ← Lean.searchPathRef.get
  let inPkgs ← packagesTest d.path
  for h : i in [0:header.moduleNames.size] do
    let m := header.moduleNames[i]
    -- a module of Lake's artifact cache: the files the import read, and the record of the build
    if let some a := arts.find? m then
      let record? ← sp.findModuleWithExt "trace" m
      if record?.isNone && gap?.isNone then gap? := some (noTraceWhy m)
      -- (the files of the cache are of the part of the module's record)
      let inPackages := record?.any inPkgs
      for part in a.toArrays.flatten ++ record?.toArray do
        match ← fileStamp part with
        | some (mtimeNs, size) =>
          if mtimeNs ≥ importAt && tainted?.isNone then tainted? := some (toString m)
          files := files.push { module := toString m, path := part, mtimeNs, size, inPackages }
        -- (a file the import read that is gone)
        | none => if tainted?.isNone then tainted? := some (toString m)
      continue
    let path? ← try some <$> Lean.findOLean m catch _ => pure none
    let some path := path? | do
      if gap?.isNone then gap? := some (notFoundWhy m)
      continue
    if ← inToolchainLib lib path then continue
    -- (the `.olean` the import read records whether the module is a `module` file)
    let parts := importParts path ((header.moduleData[i]?.map (·.isModule)).getD true)
    let inPackages := inPkgs path
    let mut irSig := true
    for h : k in [0:parts.size] do
      let part := parts[k]
      -- (`.ir` is read only when `.ir.sig` is there, whose arrival is watched)
      if k + 1 == parts.size && !irSig then continue
      match ← fileStamp part with
      | some (mtimeNs, size) =>
        if mtimeNs ≥ importAt && tainted?.isNone then tainted? := some (toString m)
        files := files.push { module := toString m, path := part, mtimeNs, size, inPackages }
      -- a part the module does not have is watched for its arrival; the `.olean` itself was
      -- read, so without it the list is of files no longer there
      | none =>
        if k + 2 == parts.size then irSig := false
        if k != 0 then
          files := files.push { module := toString m, path := part, mtimeNs := 0, size := 0,
                                absent := true, inPackages }
        else if tainted?.isNone then tainted? := some (toString m)
  return { importAt, files, tainted?, gap? }

/-- The files of the part `scope` of `base` (`InputFile.inPackages`) looked at again: the module of
the first that is not as it was listed (a file listed as absent that is there now, or a file whose
modification time or size differs, or that is gone), or `none`. -/
def changedIn (base : InputsBase) (scope : InputsScope) : IO (Option String) := do
  for f in base.files do
    let asked := match scope with
      | .all => true
      | .own => !f.inPackages
      | .packages => f.inPackages
    if !asked then continue
    let now ← fileStamp f.path
    -- (a file the import looked for and did not find counts as changed once it is there)
    if f.absent then
      if now.isSome then return some f.module
    else if now != some (f.mtimeNs, f.size) then return some f.module
  return none

/-- The answer of `base` about the part `scope` (`changedIn`): the module of a change, which the
list then keeps (`InputsBase.changed?`), so that a later question about either part answers it too;
or `none` when the part is as it was listed and no change was found before. -/
def InputsBase.check (base : InputsBase) (scope : InputsScope) :
    IO (InputsBase × Option String) := do
  if let some m := base.tainted? <|> base.changed? then return (base, some m)
  match ← changedIn base scope with
  | some m => return ({ base with changed? := some m }, some m)
  | none => return (base, none)

/-- `Engine.inputs`: the build products that the current, finished check imported are still the
files on disk (`InputsState`). The function makes the list one time for each import (`listInputs`),
which reads the stamp of every file of both parts. Each later call is one `stat` for each listed
file of the part `scope` (`changedIn`) and for each native library of the project that the process
loaded (`State.libs`, `loadedLibs`). A file that the import looked for and did not find is listed as
absent, and its arrival is a change. (This occurs for a part that a module does not have, and for a
header whose imports did not load.) A change of a listed file is `changed`, and it is kept with the
list (`InputsBase.check`): a later question about the other part alone answers `changed` too. A
library that changed after the load is `incomplete` (`libChangedWhy`): the process keeps the code
that it loaded, so a new check in it does not help. Else a list that is not complete is
`incomplete` with the reason (`InputsBase.gap?`), never `unchanged`. Thus `unchanged` says that the
part asked is as it was listed now, and that the other part was so when it was last looked at (by
the list or by a question). The count of `unchanged` is the number of listed files that are there.
The result is `untracked` during the elaboration, or without a document. -/
def inputs (st : State) (scope : InputsScope) : IO InputsState := do
  let some d ← st.doc.get | return .untracked
  let r ← st.report.get
  unless r.finished && r.gen == d.gen do return .untracked
  let importAt ← st.importAt.get
  let base ← match ← st.inputsBase.get with
    | some b => if b.importAt == importAt then pure b else listInputs d importAt st.importArts
    | none => listInputs d importAt st.importArts
  let (base, changed?) ← base.check scope
  st.inputsBase.set (some base)
  if let some m := changed? then return .changed m
  let loaded ← loadedLibs.get
  for p in st.libs do
    -- (a library that the process did not load, a plugin it cannot host, is no input)
    let some (_, before) := loaded.find? (·.1 == p) | continue
    if (← fileStamp p) != before then return .incomplete (libChangedWhy p)
  if let some why := base.gap? then return .incomplete why
  return .unchanged (base.files.filter (!·.absent)).size

/-- Cancels all elaboration of `d` that is not finished (in the background: `cancelRec` walks the
tree). The cancellation is cooperative. It stops the elaboration at its next `checkInterrupted`, but
it does not stop interpreted `#eval` code that never goes back to the elaborator. -/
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

/-- The arguments are these:

* `searchPath`: more `.olean` roots (those of a Lake project, from `Ideil.Project.searchPath`), put
  before `LEAN_PATH` and the sysroot. The search path is global to the process, so the last `create`
  wins.
* `dynlibs`: loaded one time (the precompiled modules of the project).
* `srcRoots`: the source directories of the project for go-to-definition
  (`Ideil.Engine.SrcPath.projectRoots`). `LEAN_SRC_PATH` and the `src/lean{/lake,}` of the sysroot
  are added around them.
* `options`: the options of the project from Lake (`elabOpts`).
* `plugins`: its plugin libraries (`setupImports`).
* `importArts`: the build products that Lake names for modules outside the search path (its
  artifact cache, `importArtsOf`). The import reads these files for those modules.
* `permit`: the proof that workspace trust permits an engine for the folder whose files this engine
  elaborates (`Ideil.Rt.Permit.ask .engine`). An elaboration runs the code of the file in this
  process and loads the native code of the project into it. Thus, no embedded engine exists without
  the permit. -/
def create (permit : Ideil.Rt.Permit .engine) (goalTimeoutMs : Nat := 5000)
    (searchPath : Array System.FilePath := #[]) (dynlibs : Array System.FilePath := #[])
    (srcRoots : Array System.FilePath := #[]) (options : LeanOptions := {})
    (plugins : Array System.FilePath := #[]) (importArts : NameMap ImportArtifacts := {}) :
    IO Engine := do
  initProcess
  unless searchPath.isEmpty do
    Lean.initSearchPath (← Ideil.Rt.sysroot) searchPath.toList
  for d in dynlibs do
    let stamp ← fileStamp d
    try permit.loadDynlib d; noteLoaded d stamp catch _ => pure ()
  let importAt ← IO.mkRef 0
  let noteImport : IO Unit := do importAt.set (← nowNs)
  -- set by `shutdown`: a stopped engine never states a finished check
  let down ← IO.mkRef false
  let st : State := {
    processor := ← IO.mkRef (← mkProcessor `_root_ options plugins importArts)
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
    libs := dynlibs ++ plugins
    importArts
  }
  let current : IO.Ref (Option (System.FilePath × Nat × String)) ← IO.mkRef none
  let run (path : System.FilePath) (version : Nat) (text : String) (fresh : Bool) : IO Unit := do
    if fresh then
      -- a fresh processor does not know the old snapshots: cancel them
      if let some d ← st.doc.get then cancelDoc d
      let mod ← moduleFromDocumentUri (← pathToUri path)
      st.processor.set (← mkProcessor mod options plugins importArts noteImport)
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
