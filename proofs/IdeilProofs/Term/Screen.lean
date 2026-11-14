/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen

/-!
# Characters of the terminal editor's cells, and moved chrome

Properties of `Ideil.Term.Screen`. First `Ideil.Term.Screen.safeChar`, the character a cell of the terminal editor shows for
any character of a buffer, a message or a file name: it is never a control character (below
U+0020, DEL, U+0080 to U+009F) and never a bidirectional or invisible format character, so no cell
can make the terminal act or reorder the text it shows. That every character reaching the
terminal passes through `safeChar` (`Screen.putStr`, `Ansi.renderUpdates`) is a property of those
functions' loops, not proved here.

Then `ChromeOp.translate`, which moves a chrome op by whole points (the theme designer's previews,
the formula embeds): moving by nothing gives back every op that is not already a `shift` and is not
wholly outside the window. Two moves in a row draw what one move by their sum draws, but the ops
that say so are not always equal (a move that would take an op's fields below 0 wraps it in a
`shift`, and a later move may unwrap it), so that is not stated as an equation here.

## Main statements

* `IdeilProofs.Term.Screen.safeChar_safe`: the character shown is no control and no flagged
  character.
* `IdeilProofs.Term.Screen.translate_zero`: moving an op by nothing gives it back.
-/

namespace IdeilProofs.Term.Screen

open Ideil.Term

/-- Whatever the character, the one a cell shows for it is not a control character (below U+0020,
DEL, U+0080 to U+009F) and is not one of the bidirectional or invisible characters
`Ideil.Core.Invisible` flags. -/
theorem safeChar_safe (ch : Char) :
    let c := Screen.safeChar ch
    0x20 ≤ c.toNat ∧ c.toNat ≠ 0x7f ∧ ¬ (0x80 ≤ c.toNat ∧ c.toNat < 0xa0) ∧
      Ideil.Core.Invisible.isFlagged c = false := by
  open Ideil.Core.Invisible in
  intro c
  simp only [c, Screen.safeChar]
  split
  · simp [isFlagged, kind?]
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

/-- An ordinary character is shown as itself. -/
example : Screen.safeChar 'a' = 'a' := by
  decide

/-- Moving a chrome op by (0, 0) points gives back the op itself, for every op that is not a
`shift` (a `shift` is moved into its op's own fields when they can hold it) and is not wholly
outside the window (such an op is dropped). -/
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
