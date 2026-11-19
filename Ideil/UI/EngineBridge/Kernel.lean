/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Types

/-!
# Kernel checks and declaration status

The background kernel work: `startCheck` (export the file's constants and run the checker),
`startRoute` (replay the version through lean4lean), the merge of both into the declaration
statuses (`kernelFacts`, `mergeKernel`, `demoteDependentSorry`), their UI mirrors
(`uiDeclStatusesOf`, `uiAuditOf`) and `startDeclStatus`.

## Implementation notes

A supervised worker that is replaced while a check or replay runs gives no answer; that is not a
verdict, so the task sets `Shared.checkLost` / `routeLost` and `poll` runs it again on the new
worker (twice at most per document).
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- Export and check the engine's current environment in a background task. The re-check is
numbered and kept with the engine it was asked of (`Shared.checkOwner`): a re-check that was given
up meanwhile (`dropSilentCheck`) leaves no answer when it ends and frees nothing. -/
def startCheck (br : Bridge) (eng : Engine.Engine) (epoch : Nat := 0) : IO Unit := do
  br.sh.checkBusy.set true
  -- not `eng.status`: its `note?` is one-shot and belongs to `poll`
  let kind := (← br.loc.get).kind
  let kindName := kind.name
  let path := (← br.loc.get).path
  let me ← br.sh.checkCount.modifyGet fun n => (n + 1, n + 1)
  br.sh.checkOwner.set (some (me, ← br.sh.guard.get, path, (← br.sh.activeKey.get).getD ""))
  -- (whether this re-check is still the one in flight: one given up says nothing)
  let mine : IO Bool := return (← br.sh.checkOwner.get).any (·.1 == me)
  let _ ← IO.asTask (prio := .dedicated) do
    try
      -- through the engine (in the worker for the supervised engine)
      let label ← match ← eng.verify br.cfg.checker br.cfg.checkTimeoutMs with
        | some v =>
          if ← mine then br.sh.verdictAnswer.set (some (epoch, v))
          pure (some (v.label, checkRunOf v))
        -- no answer from a supervised worker means it was replaced: `poll` re-runs it
        | none =>
          if kind == .supervised then pure none
          else pure (some (s!"check: n/a ({kindName})", CheckRun.unavailable kindName))
      if ← mine then
        match label with
        | some (l, run) => br.sh.checkAnswer.set (some (path, epoch, l, run))
        | none => br.sh.checkLost.set true
    catch _ =>
      if ← mine then
        br.sh.checkAnswer.set (some (path, epoch, "check: error", .failed "error"))
    finally
      -- (taken off only by itself: a re-check started since in its place stays in flight)
      let was ← br.sh.checkOwner.modifyGet fun o =>
        if o.any (·.1 == me) then (true, none) else (false, o)
      if was then br.sh.checkBusy.set false

/-- Replay the current version through lean4lean in a background task. -/
def startRoute (br : Bridge) (eng : Engine.Engine) (epoch : Nat) : IO Unit := do
  br.sh.routeBusy.set true
  let sup := (← br.loc.get).kind == .supervised
  let _ ← IO.asTask (prio := .dedicated) do
    try
      -- through the engine (in the worker for the supervised engine)
      match ← eng.kernelCheck with
      | some o => br.sh.routeAnswer.set (some (epoch, o))
      | none => if sup then br.sh.routeLost.set true
    catch e =>
      br.sh.routeAnswer.set (some (epoch,
        { errors := #[{ line := 0, message := s!"lean4lean: {e}" }] }))
    finally
      br.sh.routeBusy.set false

/-- A lean4lean error as an engine diagnostic: an error over its whole line. -/
def kernelDiag (e : Kernel.Route.KernelError) : Engine.Diagnostic where
  range := ⟨⟨e.line, 0⟩, ⟨e.line + 1, 0⟩⟩
  severity := .error
  message := e.message

/-! ### Kernel merge, UI mirrors, declaration-status requests -/

/-- The kernel facts of op epoch `epoch`: route outcomes and verdicts of other epochs are
ignored (they describe another version). -/
def kernelFacts (route? : Option (Nat × Kernel.Route.Outcome))
    (check? : Option (Nat × Kernel.Verify.Verdict)) (epoch : Nat) (running : Bool := false) :
    KernelFacts :=
  let route := route?.bind fun (e, o) => if e == epoch then some o else none
  let verdict := check?.bind fun (e, v) => if e == epoch then some v else none
  { running
    okLines := (route.map (·.okLines)).getD #[]
    errorLines := (route.map (·.errors.map (·.line))).getD #[]
    accepted := (verdict.map (·.outcome == .accepted)).getD false
    -- only a rejection is a kernel failure; a declined check (a `sorry`, an axiom
    -- the checker will not take) leaves the declaration's own status (`?`) in charge
    failing? := verdict.bind fun v =>
      if v.outcome == .rejected then v.failingDecl?.map toString else none
    rejected := (verdict.map (·.outcome == .rejected)).getD false }

/-- The engine's kernel state for a UI one. -/
def engineKernelState : UIKernelState → Engine.KernelState
  | .notRun => .notRun | .pending => .pending | .verified => .verified | .failed => .failed
  | .fileRejected => .fileRejected | .replayed => .replayed

/-- The statuses with each declaration's kernel state merged in: `failed` if a route error line
falls in the range (or the checker names one of its constants), `verified` if the verdict is
`accepted` and it has constants, `replayed` if its command replayed, `pending` while a run of this
epoch is in flight, else `notRun` (`kernelStateOf`). -/
def mergeKernel (ds : Engine.DeclStatuses) (route? : Option (Nat × Kernel.Route.Outcome))
    (check? : Option (Nat × Kernel.Verify.Verdict)) (epoch : Nat) (running : Bool := false) :
    Engine.DeclStatuses :=
  let f := kernelFacts route? check? epoch running
  let kernelOf (d : Engine.DeclStatus) : Engine.KernelState :=
    engineKernelState
      (kernelStateOf f d.range.start.line d.range.stop.line (d.constants.map toString))
  { ds with decls := ds.decls.map fun d => { d with kernel := kernelOf d } }

/-- The UI's declaration state for an engine one. -/
def uiDeclState : Engine.DeclState → UIDeclState
  | .pending => .pending | .error => .error | .sorry => .sorry | .warning => .warning
  | .accomplished => .accomplished | .ok => .ok

/-- The UI's kernel state for an engine one. -/
def uiKernelState : Engine.KernelState → UIKernelState
  | .notRun => .notRun | .pending => .pending | .verified => .verified | .failed => .failed
  | .fileRejected => .fileRejected | .replayed => .replayed

/-- Declarations whose `sorry` comes from `sorryAx` alone (no `declaration uses 'sorry'` in the
declaration) while another declaration of the file has an error: the `sorryAx` is most likely
the errored one's (an error elaborates to `sorryAx`), so the dependant is shown `ok`, not `?`.
Unchanged when no declaration has an error. -/
def demoteDependentSorry (ds : Engine.DeclStatuses) (diags : Array Engine.Diagnostic) :
    Engine.DeclStatuses :=
  if !ds.decls.any (·.status == .error) then ds else
  let within (r : Engine.Range) (p : Engine.Pos) : Bool := compare r.start p != .gt &&
    compare p r.stop != .gt
  { ds with decls := ds.decls.map fun d =>
      if d.status == .sorry &&
        !diags.any (fun g => g.tag? == some .hasSorry && within d.range g.range.start)
      then { d with status := .ok } else d }

/-- Engine statuses → the UI mirror, with the line texts they were computed for, the text
generation the engine held when it was asked (`gen?`, `UIDeclStatuses.gen?`) and the engine run
it was asked in (`run?`, `UIDeclStatuses.run?`). -/
def uiDeclStatusesOf (ds : Engine.DeclStatuses) (lines : Array String)
    (gen? : Option Nat := none) (run? : Option Nat := none) : UIDeclStatuses where
  decls := ds.decls.map fun d => {
    name := d.name, kind := Engine.Embedded.DeclKind.name d.kind,
    constants := d.constants.map toString, axioms := d.axioms.map toString,
    start := ⟨d.range.start.line, d.range.start.col⟩,
    stop := ⟨d.range.stop.line, d.range.stop.col⟩,
    sel := ⟨d.selection.start.line, d.selection.start.col⟩,
    status := uiDeclState d.status, kernel := uiKernelState d.kernel }
  text := lines
  gen? := gen?
  run? := run?
  version := ds.version
  coveredThroughLine := ds.coveredThroughLine
  complete := ds.complete

/-- An engine audit entry (a constant of the file, for the Comparator) for the UI. -/
def uiAuditOf (a : Engine.AuditDecl) : UIAuditDecl where
  name := toString a.name
  kind := Engine.Embedded.DeclKind.name a.kind
  line := a.line
  typeText := a.typeText
  hasSorry := a.hasSorry
  axioms := a.axioms.map toString

/-- Ask for the declaration statuses in a background task (single-flight, like
`startSemTokens`). -/
def startDeclStatus (br : Bridge) (eng : Engine.Engine) (epoch : Nat) (lines : Array String) :
    IO Unit := do
  br.sh.declBusy.set true
  let _ ← IO.asTask (prio := .dedicated) do
    try
      br.sh.declAnswer.set (some (epoch, lines, ← eng.declStatus))
    catch _ =>
      br.sh.declAnswer.set (some (epoch, lines, none))
    finally
      br.sh.declBusy.set false

end EngineBridge

end Ideil.UI
