/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Invisible

/-!
# Bidirectional and invisible characters

These are properties of `Ideil.Core.Invisible`. This module defines the set of characters that both
editors show as markers (Trojan Source). The set is exactly the listed code points. A marker is
never itself in the set. Thus the marker that is drawn instead of such a character cannot reorder
or hide text.

## Main statements

* `IdeilProofs.Core.Invisible.isFlagged_iff`: the flagged characters, by code point.
* `IdeilProofs.Core.Invisible.markerOf_not_flagged`: what `markerOf` returns is never flagged.
* `IdeilProofs.Core.Invisible.controlShown_safe`: for a C0 control or DEL, the result of
  `controlShown` is not a control character and not flagged. It is a space only for a tab.
-/

namespace IdeilProofs.Core.Invisible

open Ideil.Core.Invisible

/-- The flagged characters are exactly U+00AD, U+034F, U+061C, U+115F, U+1160, U+17B4, U+17B5,
U+180B–U+180F, U+200B–U+200F, U+2028–U+202E, U+2060–U+2064, U+2066–U+206F, U+3164,
U+FE00–U+FE0F, U+FEFF, U+FFA0, U+E0000–U+E007F and U+E0100–U+E01EF. -/
theorem isFlagged_iff (c : Char) :
    isFlagged c = true ↔
      c.toNat = 0x00AD ∨ c.toNat = 0x034F ∨ c.toNat = 0x061C ∨ c.toNat = 0x115F ∨
        c.toNat = 0x1160 ∨ c.toNat = 0x17B4 ∨ c.toNat = 0x17B5 ∨
        (0x180B ≤ c.toNat ∧ c.toNat ≤ 0x180F) ∨
        (0x200B ≤ c.toNat ∧ c.toNat ≤ 0x200F) ∨ (0x2028 ≤ c.toNat ∧ c.toNat ≤ 0x202E) ∨
        (0x2060 ≤ c.toNat ∧ c.toNat ≤ 0x2064) ∨ (0x2066 ≤ c.toNat ∧ c.toNat ≤ 0x206F) ∨
        c.toNat = 0x3164 ∨ (0xFE00 ≤ c.toNat ∧ c.toNat ≤ 0xFE0F) ∨ c.toNat = 0xFEFF ∨
        c.toNat = 0xFFA0 ∨ (0xE0000 ≤ c.toNat ∧ c.toNat ≤ 0xE007F) ∨
        (0xE0100 ≤ c.toNat ∧ c.toNat ≤ 0xE01EF) := by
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

/-- For each character `c`, `markerOf c` is not flagged. A flagged character becomes its marker
(`⇄` or `▯`), and all other characters stay the same. -/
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

/-- The soft hyphen and the line separator, which show as nothing in a name, are flagged and
drawn as `▯`. -/
example : markerOf '\u00AD' = '▯' ∧ markerOf '\u2028' = '▯' := by
  decide

/-- Every control picture `controlShown` uses lies in Unicode's Control Pictures block: the
character made from U+2400 plus a C0 code is that code point. -/
private theorem picture_toNat : ∀ n, n < 0x20 → (Char.ofNat (0x2400 + n)).toNat = 0x2400 + n := by
  decide

/-- Let `c` be a C0 control character or DEL. Then the glyph `controlShown c` is not a control
character (below U+0020, DEL, or U+0080 to U+009F), and it is not flagged. If this glyph is a
space, then `c` is a tab. -/
theorem controlShown_safe (c : Char) (h : c.toNat < 0x20 ∨ c.toNat = 0x7f) :
    let d := controlShown c
    0x20 ≤ d.toNat ∧ d.toNat ≠ 0x7f ∧ ¬ (0x80 ≤ d.toNat ∧ d.toNat < 0xa0) ∧
      isFlagged d = false ∧ (d = ' ' → c = '\t') := by
  intro d
  simp only [d, controlShown]
  split
  · rename_i ht
    simp only [beq_iff_eq] at ht
    exact ⟨by decide, by decide, by decide, by decide, fun _ => ht⟩
  · split
    · exact ⟨by decide, by decide, by decide, by decide, fun he => absurd he (by decide)⟩
    · split
      · rename_i _ _ hl
        have hp := picture_toNat c.toNat hl
        refine ⟨by omega, by omega, by omega, ?_, ?_⟩
        · simp only [isFlagged, kind?, hp]
          split
          · rfl
          · split
            · rename_i hb
              simp only [Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq] at hb
              omega
            · split
              · rename_i hi
                simp only [Bool.or_eq_true, beq_iff_eq, Bool.and_eq_true, decide_eq_true_eq] at hi
                omega
              · rfl
        · intro he
          have h32 : (Char.ofNat (0x2400 + c.toNat)).toNat = 32 := by rw [he]; rfl
          omega
      · rename_i h1 h2 h3
        simp only [beq_iff_eq] at h2
        omega

end IdeilProofs.Core.Invisible
