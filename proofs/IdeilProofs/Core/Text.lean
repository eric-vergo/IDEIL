/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Text

/-!
# Cutting a line at a column

Properties of `Ideil.Core.Text.splitAtCol`, the cut the buffer's edits make: whichever way it finds
the cut (by bytes on an ASCII line, by a walk from the start or from the end otherwise), the two
parts are the line's characters before the column and from the column on.

## Main statements

* `IdeilProofs.Core.Text.splitAtCol_eq`: `splitAtCol s col` is
  `(String.ofList (s.toList.take col), String.ofList (s.toList.drop col))`.
* `IdeilProofs.Core.Text.ascii_of`: a string whose codepoint count equals its byte count has only
  one-byte characters.
-/

namespace IdeilProofs.Core.Text

open Ideil.Core

/-- The bytes of a string made from characters: the sum of their UTF-8 sizes. -/
theorem byteSize_ofList (l : List Char) :
    (String.ofList l).utf8ByteSize = (l.map Char.utf8Size).sum := by
  induction l with
  | nil => simp
  | cons c l ih =>
    rw [String.ofList_cons, String.utf8ByteSize_append, String.utf8ByteSize_singleton, ih]
    simp

/-- Characters as many as their UTF-8 bytes are one byte each. -/
theorem all_one_of_length (l : List Char) (h : l.length = (l.map Char.utf8Size).sum) :
    ∀ c ∈ l, c.utf8Size = 1 := by
  induction l with
  | nil => simp
  | cons c l ih =>
    have hc := c.utf8Size_pos
    have hl : l.length ≤ (l.map Char.utf8Size).sum := by
      clear ih h
      induction l with
      | nil => simp
      | cons d l ih2 => have := d.utf8Size_pos; simp; omega
    simp at h
    intro d hd
    simp at hd
    rcases hd with rfl | hd
    · omega
    · exact ih (by omega) d hd

/-- The copying loop of `String.Pos.Raw.extract` over one-byte characters, `k` bytes on from
byte `i`: the next `k` characters. -/
theorem go₂_ascii (l : List Char) (h : ∀ c ∈ l, c.utf8Size = 1) (i k : Nat) :
    String.Pos.Raw.extract.go₂ l ⟨i⟩ ⟨i + k⟩ = l.take k := by
  induction l generalizing i k with
  | nil => simp [String.Pos.Raw.extract.go₂]
  | cons c l ih =>
    cases k with
    | zero => simp [String.Pos.Raw.extract.go₂]
    | succ k =>
      have hc := h c (by simp)
      have hne : ¬ ((⟨i⟩ : String.Pos.Raw) = ⟨i + (k + 1)⟩) := by
        simp [String.Pos.Raw.ext_iff]
      simp only [String.Pos.Raw.extract.go₂, hne, ite_false]
      have : (⟨i⟩ : String.Pos.Raw) + c = ⟨i + 1⟩ := by
        simp [String.Pos.Raw.ext_iff, hc]
      rw [this, show i + (k + 1) = (i + 1) + k by omega, ih (fun d hd => h d (by simp [hd]))]
      simp


/-- The seeking loop of `String.Pos.Raw.extract` over one-byte characters: seeking `k` bytes on
from byte `i` drops `k` characters. -/
theorem go₁_ascii (l : List Char) (h : ∀ c ∈ l, c.utf8Size = 1) (i k : Nat)
    (e : String.Pos.Raw) :
    String.Pos.Raw.extract.go₁ l ⟨i⟩ ⟨i + k⟩ e =
      String.Pos.Raw.extract.go₂ (l.drop k) ⟨i + k⟩ e := by
  induction l generalizing i k with
  | nil => cases k <;> simp [String.Pos.Raw.extract.go₁, String.Pos.Raw.extract.go₂]
  | cons c l ih =>
    cases k with
    | zero => simp [String.Pos.Raw.extract.go₁]
    | succ k =>
      have hc := h c (by simp)
      have hne : ¬ ((⟨i⟩ : String.Pos.Raw) = ⟨i + (k + 1)⟩) := by
        simp [String.Pos.Raw.ext_iff]
      simp only [String.Pos.Raw.extract.go₁, hne, ite_false]
      have : (⟨i⟩ : String.Pos.Raw) + c = ⟨i + 1⟩ := by
        simp [String.Pos.Raw.ext_iff, hc]
      rw [this, show i + (k + 1) = (i + 1) + k by omega, ih (fun d hd => h d (by simp [hd]))]
      simp

