import Lean
import Lean.Server.FileWorker.RequestHandling
import Ideil.Engine.Types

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
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Language Lean.Server

structure DocState where
  path : System.FilePath
  dmeta : DocumentMeta
  snap : Lean.InitialSnapshot
  /-- Generation counter; reporters of older generations stop publishing. -/
  gen : Nat

structure ReportState where
  gen : Nat := 0
  diags : Array Diagnostic := #[]
  done : Bool := true
  progressLine : Option Nat := none
  deriving Inhabited

structure State where
  processor : IO.Ref (Parser.InputContext → BaseIO Lean.InitialSnapshot)
  doc : IO.Ref (Option DocState)
  report : IO.Ref ReportState
  genCounter : IO.Ref Nat
  /-- Serialises processor invocations (it keeps the previous snapshot). -/
  lastRun : IO.Ref (Task Unit)
  lastError : IO.Ref (Option String)
  goalTimeoutMs : Nat

/-- `skipKernelTC`: do not send declarations to the C++ kernel (WP-07 kernel
routes `lean4lean` and `skip`). -/
def elabOpts (skipKernelTC : Bool := false) : IO Options := do
  let async := (← IO.getEnv "IDEIL_ELAB_ASYNC") == some "1"
  let opts : Options := {}
  let opts := Elab.async.set opts async
  -- Same as the language server: affects `#eval`, initializers, etc.
  let opts := Elab.inServer.set opts true
  let opts := if skipKernelTC then debug.skipKernelTC.set opts true else opts
  return opts

/-- Header callback: imports straight from the header, no `lake setup-file`
(see docs/decisions/WP-02-embedded-imports.md). -/
def setupImports (mod : Name) (opts : Options) (stx : Elab.HeaderSyntax) :
    ProcessingT IO (Except Lean.Language.Lean.HeaderProcessedSnapshot Lean.Language.Lean.SetupImportsResult) := do
  -- `importModules` (via `withImporting`) resets the initializer flag when it
  -- finishes, so a second import in this process (header change, restart)
  -- needs it set again; see the same workaround in `Lean.Elab.runFrontend`.
  unsafe Lean.enableInitializersExecution
  return .ok {
    mainModuleName := mod
    isModule := stx.isModule
    imports := stx.imports
    opts
  }

def mkProcessor (mod : Name) (skipKernelTC : Bool := false) :
    IO (Parser.InputContext → BaseIO Lean.InitialSnapshot) := do
  let opts ← elabOpts skipKernelTC
  Language.mkIncrementalProcessor (Language.Lean.process (setupImports mod opts))

/-- Converts one snapshot's messages exactly like the server does for clients
without widgets. -/
def convertMessages (text : FileMap) (log : MessageLog) : BaseIO (Array Diagnostic) := do
  let mut out := #[]
  for m in log.toArray do
    if m.isSilent then continue
    let d ← Widget.msgToInteractiveDiagnostic text m false
    if let some d := Diagnostic.ofLsp? text d.toDiagnostic then
      out := out.push d
  return out

def rangeLine (text : FileMap) : SnapshotTask.ReportingRange → Option Nat
  | .some r => some (text.toPosition r.start).line.pred
  | _ => none

/-- Walks the tree in preorder, waiting on each child; stops once superseded. -/
partial def reportTree (st : State) (gen : Nat) (text : FileMap) (t : SnapshotTree) : IO Unit := do
  if (← st.report.get).gen != gen then return
  let ds ← convertMessages text t.element.diagnostics.msgLog
  unless ds.isEmpty do
    st.report.modify fun r => if r.gen == gen then { r with diags := r.diags ++ ds } else r
  for c in t.children do
    if (← st.report.get).gen != gen then return
    unless ← IO.hasFinished c.task do
      if let some l := rangeLine text c.reportingRange then
        st.report.modify fun r => if r.gen == gen then { r with progressLine := some l } else r
    let child ← IO.wait c.task
    reportTree st gen text child

def startRun (st : State) (path : System.FilePath) (version : Nat) (text : String) : IO Unit := do
  let gen ← st.genCounter.modifyGet fun g => (g + 1, g + 1)
  st.report.set { gen, done := false }
  let text := text.crlfToLf
  let uri ← pathToUri path
  let mod ← moduleFromDocumentUri uri
  let dm : DocumentMeta := {
    uri, mod, version, text := text.toFileMap, dependencyBuildMode := .never }
  let prev ← st.lastRun.get
  -- Run the processor after the previous invocation returned (it is cheap:
  -- it only fast-forwards over reusable snapshots and spawns tasks).
  let run ← IO.mapTask (t := prev) (prio := .dedicated) fun _ => do
    try
      let snap ← (← st.processor.get) dm.mkInputContext
      st.doc.set (some { path, dmeta := dm, snap, gen })
      let _ ← IO.asTask (prio := .dedicated) do
        try
          reportTree st gen dm.text (toSnapshotTree snap)
        catch e =>
          st.lastError.set (some s!"reporter: {e}")
        st.report.modify fun r =>
          if r.gen == gen then { r with done := true, progressLine := none, diags := sortDiagnostics r.diags } else r
    catch e =>
      st.lastError.set (some s!"processor: {e}")
      st.report.modify fun r => if r.gen == gen then { r with done := true } else r
  st.lastRun.set (run.map fun _ => ())

