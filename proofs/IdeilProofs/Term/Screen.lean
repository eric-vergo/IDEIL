/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import IdeilProofs.Core.Invisible

/-!
# The characters in the cells of the terminal editor, and moved chrome

These are properties of `Ideil.Term.Screen`. The first function is `Ideil.Term.Screen.safeChar`. It
gives the character that a cell of the terminal editor shows for any character of a buffer, a
message or a file name. This character is never a control character (below U+0020, DEL, U+0080 to
U+009F). It is never a bidirectional or invisible format character. Thus no cell can make the
terminal do an action or reorder the text that it shows.

Each character that goes to the terminal passes through `safeChar` (`Screen.putStr`,
`Ansi.renderUpdates`). This is a property of the loops of those functions, and it is not proved
here.

The second function is `ChromeOp.translate`. It moves a chrome op by whole points, for the previews
of the theme designer and the formula embeds. A move by nothing gives back each op that is not
already a `shift` and that is not fully outside the window. Two moves in sequence draw the same as
one move by their sum. But the ops that the two give are not always equal. A move that takes the
fields of an op below 0 puts the op in a `shift`, and a later move can remove that `shift`. Thus
this module does not state this property as an equation.

## Main statements

* `IdeilProofs.Term.Screen.safeChar_safe`: the character shown is not a control character and not
  a flagged character.
* `IdeilProofs.Term.Screen.safeChar_blank`: a cell shows a blank only for a blank or a tab.
* `IdeilProofs.Term.Screen.translate_zero`: a move of an op by nothing gives back the op.
-/

namespace IdeilProofs.Term.Screen

open Ideil.Term

/-- For each character, the character that a cell shows for it is not a control character (below
U+0020, DEL, U+0080 to U+009F). It is not one of the bidirectional or invisible characters that
`Ideil.Core.Invisible` flags. -/
theorem safeChar_safe (ch : Char) :
    let c := Screen.safeChar ch
    0x20 ≤ c.toNat ∧ c.toNat ≠ 0x7f ∧ ¬ (0x80 ≤ c.toNat ∧ c.toNat < 0xa0) ∧
      Ideil.Core.Invisible.isFlagged c = false := by
  open Ideil.Core.Invisible in
  intro c
  simp only [c, Screen.safeChar]
  split
  · rename_i h
    simp only [Bool.or_eq_true, decide_eq_true_eq, beq_iff_eq] at h
    obtain ⟨a, b, d, e, _⟩ := IdeilProofs.Core.Invisible.controlShown_safe ch h
    exact ⟨a, b, d, e⟩
  · split
    · simp [isFlagged, kind?]
    · rename_i h1 h2
      simp only [Bool.or_eq_true, decide_eq_true_eq, beq_iff_eq, not_or, Bool.and_eq_true, not_and,
        Nat.not_lt] at h1 h2
      unfold markerOf
      split
      · rename_i k hk
        cases k <;> simp [marker, isFlagged, kind?]
      · rename_i hk
        refine ⟨by omega, by omega, by omega, by simp [isFlagged, hk]⟩

/-- A cell shows a blank only for a blank or a tab. Thus no control character, line separator, soft
hyphen or other marked character shows as a plain space. -/
theorem safeChar_blank (ch : Char) (h : Screen.safeChar ch = ' ') : ch = ' ' ∨ ch = '\t' := by
  open Ideil.Core.Invisible in
  simp only [Screen.safeChar] at h
  split at h
  · rename_i hc
    simp only [Bool.or_eq_true, decide_eq_true_eq, beq_iff_eq] at hc
    exact Or.inr ((IdeilProofs.Core.Invisible.controlShown_safe ch hc).2.2.2.2 h)
  · split at h
    · exact absurd h (by decide)
    · unfold markerOf at h
      split at h
      · rename_i k _
        cases k <;> exact absurd h (by decide)
      · exact Or.inl h

/-- An ordinary character is shown as itself. -/
example : Screen.safeChar 'a' = 'a' := by
  decide

/-- A move of a chrome op by (0, 0) points gives back the op itself. This is true for each op that
is not a `shift` and that is not fully outside the window. A move puts a `shift` into the fields of
its op when they can hold it. A move drops an op that is fully outside the window. -/
theorem translate_zero (op : ChromeOp) (ho : op.outside = false)
    (hs : ∀ a b o, op ≠ .shift a b o) : op.translate 0 0 = some op := by
  cases op <;>
    simp_all [ChromeOp.translate, ChromeOp.translateSub, ChromeOp.translateSub.keep,
      ChromeOp.translateSub.place, ChromeOp.floorPt, ChromeOp.ceilPt]
  omega

-- The statement is not vacuous: a rectangle, a clip and a sub-point rule come back unchanged.
example : (ChromeOp.rect 3 4 5 6 .default).translate 0 0 = some (.rect 3 4 5 6 .default) :=
  translate_zero _ (by decide) (by intro _ _ _ h; cases h)
#guard (ChromeOp.clip 1 2 3 4).translate 0 0 == some (.clip 1 2 3 4)
#guard (ChromeOp.rule 150 (-20) 300 40 .default).translate 0 0 ==
  some (.rule 150 (-20) 300 40 .default)

end IdeilProofs.Term.Screen