/-- A string whose codepoint count equals its byte count (the test `splitAtCol` makes) has only
one-byte characters. -/
theorem ascii_of (s : String) (h : (s.length == s.utf8ByteSize) = true) :
    ∀ c ∈ s.toList, c.utf8Size = 1 := by
  apply all_one_of_length
  have := byteSize_ofList s.toList
  rw [String.ofList_toList] at this
  simp at h
  rw [← this, String.length_toList, h]

/-- On a string of one-byte characters, the bytes `[0, k)` are its first `k` characters. -/
theorem extract_prefix (s : String) (h : ∀ c ∈ s.toList, c.utf8Size = 1) (k : Nat) :
    String.Pos.Raw.extract s ⟨0⟩ ⟨k⟩ = String.ofList (s.toList.take k) := by
  simp only [String.Pos.Raw.extract]
  split
  · rename_i h0
    have : k = 0 := by simpa [String.Pos.Raw.le_iff] using h0
    subst this; simp
  · have := go₁_ascii s.toList h 0 0 ⟨k⟩
    simp only [Nat.add_zero, List.drop_zero] at this
    rw [show (0 : String.Pos.Raw) = ⟨0⟩ from rfl, this,
      show (⟨k⟩ : String.Pos.Raw) = ⟨0 + k⟩ by simp, go₂_ascii _ h]

/-- On a string of one-byte characters, the bytes from `k` to its end are its characters from the
`k`-th on. -/
theorem extract_suffix (s : String) (h : ∀ c ∈ s.toList, c.utf8Size = 1) (k : Nat) :
    String.Pos.Raw.extract s ⟨k⟩ ⟨s.toList.length⟩ = String.ofList (s.toList.drop k) := by
  simp only [String.Pos.Raw.extract]
  split
  · rename_i h0
    have : s.toList.length ≤ k := by simpa [String.Pos.Raw.le_iff] using h0
    rw [List.drop_eq_nil_of_le this]
  · rename_i h0
    have hk : k < s.toList.length := by simpa [String.Pos.Raw.le_iff] using h0
    have := go₁_ascii s.toList h 0 k ⟨s.toList.length⟩
    simp only [Nat.zero_add] at this
    rw [show (0 : String.Pos.Raw) = ⟨0⟩ from rfl, this,
      show (⟨s.toList.length⟩ : String.Pos.Raw) = ⟨k + (s.toList.length - k)⟩ by
      simp only [String.Pos.Raw.mk.injEq]; omega,
      go₂_ascii _ (fun c hc => h c (List.mem_of_mem_drop hc)),
      List.take_of_length_le (by simp)]

/-- The cut at column `col` is the line's characters before `col` and from `col` on, on every
path of `splitAtCol`. -/
theorem splitAtCol_eq (s : String) (col : Nat) :
    Text.splitAtCol s col =
      (String.ofList (s.toList.take col), String.ofList (s.toList.drop col)) := by
  simp only [Text.splitAtCol]
  split
  · rename_i h
    have ha := ascii_of s h
    rw [extract_prefix s ha, ← String.length_toList, extract_suffix s ha]
  · split
    · have hs := String.splits_nextn_startPos s col
      rw [hs.copy_sliceTo_eq, hs.copy_sliceFrom_eq]
    · have hs := String.splits_prevn_endPos s (s.length - col)
      rw [hs.copy_sliceTo_eq, hs.copy_sliceFrom_eq, String.length_toList]
      by_cases hc : col ≤ s.length
      · rw [show s.length - (s.length - col) = col by omega]
      · have h1 : s.toList.length ≤ col := by rw [String.length_toList]; omega
        rw [show s.length - (s.length - col) = s.length by omega, ← String.length_toList,
          List.take_of_length_le (Nat.le_refl _), List.take_of_length_le h1,
          List.drop_eq_nil_of_le (Nat.le_refl _), List.drop_eq_nil_of_le h1]

/-- `ascii_of`'s hypothesis is met by an ASCII line. -/
example : ∀ c ∈ "ab(c)".toList, c.utf8Size = 1 := ascii_of "ab(c)" rfl

end IdeilProofs.Core.Text
