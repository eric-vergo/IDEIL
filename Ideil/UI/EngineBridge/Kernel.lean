/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.EngineBridge.Types

/-!
# The re-check and declaration status

This module has these parts:

* the step of an owed re-check, `recheckStep`, and the background re-check, `startCheck`: the engine
  elaborates the saved text afresh, exports its constants and runs con-leche on them;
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
  /-- Nothing for now: no re-check is owed, the tab has unsaved changes, or the engine is not ready
  to be asked (an op in flight, an edit waiting to be sent, an error). -/
  | wait
  /-- The re-check of the saved text starts (`startCheck`). -/
  | check
  /-- The re-check of the saved text starts in place of the one in progress, which was of an
  earlier save: the engine supersedes it, and its answer is never taken. -/
  | supersede
deriving Repr, BEq, DecidableEq, Inhabited

/-- The step of an owed re-check (`owed`):

* it runs only for a tab without unsaved changes (`saved`): it is the re-check of the saved file,
  and the engine is handed exactly the saved text (`Engine.verify`), which it elaborates afresh;
* it runs only when the engine can be asked (`ready`: no op in flight, no edit waiting to be sent,
  no error), whether or not the engine's own run of the text is still busy: the fresh elaboration
  runs beside that run;
* while a re-check runs (`running`), an owed one is of a later save: it supersedes the one in
  progress (`supersede`). -/
def recheckStep (owed saved ready running : Bool) : RecheckStep :=
  if !owed || !saved || !ready then .wait
  else if running then .supersede
  else .check

/-- Only the fresh declaration table belonging to the export can carry a separate acceptance.
A row outside its scope stays unchecked. A partial check never yields a whole-file acceptance,
even when the command that introduced a placeholder has no corresponding declaration row. -/
def independentPart? (v : Engine.Checked) :
    Option (Nat × Array UnjudgedItem × Engine.DeclStatuses) := do
  let ds ← v.statuses?
  let (subset, names) ← v.part?
  let roots := Std.HashSet.ofArray names
  let mut count := 0
  let mut items := v.unjudged.map uiUnjudgedOf
  let mut decls := #[]
  for d in ds.decls do
    let ok := Engine.recoveryVerified v.toVerdict subset ds roots d
    if ok then count := count + 1
    else if d.unjudged.isEmpty then
      items := items.push { kind := .outsidePart, name := d.name, line := d.range.start.line }
    decls := decls.push { d with kernel := if ok then .verified else .notRun }
  guard (count > 0)
  return (count, items, { ds with decls })

/-- The badge and tab verdict for a complete re-check. The original decline stays visible when
the checker judges an independent part, or when that separate check itself fails. -/
def checkedResult (v : Engine.Checked) : String × CheckRun :=
  if !v.canCheckPart then (v.toVerdict.label, checkRunOf v.toVerdict)
  else if let some (count, items, _) := independentPart? v then
    let noun := if count == 1 then "declaration" else "declarations"
    let cause := if v.hasRecovery then v.sorryCause else "sorry"
    (s!"check: partial · {count} {noun} accepted · file declined ({cause})",
      .acceptedExcept count items)
  else if let some (part, _) := v.part? then
    let reason := if part.outcome == .accepted then "check: no covered declaration" else part.label
    let run := if part.outcome == .accepted then CheckRun.failed reason else checkRunOf part
    (s!"check: skipped ({v.sorryCause}) · separate {reason}", run)
  else (v.toVerdict.label, checkRunOf v.toVerdict)

/-- The re-check of `text`, the saved text of the shown document, in a background task: the engine
elaborates it afresh, exports its constants and checks them (`Engine.verify`). The re-check is
numbered and kept with the engine that it was asked of (`Shared.checkOwner`). A re-check started
later in its place (`RecheckStep.supersede`), or given up in that time (`dropSilentCheck`), leaves
no answer when it ends, and frees nothing. -/
def startCheck (br : Bridge) (eng : Engine.Engine) (text : IO String) (epoch : Nat := 0) :
    IO Unit := do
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
      let label ← match ← eng.verify (← text) br.cfg.checker br.cfg.checkTimeoutMs with
        | some v =>
          if v.outcome == .accepted && !v.statuses?.any (·.complete) then
            pure (some ("check: error", CheckRun.failed "no declaration statuses", none))
          else
            let (label, run) := checkedResult v
            pure (some (label, run, some v))
        -- no answer from a supervised worker means it was replaced: `poll` re-runs it
        | none =>
          if kind == .supervised then pure none
          else pure (some (s!"check: n/a ({kindName})", CheckRun.unavailable kindName, none))
      if ← mine then
        match label with
        | some (l, run, v) => br.sh.checkAnswer.set (some (path, epoch, me, l, run, v))
        | none => br.sh.checkLost.set true
    catch _ =>
      if ← mine then
        br.sh.checkAnswer.set (some (path, epoch, me, "check: error", .failed "error", none))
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