/-- The current document as a server `EditableDocument`, so request-handling
helpers from the toolchain can be reused unchanged. -/
def toEditableDocument (d : DocState) : BaseIO FileWorker.EditableDocument := do
  let diagnosticsMutex ← Std.Mutex.new { stickyDiagsRef := ← IO.mkRef {} }
  return { «meta» := d.dmeta, initSnap := d.snap, diagnosticsMutex, reporter := ⟨.pure ()⟩ }

/-- Mirrors `FileWorker.getInteractiveGoals` + `handlePlainGoal` (minus goal diffs). -/
def tacticGoals (d : DocState) (hoverPos : String.Pos.Raw) (timeoutMs : Nat) :
    IO (Option (Option Goals)) := do
  let doc ← toEditableDocument d
  let some rs? ← waitTimeout (FileWorker.findGoalsAt? doc hoverPos).task timeoutMs
    | return none
  let some rs := rs? | return some none
  let mut out := #[]
  for { ctxInfo := ci, tacticInfo := ti, useAfter, .. } in rs do
    let ci := if useAfter then { ci with mctx := ti.mctxAfter } else { ci with mctx := ti.mctxBefore }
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

def waitIdle (st : State) (timeoutMs : Nat) : IO Bool := do
  let deadline := (← IO.monoMsNow) + timeoutMs
  repeat
    if (← st.report.get).done then return true
    if (← IO.monoMsNow) ≥ deadline then return false
    IO.sleep 5
  return false

/-- The header environment and each command's environment, once the current
version is fully reported (all snapshot tasks have finished by then). -/
def elabResult (st : State) : IO (Option ElabResult) := do
  let some d ← st.doc.get | return none
  let r ← st.report.get
  unless r.done && r.gen == d.gen do return none
  let some parsed := d.snap.result? | return none
  let some hps := parsed.processedSnap.get.result? | return none
  let mut cmds : Array CommandEnv := #[]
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

/-- Cancel all outstanding elaboration of `d` (in the background: `cancelRec`
walks the tree). Cancellation is cooperative: it stops elaboration at its next
`checkInterrupted`, but not interpreted `#eval` code that never returns to the
elaborator (docs/decisions/WP-08-eval-guard.md). -/
def cancelDoc (d : DocState) : IO Unit := do
  let _ ← IO.asTask (prio := .dedicated) do
    for t in (toSnapshotTree d.snap).children do t.cancelRec

private builtin_initialize initDone : IO.Ref Bool ← IO.mkRef false

/-- One-time process setup: search path and initializer execution. -/
def initProcess : IO Unit := do
  if ← initDone.modifyGet (fun b => (b, true)) then return
  Lean.initSearchPath (← Lean.findSysroot)
  unsafe Lean.enableInitializersExecution

/-- `searchPath`: extra `.olean` roots (a Lake project's, from
`Ideil.Project.searchPath`), put before `LEAN_PATH` and the sysroot; the
search path is process-global, so the last `create` wins. `dynlibs` are
loaded once (precompiled modules of the project). -/
def create (goalTimeoutMs : Nat := 5000) (skipKernelTC : Bool := false)
    (searchPath : Array System.FilePath := #[]) (dynlibs : Array System.FilePath := #[]) :
    IO Engine := do
  initProcess
  unless searchPath.isEmpty do
    Lean.initSearchPath (← Lean.findSysroot) searchPath.toList
  for d in dynlibs do
    try Lean.loadDynlib d catch _ => pure ()
  let st : State := {
    processor := ← IO.mkRef (← mkProcessor `_root_ skipKernelTC)
    doc := ← IO.mkRef none
    report := ← IO.mkRef {}
    genCounter := ← IO.mkRef 0
    lastRun := ← IO.mkRef (.pure ())
    lastError := ← IO.mkRef none
    goalTimeoutMs
  }
  let current : IO.Ref (Option (System.FilePath × Nat × String)) ← IO.mkRef none
  let run (path : System.FilePath) (version : Nat) (text : String) (fresh : Bool) : IO Unit := do
    if fresh then
      -- a fresh processor does not know the old snapshots: cancel them (QA1-06)
      if let some d ← st.doc.get then cancelDoc d
      let mod ← moduleFromDocumentUri (← pathToUri path)
      st.processor.set (← mkProcessor mod skipKernelTC)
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
      return { busy := !r.done, progressLine := r.progressLine,
               lastError := ← st.lastError.get, label := "embedded" }
    diagnostics := return sortDiagnostics (← st.report.get).diags
    goalsAt := goalsAt st
    waitIdle := waitIdle st
    restart := do
      st.lastError.set none
      if let some (path, version, text) ← current.get then
        run path version text (fresh := true)
    shutdown := do
      if let some d ← st.doc.get then cancelDoc d
      st.genCounter.modify (· + 1)
      st.report.modify fun r => { r with gen := r.gen + 1000000, done := true }
    elabResult := elabResult st
  }

end Ideil.Engine.Embedded
