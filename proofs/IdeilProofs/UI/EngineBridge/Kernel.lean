/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Kernel

/-!
# The saved file's re-check: when it starts

These are properties of `Ideil.UI.EngineBridge.recheckStep`, the decision that the engine bridge's
`poll` makes for an owed re-check, as a rule over four Booleans. The re-check says that the saved
file was checked (the double tick). Thus:

* the re-check starts only for a tab without unsaved changes, when it is owed and the engine can be
  asked; the engine is then handed exactly the saved text;
* a re-check owed while another runs starts in its place (`supersede`): it is of a later save;
* a tab with unsaved changes never starts one.

These theorems are about the Boolean rule only. That `poll` passes the tab's state and the
engine's as these arguments, and that the engine judges a fresh elaboration of exactly the text it
is handed (`Ideil.Engine.Engine.verify`), are properties of code that runs in `IO`
(`Ideil.UI.EngineBridge`, `Ideil.Engine.Embedded`). They are not proved here:
`LeanTests/Engine.lean` checks the engine's fresh elaboration, its refusal of a superseded re-check
and its queued runs, and `LeanTests/VerdictOracle.lean` the double tick against a fresh elaboration
of the text.

## Main statements

* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_check_iff`: the re-check starts exactly when it
  is owed, the tab is saved, the engine can be asked and no re-check runs.
* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_supersede_iff`: it starts in place of the one in
  progress exactly when it would start but for that one.
* `IdeilProofs.UI.EngineBridge.Kernel.recheckStep_unsaved`: a tab with unsaved changes never starts
  a re-check.
-/

namespace IdeilProofs.UI.EngineBridge.Kernel

open Ideil.UI.EngineBridge

/-- The re-check starts (`RecheckStep.check`) exactly when it is owed, the tab has no unsaved
changes, the engine can be asked and no re-check runs. The statement does not say that the
arguments are what the engine and the tab are; `poll` passes them. -/
theorem recheckStep_check_iff (owed saved ready running : Bool) :
    recheckStep owed saved ready running = .check ↔
      owed = true ∧ saved = true ∧ ready = true ∧ running = false := by
  cases owed <;> cases saved <;> cases ready <;> cases running <;> decide

/-- A re-check starts in place of the one in progress (`RecheckStep.supersede`) exactly when it is
owed, the tab has no unsaved changes, the engine can be asked and a re-check runs. -/
theorem recheckStep_supersede_iff (owed saved ready running : Bool) :
    recheckStep owed saved ready running = .supersede ↔
      owed = true ∧ saved = true ∧ ready = true ∧ running = true := by
  cases owed <;> cases saved <;> cases ready <;> cases running <;> decide

/-- A tab with unsaved changes never starts a re-check: the step waits (`RecheckStep.wait`),
whatever else holds. -/
theorem recheckStep_unsaved (owed ready running : Bool) :
    recheckStep owed false ready running = .wait := by
  cases owed <;> cases ready <;> cases running <;> decide

/-- The hypotheses of `recheckStep_check_iff` can be met: an owed re-check of a saved tab whose
engine can be asked, with none running, starts. -/
example : recheckStep true true true false = .check := by decide

/-- The hypotheses of `recheckStep_supersede_iff` can be met. -/
example : recheckStep true true true true = .supersede := by decide

end IdeilProofs.UI.EngineBridge.Kernel
