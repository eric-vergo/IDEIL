/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Text

/-!
# The cut of a line at a column

These are properties of `Ideil.Core.Text.splitAtCol`, the cut that the edits of the buffer make.
They are also properties of its two parts alone, `takeCol` and `dropCol`. The function can find
the cut in different ways:

* by bytes on an ASCII line;
* by a walk from a remembered cut;
* by a walk from the start or from the end.

In each way, the two parts are the characters of the line before the column and from the column
on. The remembered cut (`Ideil.Core.Text.ColHint`) is only an optimization. It leads to the same
position as the search without it. Thus each cut and each window read through it is the same.

## Main statements

* `IdeilProofs.Core.Text.posOfCol_hint`, `window_hint`: a hint changes nothing. The values of
  `posOfCol s col h` and `window s a n h` are the same as without the hint.
* `IdeilProofs.Core.Text.posOfCol_splits`, `posOfCol_eq`: `posOfCol s col h` splits `s` into its
  first `col` characters and the rest. It is `s.startPos.nextn col`.
* `IdeilProofs.Core.Text.window_eq_of_not_ascii`: on a line that is not ASCII, the window is the
  characters `[a, a + n)`.
* `IdeilProofs.Core.Text.splitAtCol_eq`: `splitAtCol s col h` is
  `(String.ofList (s.toList.take col), String.ofList (s.toList.drop col))`.
* `IdeilProofs.Core.Text.takeCol_eq`, `dropCol_eq`: each part alone (`takeCol` or `dropCol`) is
  the same list of characters. Backspace and Delete use these two functions for their cut.
* `IdeilProofs.Core.Text.ascii_of`: if the number of code points of a string is equal to its
  number of bytes, then all its characters are one byte long.
-/

namespace IdeilProofs.Core.Text

open Ideil.Core

/-- The number of bytes of a string made from a list of characters is the sum of their UTF-8
sizes. -/
theorem byteSize_ofList (l : List Char) :
    (String.ofList l).utf8ByteSize = (l.map Char.utf8Size).sum := by
  induction l with
  | nil => simp
  | cons c l ih =>
    rw [String.ofList_cons, String.utf8ByteSize_append, String.utf8ByteSize_singleton, ih]
    simp

/-- If the length of a list of characters is equal to the sum of their UTF-8 sizes, then each
character is one byte long. -/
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

/-- On one-byte characters, the copy loop of `String.Pos.Raw.extract` from byte `i` to byte
`i + k` gives the next `k` characters. -/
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

/-- On one-byte characters, the seek loop of `String.Pos.Raw.extract` from byte `i` to byte
`i + k` drops `k` characters. -/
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

/-- If the number of code points of a string is equal to its number of bytes, then all its
characters are one byte long. `splitAtCol` makes this test. -/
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

/-- On a string of one-byte characters, the bytes from `k` to the end are the characters of the
string from the `k`-th character on. -/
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

/-- The walk without a hint splits the line into its first `col` characters and the rest. This
walk starts from the start or from the end, or it does not move on the empty line. -/
theorem posOfColWith_none_splits (s : String) (col : Nat) :
    (Text.posOfColWith s col .none).Splits (String.ofList (s.toList.take col))
      (String.ofList (s.toList.drop col)) := by
  simp only [Text.posOfColWith]
  split
  · rename_i e
    have e : s = "" := e.symm
    subst e
    have hn := String.splits_nextn_startPos "" col
    simp only [Text.ColHint.none, Nat.zero_le, ite_true, Nat.sub_zero]
    exact hn
  · split
    · exact String.splits_nextn_startPos s col
    · have hs := String.splits_prevn_endPos s (s.length - col)
      rw [String.length_toList] at hs
      by_cases hc : col ≤ s.length
      · rwa [show s.length - (s.length - col) = col by omega] at hs
      · have h1 : s.toList.length ≤ col := by rw [String.length_toList]; omega
        rw [show s.length - (s.length - col) = s.length by omega, ← String.length_toList,
          List.take_of_length_le (Nat.le_refl _), List.drop_eq_nil_of_le (Nat.le_refl _)] at hs
        rwa [List.take_of_length_le h1, List.drop_eq_nil_of_le h1]

