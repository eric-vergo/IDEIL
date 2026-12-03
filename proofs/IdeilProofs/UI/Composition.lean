/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Composition

/-!
# What the native view receives for the input method

These are properties of `Ideil.UI.Composition.push?`, the pure function that decides, for each
frame, what the GUI gives the native view for its text input: the place of the candidate window,
the text before the caret and whether this counts as a move of the caret. They cover the two cases
that keep the view's copy of the text safe: a frame without a place never names any text, and a
frame in which nothing is due and nothing changed gives the view nothing. They do not cover what
the view does with a push, nor how `Shell` computes the arguments.

## Main statements

* `IdeilProofs.UI.Composition.push?_none_due`: without a place, a due push gives the last place
  (or the default one) with the empty text, counted as a move.
* `IdeilProofs.UI.Composition.push?_unchanged`: without a place and nothing due, and with a place
  and the text that the view already has, nothing is given.
-/

namespace IdeilProofs.UI.Composition

open Ideil.UI.Composition

/-- Take a frame without a place for the candidate window and a push that is due. The view gets the
place that it was given last (`(0, 0, 1, 1)` when it was given none), with the empty text, and the
push counts as a move of the caret, whatever the text before the caret and `shown` are. So the
view's copy names no text and its range erases nothing. The property does not cover the case with a
place. -/
theorem push?_none_due (before : String) (shown : Bool)
    (last : Option (Nat × Nat × Nat × Nat × String)) :
    push? none before shown last true =
      some (((last.getD (0, 0, 1, 1, "")).1, (last.getD (0, 0, 1, 1, "")).2.1,
        (last.getD (0, 0, 1, 1, "")).2.2.1, (last.getD (0, 0, 1, 1, "")).2.2.2.1, ""), true) := by
  rcases last with _ | ⟨x, y, w, h, t⟩ <;> simp [push?]

/-- Take a frame in which no push is due and nothing changed: without a place, and with a place and
the text before the caret that the view was given last. Nothing is given to the view. The property
does not cover a frame with a place that differs from the last one, or one in which a push is due. -/
theorem push?_unchanged (before : String) (shown : Bool)
    (last : Option (Nat × Nat × Nat × Nat × String)) (x y w h : Nat) :
    push? none before shown last false = none ∧
      push? (some (x, y, w, h)) before shown (some (x, y, w, h, before)) false = none := by
  refine ⟨by simp [push?], ?_⟩
  simp [push?]

-- The statements are not vacuous: a due push without a place after a push at `(3, 4, 5, 6)` with
-- the text `"ab"` gives the empty text at that place, and an unchanged frame gives nothing
-- (evaluated).
#guard push? none "ab" true (some (3, 4, 5, 6, "ab")) true == some ((3, 4, 5, 6, ""), true)
#guard push? none "ab" true none true == some ((0, 0, 1, 1, ""), true)
#guard push? (some (3, 4, 5, 6)) "ab" true (some (3, 4, 5, 6, "ab")) false == none

#print axioms push?_none_due
#print axioms push?_unchanged

end IdeilProofs.UI.Composition
