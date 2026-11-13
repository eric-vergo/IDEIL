/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Recovery

/-!
# Recovery copy places

Properties of the pure part of `Ideil.Project.Recovery`: where recovery copies are kept and how a
copy is named. A copy's name is one path component, so `pathIn d canon` lies directly in the
recovery directory `d` whatever the file's path; the recovery directory is the settings folder's
`recover/` or, without one, the per-user temporary folder's `ideil-recover/`, and nothing else.

That the per-user temporary folder is never the shared `/tmp`, that the folder is created owner
only and that a copy is never written through a link are properties of the `IO` side
(`userTempDir`, `privateDir`, `Rt.IO.writePrivate`), not proved here.

## Main statements

* `IdeilProofs.Project.Recovery.fileName_one_component`: a copy's name is not empty, `.` or `..`
  and holds no `/`.
* `IdeilProofs.Project.Recovery.dirFrom_eq_some`: the two places a recovery directory can be.
-/

namespace IdeilProofs.Project.Recovery

open Ideil.Project.Recovery

/-- No hex digit is `/`. -/
private theorem digitChar_ne_slash : ∀ k, k < 16 → k.digitChar ≠ '/' := by
  decide

/-- No hex numeral holds `/`. -/
private theorem mem_toDigits (n : Nat) : ∀ c ∈ Nat.toDigits 16 n, c ≠ '/' := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    rw [Nat.toDigits_eq_ite (by decide)]
    split
    · rename_i h
      simp [digitChar_ne_slash n h]
    · intro c hc
      simp only [List.mem_append, List.mem_singleton] at hc
      rcases hc with hc | rfl
      · exact ih (n / 16) (by omega) c hc
      · exact digitChar_ne_slash _ (Nat.mod_lt _ (by decide))


/-- The name of a recovery copy is one path component: not empty, not `.` or `..`, without `/`,
whatever the canonical path it is made from. So `pathIn d canon` (`d / fileName canon`) lies
directly in `d`. -/
theorem fileName_one_component (canon : String) :
    fileName canon ≠ "" ∧ fileName canon ≠ "." ∧ fileName canon ≠ ".." ∧
      '/' ∉ (fileName canon).toList := by
  have hl : (fileName canon).toList =
      (List.replicate (16 - (Nat.toDigits 16 (fnv1a64 canon).toNat).length) '0' ++
        Nat.toDigits 16 (fnv1a64 canon).toNat) ++ '-' ::
      ((((canon.splitOn "/").getLast?.getD "").toList.take maxNameChars).map
        fun c => if nameChar c then c else '_') := by
    simp [fileName, Ideil.Core.Hex.hexLower]
  have hdash : '-' ∈ (fileName canon).toList := by simp [hl]
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; simp [h] at hdash
  · intro h; simp [h] at hdash
  · intro h; simp [h] at hdash
  · rw [hl]
    simp only [List.mem_append, List.mem_cons, List.mem_map, not_or]
    refine ⟨⟨?_, fun h => mem_toDigits _ _ h rfl⟩, by decide, ?_⟩
    · intro h; have := List.eq_of_mem_replicate h; exact absurd this (by decide)
    · rintro ⟨c, -, hc⟩
      split at hc
      · rename_i hn; subst hc; simp [nameChar] at hn
      · exact absurd hc (by decide)


/-- The recovery directory is `recover/` in the settings folder when there is one, else
`ideil-recover/` in the per-user temporary folder when there is one; with neither there is none,
and no copy is written. -/
theorem dirFrom_eq_some (home temp : Option System.FilePath) (d : System.FilePath) :
    dirFrom home temp = some d ↔
      (∃ h, home = some h ∧ d = h / "recover") ∨
        (home = none ∧ ∃ t, temp = some t ∧ d = t / "ideil-recover") := by
  rcases home with _ | h <;> rcases temp with _ | t <;>
    simp [dirFrom, dirIn, tempDirIn, eq_comm]

/-- Without a settings folder and a temporary folder there is no recovery directory. -/
theorem dirFrom_none : dirFrom none none = none := by
  rfl

end IdeilProofs.Project.Recovery