/-- With each hint, `posOfCol` finds the same position as the walk without a hint. The remembered
cut of the buffer changes where the walk starts, but never where it stops. The definition itself
holds the proof that the walk of each hint splits the line at `col`. This statement is the
result of that proof. -/
theorem posOfCol_hint (s : String) (col : Nat) (h : Text.Hint) :
    Text.posOfCol s col h = Text.posOfCol s col := by
  rw [Subsingleton.elim h Text.Hint.none]

/-- For each hint, the position that `posOfCol` finds splits the line into its first `col`
characters and the rest. -/
theorem posOfCol_splits (s : String) (col : Nat) (h : Text.Hint) :
    (Text.posOfCol s col h).Splits (String.ofList (s.toList.take col))
      (String.ofList (s.toList.drop col)) := by
  rw [posOfCol_hint]
  exact posOfColWith_none_splits s col

/-- For each hint, `posOfCol` finds the position after the first `col` characters. -/
theorem posOfCol_eq (s : String) (col : Nat) (h : Text.Hint) :
    Text.posOfCol s col h = s.startPos.nextn col :=
  (posOfCol_splits s col h).pos_eq (String.splits_nextn_startPos s col)

/-- A window read through a hint is the window read without one. -/
theorem window_hint (s : String) (a n : Nat) (h : Text.Hint) :
    Text.window s a n h = Text.window s a n := by
  rw [Subsingleton.elim h Text.Hint.none]

/-- The window of a line that is not ASCII is its characters `[a, a + n)`. On an ASCII line, the
window is its bytes `[a, a + n)`, which are the same characters. This statement does not include
that ASCII path. -/
theorem window_eq_of_not_ascii (s : String) (a n : Nat) (h : Text.Hint)
    (hA : (s.length == s.utf8ByteSize) = false) :
    Text.window s a n h = String.ofList ((s.toList.drop a).take n) := by
  simp only [Text.window, hA, Bool.false_eq_true, ite_false]
  apply String.ext
  rw [String.toList_ofList, String.Slice.toList_copy_take,
    (posOfCol_splits s a h).copy_sliceFrom_eq, String.toList_ofList]

/-- The cut at column `col` gives the characters of the line before `col` and from `col` on. This
is true on each path of `splitAtCol` and for each hint. -/
theorem splitAtCol_eq (s : String) (col : Nat) (h : Text.Hint := .none) :
    Text.splitAtCol s col h =
      (String.ofList (s.toList.take col), String.ofList (s.toList.drop col)) := by
  simp only [Text.splitAtCol]
  split
  · rename_i hA
    have ha := ascii_of s hA
    rw [extract_prefix s ha, ← String.length_toList, extract_suffix s ha]
  · have hs := posOfCol_splits s col h
    rw [hs.copy_sliceTo_eq, hs.copy_sliceFrom_eq]

/-- The part before column `col` alone is the characters of the line before `col`. This is true on
the two paths of `takeCol` and for each hint. -/
theorem takeCol_eq (s : String) (col : Nat) (h : Text.Hint := .none) :
    Text.takeCol s col h = String.ofList (s.toList.take col) := by
  simp only [Text.takeCol]
  split
  · rename_i hA
    exact extract_prefix s (ascii_of s hA) col
  · exact (posOfCol_splits s col h).copy_sliceTo_eq

/-- The part from column `col` on alone is the characters of the line from `col` on. This is true
on the two paths of `dropCol` and for each hint. -/
theorem dropCol_eq (s : String) (col : Nat) (h : Text.Hint := .none) :
    Text.dropCol s col h = String.ofList (s.toList.drop col) := by
  simp only [Text.dropCol]
  split
  · rename_i hA
    rw [← String.length_toList]
    exact extract_suffix s (ascii_of s hA) col
  · exact (posOfCol_splits s col h).copy_sliceFrom_eq

/-- The hint an edit records at a join names the line it built and the join's column: an example
with a non-ASCII line. -/
example : (Text.ColHint.at "αβ" "γ").col = 2 ∧ (Text.ColHint.at "αβ" "γ").line = "αβγ" :=
  ⟨rfl, rfl⟩

/-- `window_eq_of_not_ascii`'s hypothesis is met by a line with a non-ASCII character. -/
example : ("aβc".length == "aβc".utf8ByteSize) = false := by decide

/-- `ascii_of`'s hypothesis is met by an ASCII line. -/
example : ∀ c ∈ "ab(c)".toList, c.utf8Size = 1 := ascii_of "ab(c)" rfl

end IdeilProofs.Core.Text
