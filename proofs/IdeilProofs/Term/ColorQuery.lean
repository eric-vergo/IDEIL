/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.ColorQuery

/-!
# The color answers of the terminal

These are properties of `Ideil.Term.ColorQuery`. This module reads strictly the answers of the
terminal to the color queries of IDEiL, because the answers are untrusted input. An accepted answer
names one of the 18 store entries, and it comes from a body of at most `maxBody` bytes. An answer
is never typed into the editor. This is a property of the OSC arm of the input decoder
(`Ideil.Term.Input`), and it is not proved here.

## Main statements

* `IdeilProofs.Term.ColorQuery.reply_color_bounds`: the entry of an accepted answer is below
  `entries`, and its body is at most `maxBody` bytes.
-/

namespace IdeilProofs.Term.ColorQuery

open Ideil.Term.ColorQuery

/-- A decimal digit's value is below 10. -/
private theorem dig_lt (a : UInt8) (x : Nat)
    (h : (if (decide (a ≥ 48) && decide (a ≤ 57)) = true then some (a.toNat - 48) else none) =
      some x) : x < 10 := by
  split at h
  · rename_i hc
    simp only [Option.some.injEq] at h
    simp only [Bool.and_eq_true, decide_eq_true_eq, ge_iff_le, UInt8.le_iff_toNat_le] at hc
    have : (57 : UInt8).toNat = 57 := rfl
    omega
  · simp at h

/-- A palette index that was read is below 16. -/
private theorem index_lt (bs : List UInt8) (n : Nat) (r : List UInt8) (h : index bs = .ok n r) :
    n < 16 := by
  unfold index at h
  simp only at h
  split at h
  · simp at h
  split at h
  · simp at h
  rename_i x hx
  have hx10 := dig_lt _ x hx
  split at h
  · simp at h
  · simp only [Res.ok.injEq] at h; omega
  split at h
  · simp at h
  rename_i y hy
  split at h
  · simp at h
  rename_i hc
  simp only [Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq, not_or, Nat.not_le] at hc
  simp only [Res.bind] at h
  split at h
  · simp only [Res.ok.injEq] at h; omega
  · simp at h
  · simp at h

/-- A store entry that was read is below `entries`. -/
private theorem entry_lt (bs : List UInt8) (i : Nat) (r : List UInt8) (h : entry bs = .ok i r) :
    i < entries := by
  unfold entry at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · simp only [Res.bind] at h; split at h <;> simp at h; simp [entries]; omega
    · simp only [Res.bind] at h; split at h <;> simp at h; simp [entries]; omega
    · simp at h
  · simp only [Res.bind] at h
    split at h
    · rename_i n r1 hl
      split at h
      · rename_i k r2 hk
        simp at h
        have := index_lt _ _ _ hk
        simp [entries]; omega
      · simp at h
      · simp at h
    · simp at h
    · simp at h
  · simp at h

/-- An answer that `reply` accepts names a store entry below `entries`. There are 18 entries: the
foreground, the background and the 16 palette entries. The answer was read from a body of at most
`maxBody` bytes. -/
theorem reply_color_bounds (body : List UInt8) (i : Nat) (w : UInt32)
    (h : reply body = .color i w) : i < entries ∧ body.length ≤ maxBody := by
  unfold reply at h
  split at h
  · simp at h
  · rename_i hl
    refine ⟨?_, by omega⟩
    split at h
    · rename_i i' w' r hp
      simp at h; obtain ⟨rfl, -⟩ := h
      unfold parse at hp
      simp only [Res.bind] at hp
      split at hp
      · rename_i i0 r0 he
        have := entry_lt _ _ _ he
        repeat' split at hp
        all_goals simp only [Res.ok.injEq, Prod.mk.injEq, reduceCtorEq] at hp
        exact hp.1.1 ▸ this
      all_goals simp at hp
    · simp at h

-- The hypothesis can be met: a terminal's answer for the background, `11;rgb:ffff/ffff/ffff`, is
-- accepted (`Reply` has no decidable equality, so this is evaluated).
#guard reply [0x31, 0x31, 0x3b, 0x72, 0x67, 0x62, 0x3a, 0x66, 0x66, 0x2f, 0x66, 0x66, 0x2f,
  0x66, 0x66] == .color 1 0xFFFFFFFF

end IdeilProofs.Term.ColorQuery
