/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Kernel

/-!
# The re-check of the saved file runs on a fresh run

These are properties of `Ideil.UI.EngineBridge.recheckStep`, the decision that the engine bridge's
`poll` makes for an owed re-check. The re-check says that the saved file was checked (the double
tick). An engine that elaborates a changed text incrementally takes the results of the commands
before the change from its run before. A command whose result depends on text after it then keeps
a result that the text no longer gives. Thus:

* the re-check starts only on a run that the engine states fresh (`EngineStatus.fresh`), of a tab
  without unsaved changes, when it is owed, the engine is quiet and no re-check runs;
* an owed re-check of such a tab on a run that is not fresh asks for a fresh run, one time;
* after that one fresh run, it gives up rather than ask again.

That `poll` passes the engine's own statement as `fresh`, and that the engine states it only of a
run that a new processor started, is a property of code that runs in `IO` (`Ideil.UI.EngineBridge`,
`Ideil.Engine.Embedded`). It is not proved here; `LeanTests/Engine.lean` checks the engine's
statement and its refusal to judge another run, and `LeanTests/VerdictOracle.lean` the double tick
against a fresh elaboration of the text.

## Main statements

* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_check_iff`: the re-check starts exactly when it
  is owed, the engine is quiet, none runs and none is asked for, the tab is saved and the run fresh.
* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_refresh_iff`: a fresh run is asked for exactly
  when the re-check would start but for the run, and none was made for it yet.
* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_refreshed`: once a fresh run was made for the
  re-check, it never asks for another.
-/

namespace IdeilProofs.UI.EngineBridge.Kernel

open Ideil.UI.EngineBridge

/-- The re-check starts (`RecheckStep.check`) exactly when it is owed, the engine is quiet, no
re-check runs, no fresh run is asked for, the tab has no unsaved changes and the run the engine
finished is fresh. The statement does not say that the arguments are what the engine and the tab
are; `poll` passes them. -/
theorem recheckStep_check_iff (owed quiet running saved fresh refreshing refreshed : Bool) :
    recheckStep owed quiet running saved fresh refreshing refreshed = .check ↔
      owed = true ∧ quiet = true ∧ running = false ∧ refreshing = false ∧ saved = true ∧
        fresh = true := by
  cases owed <;> cases quiet <;> cases running <;> cases saved <;> cases fresh <;>
    cases refreshing <;> cases refreshed <;> decide

/-- A fresh run is asked for (`RecheckStep.refresh`) exactly when the re-check would start but for
a run that is not fresh, and no fresh run was made for it yet. -/
theorem recheckStep_refresh_iff (owed quiet running saved fresh refreshing refreshed : Bool) :
    recheckStep owed quiet running saved fresh refreshing refreshed = .refresh ↔
      owed = true ∧ quiet = true ∧ running = false ∧ refreshing = false ∧ saved = true ∧
        fresh = false ∧ refreshed = false := by
  cases owed <;> cases quiet <;> cases running <;> cases saved <;> cases fresh <;>
    cases refreshing <;> cases refreshed <;> decide

/-- Once a fresh run was made for the owed re-check (`refreshed`), the step never asks for another:
an engine that does not state a fresh run is not restarted again and again. -/
theorem recheckStep_refreshed (owed quiet running saved fresh refreshing : Bool) :
    recheckStep owed quiet running saved fresh refreshing true ≠ .refresh := by
  cases owed <;> cases quiet <;> cases running <;> cases saved <;> cases fresh <;>
    cases refreshing <;> decide

/-- The hypotheses of `recheckStep_check_iff` can be met: an owed re-check of a saved tab on a quiet
engine that states a fresh run starts. -/
example : recheckStep true true false true true false false = .check := by decide

end IdeilProofs.UI.EngineBridge.Kernel
