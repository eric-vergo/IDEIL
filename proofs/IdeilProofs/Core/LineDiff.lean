/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.LineDiff

/-!
# What changed between two versions of a document's lines

These are properties of `Ideil.Core.LineDiff.of`. This function finds the change after each edit
in the editor, and the editor gives this change to the undo history and to the per-line caches.
The common prefix and the common suffix that it returns are common to the two versions. They do
not overlap in either version.

## Main statements

* `IdeilProofs.Core.LineDiff.Valid`: `d` describes the change from `old` to `new`.
* `IdeilProofs.Core.LineDiff.of_valid`: `LineDiff.of old new` describes it.
-/

namespace IdeilProofs.Core.LineDiff

open Ideil.Core

/-- `d` describes the change from `old` to `new`. The first `d.pre` lines of the two versions are
equal, and their last `d.suf` lines are equal. The two parts do not overlap in either version. -/
def Valid (d : Ideil.Core.LineDiff) (old new : Array String) : Prop :=
  d.pre + d.suf ≤ old.size ∧ d.pre + d.suf ≤ new.size ∧
    old.extract 0 d.pre = new.extract 0 d.pre ∧
    old.extract (old.size - d.suf) old.size = new.extract (new.size - d.suf) new.size

/-- The prefix loop. Let the first `a` lines of `old` and `new` be equal, with `a ≤ m`. Then the
loop returns `r` with `a ≤ r ≤ m`, and the first `r` lines are equal. -/
theorem preFrom_spec (old new : Array String) (m a : Nat) (ha : a ≤ m)
    (heq : ∀ i < a, old[i]! = new[i]!) :
    let r := LineDiff.preFrom old new m a
    a ≤ r ∧ r ≤ m ∧ ∀ i < r, old[i]! = new[i]! := by
  induction a using LineDiff.preFrom.induct old new m with
  | case1 a h ih =>
    rw [LineDiff.preFrom]; simp only [h, and_self, ↓reduceIte]
    have h2 : old[a]! = new[a]! := by simpa using h.2
    obtain ⟨h1, h3, h4⟩ := ih (by omega) (fun i hi => by
      rcases Nat.lt_succ_iff_lt_or_eq.mp hi with hi | rfl
      · exact heq i hi
      · exact h2)
    exact ⟨by omega, h3, h4⟩
  | case2 a h =>
    rw [LineDiff.preFrom]; simp only [h, ↓reduceIte]
    exact ⟨Nat.le_refl _, ha, heq⟩

/-- The suffix loop. Let the last `k` lines of `old` and `new` be equal, with `a + k` at most the
size of each array. Then the loop returns `r ≥ k`, and the last `r` lines are equal. Also, `a + r`
is at most the size of each array. -/
theorem sufFrom_spec (old new : Array String) (a k : Nat)
    (hk : a + k ≤ old.size ∧ a + k ≤ new.size)
    (heq : ∀ j < k, old[old.size - 1 - j]! = new[new.size - 1 - j]!) :
    let r := LineDiff.sufFrom old new a k
    k ≤ r ∧ a + r ≤ old.size ∧ a + r ≤ new.size ∧
      ∀ j < r, old[old.size - 1 - j]! = new[new.size - 1 - j]! := by
  induction k using LineDiff.sufFrom.induct old new a with
  | case1 k h ih =>
    rw [LineDiff.sufFrom]; simp only [h, and_self, ↓reduceIte]
    have h2 : old[old.size - 1 - k]! = new[new.size - 1 - k]! := by simpa using h.2.2
    obtain ⟨h1, h3, h4, h5⟩ := ih (by omega) (fun j hj => by
      rcases Nat.lt_succ_iff_lt_or_eq.mp hj with hj | rfl
      · exact heq j hj
      · exact h2)
    exact ⟨by omega, h3, h4, h5⟩
  | case2 k h =>
    rw [LineDiff.sufFrom]; simp only [h, ↓reduceIte]
    exact ⟨Nat.le_refl _, hk.1, hk.2, heq⟩

/-- If two ranges of `n` lines are in their arrays, and their lines are equal one by one, then the
two ranges are equal. -/
theorem extract_eq_of (a b : Array String) (i j : Nat) (n : Nat) (ha : i + n ≤ a.size)
    (hb : j + n ≤ b.size) (h : ∀ t < n, a[i + t]! = b[j + t]!) :
    a.extract i (i + n) = b.extract j (j + n) := by
  apply Array.ext
  · simp; omega
  · intro t h1 h2
    simp only [Array.size_extract] at h1 h2
    simp only [Array.getElem_extract]
    have := h t (by omega)
    simp only [getElem!_pos a (i + t) (by omega), getElem!_pos b (j + t) (by omega)] at this
    exact this

/-- `LineDiff.of old new` describes the change from `old` to `new`. -/
theorem of_valid (old new : Array String) : Valid (LineDiff.of old new) old new := by
  have hp := preFrom_spec old new (min old.size new.size) 0 (Nat.zero_le _) (by simp)
  dsimp only at hp
  simp only [LineDiff.of, Valid]
  generalize LineDiff.preFrom old new (min old.size new.size) 0 = a at hp ⊢
  have hs := sufFrom_spec old new a 0 (by omega) (by simp)
  dsimp only at hs
  generalize LineDiff.sufFrom old new a 0 = k at hs ⊢
  refine ⟨hs.2.1, hs.2.2.1, ?_, ?_⟩
  · have := extract_eq_of old new 0 0 a (by omega) (by omega) (fun t ht => by
      simpa using hp.2.2 t ht)
    simpa using this
  · have e1 : old.size = (old.size - k) + k := by omega
    have e2 : new.size = (new.size - k) + k := by omega
    have := extract_eq_of old new (old.size - k) (new.size - k) k (by omega) (by omega)
      (fun t ht => by
        have := hs.2.2.2 (k - 1 - t) (by omega)
        rw [show old.size - 1 - (k - 1 - t) = old.size - k + t by omega,
          show new.size - 1 - (k - 1 - t) = new.size - k + t by omega] at this
        exact this)
    rw [← e1, ← e2] at this
    exact this

/-- `of_valid` at work. -/
example : Valid (Ideil.Core.LineDiff.of #["a", "b"] #["a", "c"]) #["a", "b"] #["a", "c"] :=
  of_valid _ _

end IdeilProofs.Core.LineDiff
