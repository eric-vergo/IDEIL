/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View.StatusBar

/-!
# The tick of the status bar's check item

These are properties of `Ideil.UI.checkForm`, which decides how the check item of the status bar
shows the re-check's label (`checkShown`). Only its form `asIs` shows the label's own `✓`; the other
forms are fixed texts, or the label with `partial` in the place of the `✓`. The statements say what
the label shown as it is rests on:

* a label with a `✓` (`hasTick`): the active document is the followed tab, the engine item of its
  verdict is `ready` for the current generation of its text, the rule of the tick holds for it
  (`EditorDoc.recheckAccepted`), the file was checked with the settings of its project, and its
  diagnostics name no error;
* the label of a file that the re-check judged in part (`CheckRun.acceptedExcept`): the same, with
  the rule of the judged part (`EditorDoc.judgedAccepted`) in the place of the rule of the tick.

## Main statements

* `IdeilProofs.UI.View.StatusBar.checkForm_asIs_tick`: a label with a `✓` shown as it is meets the
  conditions above.
* `IdeilProofs.UI.View.StatusBar.checkForm_asIs_partlyJudged`: the label of a file judged in part,
  shown as it is, meets the conditions above.
-/

namespace IdeilProofs.UI.View.StatusBar

open Ideil.UI

/-- If the check item of the bar shows its label as it is (`checkForm` is `asIs`) and the label
holds a `✓` (`hasTick`), then the active document is the followed tab, the engine item of its
verdict is `ready` for its current text generation, the rule of the tick holds for it
(`EditorDoc.recheckAccepted`), the engine item of the state is not `noProject`, and no diagnostic
is an error. -/
theorem checkForm_asIs_tick {s : State} (hf : checkForm s = .asIs)
    (ht : hasTick s.checkLabel) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.recheckAccepted (s.verdictOf s.cur) ∧
      !(s.engineRun matches .noProject _) ∧
      !s.diagnostics.any (·.severity == .error) := by
  sorry

/-- If the check item of the bar shows its label as it is (`checkForm` is `asIs`) and the re-check
item of the state is an acceptance of a file judged in part (`CheckRun.acceptedExcept`), then the
active document is the followed tab, the engine item of its verdict is `ready` for its current
text generation, the rule of the judged part holds for it (`EditorDoc.judgedAccepted`), and the
engine item of the state is not `noProject`. -/
theorem checkForm_asIs_partlyJudged {s : State} (hf : checkForm s = .asIs)
    (hp : s.checkRun matches .acceptedExcept ..) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.judgedAccepted (s.verdictOf s.cur) ∧
      !(s.engineRun matches .noProject _) := by
  sorry

end IdeilProofs.UI.View.StatusBar
