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
* `IdeilProofs.Core.Invisible.controlShown_safe`: what `controlShown` returns for a C0 control or
  DEL is no control character, not flagged, and not a blank unless the character was a tab.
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

/-- The soft hyphen and the line separator, which show as nothing in a name, are flagged and
drawn as `▯`. -/
example : markerOf '\u00AD' = '▯' ∧ markerOf '\u2028' = '▯' := by
  decide

/-- Every control picture `controlShown` uses lies in Unicode's Control Pictures block: the
character made from U+2400 plus a C0 code is that code point. -/
private theorem picture_toNat : ∀ n, n < 0x20 → (Char.ofNat (0x2400 + n)).toNat = 0x2400 + n := by
  decide

/-- For a C0 control character or DEL `c`, the glyph `controlShown` gives is not a control
character (below U+0020, DEL, U+0080 to U+009F) and not flagged, and it is a blank only for a
tab: no other control shows as a plain space or as nothing. -/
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
