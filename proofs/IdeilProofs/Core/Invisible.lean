/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Invisible

/-!
# Bidirectional and invisible characters

Properties of `Ideil.Core.Invisible`, the set of characters both editors show as markers (Trojan
Source): the set is exactly the listed code points, and a marker is never itself in the set, so
what is drawn in place of such a character cannot reorder or hide text.

## Main statements

* `IdeilProofs.Core.Invisible.isFlagged_iff`: the flagged characters, by code point.
* `IdeilProofs.Core.Invisible.markerOf_not_flagged`: what `markerOf` returns is never flagged.
-/

namespace IdeilProofs.Core.Invisible

open Ideil.Core.Invisible

/-- The flagged characters are exactly U+061C, U+200B–U+200F, U+202A–U+202E, U+2060–U+2064,
U+2066–U+2069 and U+FEFF. -/
theorem isFlagged_iff (c : Char) :
    isFlagged c = true ↔
      c.toNat = 0x061C ∨ (0x200B ≤ c.toNat ∧ c.toNat ≤ 0x200F) ∨
        (0x202A ≤ c.toNat ∧ c.toNat ≤ 0x202E) ∨ (0x2060 ≤ c.toNat ∧ c.toNat ≤ 0x2064) ∨
        (0x2066 ≤ c.toNat ∧ c.toNat ≤ 0x2069) ∨ c.toNat = 0xFEFF := by
  simp only [isFlagged, kind?]
  split
  · simp only [Option.isSome_none, Bool.false_eq_true, false_iff]
    omega
  · split
    · simp only [Option.isSome_some, true_iff]
      rename_i h
      simp only [Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq] at h
      omega
    · split
      · simp only [Option.isSome_some, true_iff]
        rename_i h
        simp only [Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq] at h
        omega
      · simp only [Option.isSome_none, Bool.false_eq_true, false_iff]
        rename_i h1 h2 h3
        simp only [Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq, not_or,
          not_and, Nat.not_le] at h1 h2 h3
        omega

/-- The character drawn for any character is never flagged: a flagged one becomes its marker
(`⇄` or `▯`), any other stays itself. -/
theorem markerOf_not_flagged (c : Char) : isFlagged (markerOf c) = false := by
  unfold markerOf
  split
  · rename_i k _
    cases k <;> simp [marker, isFlagged, kind?]
  · rename_i h
    simp [isFlagged, h]

/-- The right-to-left override is flagged and drawn as `⇄`. -/
example : isFlagged '\u202E' = true ∧ markerOf '\u202E' = '⇄' := by
  decide

end IdeilProofs.Core.Invisible
