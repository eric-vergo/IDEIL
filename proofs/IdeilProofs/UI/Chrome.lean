/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Chrome

/-!
# The double tick beside a declaration

This is a property of `Ideil.UI.Chrome.declMark`, the function that gives the mark that the gutter of the
active document shows beside the declaration that starts on a line. The double tick is its kind
`proved`. The statement says what that mark rests on:

* the active document is the followed tab (`State.follows`);
* the engine item of its verdict is `ready` for the current generation of its text, so it is not
  `uncovered`, `seen` or any other item;
* the rule of the judged part holds for the tab as it is now (`EditorDoc.judgedAccepted`): no line
  of a check in progress, the buffer saved, and con-leche's acceptance of that same generation;
* the declaration statuses are of that engine run and of that generation
  (`EditorDoc.declCurrent`), and of the visit that the engine confirmed
  (`DocVerdict.confirmsStatuses`);
* the declaration shown has constants, and no item that con-leche does not judge.

## Main statements

* `IdeilProofs.UI.Chrome.declMark_proved`: a declaration whose mark is the double tick meets all of
  the conditions above.
-/

namespace IdeilProofs.UI.Chrome

open Ideil.UI Ideil.UI.Chrome

/-- If the gutter of the active document of `s` shows the double tick beside the declaration of
line `line` (`declMark` is of kind `proved`), then the active document is the followed tab, the
engine item of its verdict is `ready` for its current text generation, the rule of the judged part
holds for it (`EditorDoc.judgedAccepted`), its declaration statuses are current
(`EditorDoc.declCurrent`) and of the confirmed visit (`DocVerdict.confirmsStatuses`), and the
declaration shown (`declShown`) is `verified`, with constants and no item that is not judged. -/
theorem declMark_proved {s : State} {line : Nat} {g : String}
    (h : declMark s line = some (g, .proved)) :
    s.follows s.cur ∧
      (s.verdictOf s.cur).engine = some (.ready, s.cur.editGen) ∧
      s.cur.judgedAccepted (s.verdictOf s.cur) ∧
      s.cur.declCurrent (s.verdictOf s.cur) ∧
      (s.verdictOf s.cur).confirmsStatuses (s.cur.declStatus.bind (·.run?)) ∧
      ∃ x, declShown s line = some x ∧ x.kernel = .verified ∧ x.unjudged.isEmpty ∧
        !x.constants.isEmpty := by
  sorry

end IdeilProofs.UI.Chrome
