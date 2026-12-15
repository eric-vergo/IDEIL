/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Types

/-!
# The re-check and declaration status

This module has these parts:

* the background re-check, `startCheck`: it exports the constants of the file and runs con-leche on
  them;
* the merge of its verdict into the declaration statuses (`kernelFacts`, `mergeKernel`,
  `demoteDependentSorry`);
* their UI mirrors (`uiDeclStatusesOf`, `uiAuditOf`);
* `startDeclStatus`.

## Implementation notes

A supervised worker that is replaced when a re-check runs gives no answer. That is not a verdict.
Thus the task sets `Shared.checkLost`, and `poll` runs the re-check again on the new worker (at most
two times for each document).
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- What `poll` does with an owed re-check (`Local.checkWanted`, `recheckStep`). -/
inductive RecheckStep where
  /-- Nothing for now: no re-check is owed, the engine is not quiet, a re-check or a fresh run is
  under way, or the tab has unsaved changes. -/
  | wait
  /-- The re-check runs on the run that the engine finished (`startCheck`). -/
  | check
  /-- The engine first elaborates the text again with a new processor (`Engine.restart`). The
  re-check stays owed. -/
  | refresh
  /-- A fresh run was made for this re-check, and the engine still states no fresh run: the
  re-check does not run, and the tab is told so. -/
  | unavailable
deriving Repr, BEq, DecidableEq, Inhabited

/-- The step of an owed re-check (`owed`), when `quiet` (no op, no edit waiting, no error, not
busy) tells that the engine finished the text the tab holds:

* the re-check runs only on a run that the engine states fresh (`fresh`,
  `Engine.EngineStatus.fresh`): an elaboration of exactly that text that took nothing from an
  earlier run. So what it says of the saved file rests on the saved text alone;
* it runs only for a tab without unsaved changes (`saved`): it is the re-check of the saved file;
* on a run that is not fresh it asks for one (`refresh`), one time for each owed re-check
  (`refreshed`: one was made since the re-check became owed or since the last edit was sent);
  after that it gives up (`unavailable`) rather than restart the engine again and again;
* nothing happens while a re-check runs (`running`) or a fresh run is asked for (`refreshing`). -/
def recheckStep (owed quiet running saved fresh refreshing refreshed : Bool) : RecheckStep :=
  if !owed || !quiet || running || refreshing || !saved then .wait
  else if fresh then .check
  else if refreshed then .unavailable
  else .refresh

/-- Why the re-check did not run (`RecheckStep.unavailable`): the engine stated no fresh run after
one was asked for. -/
def noFreshRunWhy : String := "no fresh elaboration of the saved text"

/-- Exports and checks the current environment of the engine in a background task. The re-check is
numbered and kept with the engine that it was asked of (`Shared.checkOwner`). A re-check that was
given up in that time (`dropSilentCheck`) leaves no answer when it ends, and frees nothing. -/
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

/-! ### Re-check merge, UI mirrors, declaration-status requests -/

/-- The re-check's facts of op epoch `epoch`: verdicts of other epochs are ignored (they describe
another version). -/
def kernelFacts (check? : Option (Nat × Kernel.Verify.Verdict)) (epoch : Nat)
    (running : Bool := false) : KernelFacts :=
  let verdict := check?.bind fun (e, v) => if e == epoch then some v else none
  { running
    accepted := (verdict.map (·.outcome == .accepted)).getD false
    -- only a rejection is a kernel failure; a declined check (a `sorry`, an axiom
    -- the checker will not take) leaves the declaration's own status (`?`) in charge
    failing? := verdict.bind fun v =>
      if v.outcome == .rejected then v.failingDecl?.map toString else none
    rejected := (verdict.map (·.outcome == .rejected)).getD false }

/-- The engine's kernel state for a UI one. -/
def engineKernelState : UIKernelState → Engine.KernelState
  | .notRun | .notJudged => .notRun | .pending => .pending | .verified => .verified
  | .failed => .failed
  | .fileRejected => .fileRejected

/-- The statuses, with the re-check state of each declaration merged in (`kernelStateOf`):

* `failed` if the checker names one of its constants;
* `verified` if the verdict is `accepted` and the declaration has constants;
* `pending` when a run of this epoch is in flight;
* else `notRun`. -/
def mergeKernel (ds : Engine.DeclStatuses) (check? : Option (Nat × Kernel.Verify.Verdict))
    (epoch : Nat) (running : Bool := false) : Engine.DeclStatuses :=
  let f := kernelFacts check? epoch running
  let kernelOf (d : Engine.DeclStatus) : Engine.KernelState :=
    engineKernelState (kernelStateOf f (d.constants.map toString))
  { ds with decls := ds.decls.map fun d => { d with kernel := kernelOf d } }

/-- The UI's declaration state for an engine one. -/
def uiDeclState : Engine.DeclState → UIDeclState
  | .pending => .pending | .error => .error | .sorry => .sorry | .warning => .warning
  | .accomplished => .accomplished | .ok => .ok

/-- The UI's kernel state for an engine one. -/
def uiKernelState : Engine.KernelState → UIKernelState
  | .notRun => .notRun | .pending => .pending | .verified => .verified | .failed => .failed
  | .fileRejected => .fileRejected

/-- Declarations whose `sorry` comes from `sorryAx` alone (no `declaration uses 'sorry'` in the
declaration) when a different declaration of the file has an error. The `sorryAx` most likely comes
from the declaration with the error (an error elaborates to `sorryAx`). Thus the dependant is shown
`ok`, not `?`. The statuses do not change when no declaration has an error. -/
def demoteDependentSorry (ds : Engine.DeclStatuses) (diags : Array Engine.Diagnostic) :
    Engine.DeclStatuses :=
  if !ds.decls.any (·.status == .error) then ds else
  let within (r : Engine.Range) (p : Engine.Pos) : Bool := compare r.start p != .gt &&
    compare p r.stop != .gt
  { ds with decls := ds.decls.map fun d =>
      if d.status == .sorry &&
        !diags.any (fun g => g.tag? == some .hasSorry && within d.range g.range.start)
      then { d with status := .ok } else d }

/-- Engine statuses → the UI mirror. It has the line texts that they were computed for. It also has
the text generation that the engine held when it was asked (`gen?`, `UIDeclStatuses.gen?`), and the
engine run of the request (`run?`, `UIDeclStatuses.run?`). -/
def uiDeclStatusesOf (ds : Engine.DeclStatuses) (lines : Array String)
    (gen? : Option Nat := none) (run? : Option Nat := none) : UIDeclStatuses where
  decls := ds.decls.map fun d => {
    name := d.name, kind := Engine.Embedded.DeclKind.name d.kind,
    constants := d.constants.map toString, axioms := d.axioms.map toString,
    start := ⟨d.range.start.line, d.range.start.col⟩,
    stop := ⟨d.range.stop.line, d.range.stop.col⟩,
    sel := ⟨d.selection.start.line, d.selection.start.col⟩,
    status := uiDeclState d.status, kernel := uiKernelState d.kernel,
    unjudged := d.unjudged.map uiUnjudgedKind }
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

/-- Asks for the declaration statuses in a background task (single-flight, as `startSemTokens`). -/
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
