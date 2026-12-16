/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Separators

/-!
# Changes to physical line ends

The statements compare the line ends in order. The representation of a uniform run can change.

## Main statements

* `splice_values` gives the surviving prefix, the inserted line ends and the surviving suffix.
* `splice_inverse` restores every boundary from the removed span.
-/

namespace IdeilProofs.Core.Separators

open Ideil.Core

/-- The specification of a change at the exact cut, including a cut between identical lines. -/
def SpliceLaw : Prop :=
  ∀ (s ins : Separators) (i n : Nat),
    (s.splice i n ins).values.toList =
      s.values.toList.take i ++ ins.values.toList ++ s.values.toList.drop (i + n)

/-- The specification of undo at a valid cut. -/
def InverseLaw : Prop :=
  ∀ (s ins : Separators) (i n : Nat), i + n ≤ s.size →
    ((s.splice i n ins).splice i ins.size (s.removed i n)).values = s.values

/-- Physical equality ignores the storage of uniform sequences. -/
def Same (x y : Endings) : Prop :=
  x.tags.values = y.tags.values ∧ x.finalNewline = y.finalNewline ∧ x.crlf = y.crlf

/-- Every accepted transaction has an executable inverse, including one produced by undo. -/
def TransactionLaw : Prop :=
  ∀ (x y : Endings) (cs back : List EndChange), x.finalNewline.toNat ≤ x.tags.size →
    x.run cs = some (y, back) →
      ∃ z redo, y.run back = some (z, redo) ∧ Same z x ∧
        ∃ w undo, z.run redo = some (w, undo) ∧ Same w y

/-- Expanding a sequence keeps its size. -/
theorem length_values (s : Separators) : s.values.toList.length = s.size := by
  cases s <;> simp [Separators.values, Separators.size]

/-- Expanding a concatenation gives the two expansions in order. -/
theorem append_values (s t : Separators) :
    (s.append t).values.toList = s.values.toList ++ t.values.toList := by
  unfold Separators.append
  split
  · rename_i h
    have he := List.eq_nil_of_length_eq_zero ((length_values s).trans h)
    simp [he]
  split
  · rename_i h
    have he := List.eq_nil_of_length_eq_zero ((length_values t).trans h)
    simp [he]
  cases s <;> cases t <;> simp [Separators.values]
  rename_i x n _ y m _
  by_cases hxy : x = y <;> simp [hxy, List.replicate_append_replicate]

/-- A slice expands to the given number of boundaries after the start. -/
theorem slice_values (s : Separators) (i j : Nat) :
    (s.slice i j).values.toList = (s.values.toList.drop i).take (j - i) := by
  cases s <;> simp [Separators.slice, Separators.values,
    List.drop_replicate, List.take_replicate]
  congr 1
  omega

/-- A splice keeps the exact prefix and suffix around the inserted boundaries. -/
theorem splice_values : SpliceLaw := by
  intro s ins i n
  unfold Separators.splice
  split
  · rename_i h
    have he := List.eq_nil_of_length_eq_zero ((length_values ins).trans h.2)
    simp [he, h.1]
  rw [append_values, append_values, slice_values, slice_values,
    List.take_of_length_le (l := s.values.toList.drop (i + n)) (by
      rw [List.length_drop, length_values]
      exact Nat.le_refl _)]
  simp

/-- Replacing the inserted span with the removed one restores all physical line ends. -/
theorem splice_inverse : InverseLaw := by
  intro s ins i n h
  apply Array.toList_inj.mp
  rw [splice_values, splice_values]
  have hi : (s.values.toList.take i).length = i := by
    rw [List.length_take, length_values, Nat.min_eq_left (by omega)]
  have hj : (s.values.toList.take i ++ ins.values.toList).length = i + ins.size := by
    rw [List.length_append, hi, length_values]
  rw [List.take_append_of_le_length (by omega), List.take_append_of_le_length (by omega),
    List.take_take, Nat.min_self, ← hj, List.drop_left]
  unfold Separators.removed
  rw [slice_values, Nat.add_sub_cancel_left, ← List.take_add, List.take_append_drop]

/-- An interior cut through mixed line ends satisfies the bound. -/
example : 1 + 1 ≤ (Separators.explicit #[.cr, .lf, .crlf]).size := by decide

end IdeilProofs.Core.Separators
