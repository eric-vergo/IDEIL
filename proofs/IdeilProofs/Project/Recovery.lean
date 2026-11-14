/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Recovery
import IdeilProofs.Support

/-!
# Recovery copy places

Properties of `Ideil.Project.Recovery`: where recovery copies are kept and how a copy is named. A
copy's name is one path component, so `pathIn d canon` lies directly in the recovery directory `d`
whatever the file's path. The recovery directory the app uses (`Recovery.dir`, an `IO`
definition, stated for whatever its calls return) is the test mains' override, else the settings
folder's `recover/`, else `ideil-recover/` in the per-user temporary folder, and only when nothing
is at that name or what is there passed the private-directory check; nothing else.

That the per-user temporary folder is never the shared `/tmp`, that `privateDir` checks what its
name says, that the folder is created owner only and that a copy is never written through a link
are the C side's part (`userTempDir`, `privateDir`, `Rt.IO.writePrivate`), not proved here.

## Main statements

* `IdeilProofs.Project.Recovery.fileName_one_component`: a copy's name is not empty, `.` or `..`
  and holds no `/`.
* `IdeilProofs.Project.Recovery.dirFrom_eq_some_iff`: the settings folder's directory wins.
* `IdeilProofs.Project.Recovery.dir_some`: the places the app's recovery directory can be.
-/

namespace IdeilProofs.Project.Recovery

open Ideil.Project.Recovery IdeilProofs.Support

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

/-- The choice `dir` makes once the override is not set: the settings folder's `recover/` when
there is a settings folder, else what the temporary folder's side answered (`temp`), and nothing
else. -/
theorem dirFrom_eq_some_iff (home temp : Option System.FilePath) (d : System.FilePath) :
    dirFrom home temp = some d ↔
      (∃ h, home = some h ∧ d = h / "recover") ∨ (home = none ∧ temp = some d) := by
  rcases home with _ | h <;> simp [dirFrom, dirIn, eq_comm]

/-- The recovery directory the app uses (`Recovery.dir`) is one of three, for whatever its calls
return, each read in the world the one before left: the override the test mains set
(`dirOverride`); else the settings folder's `recover/` (`ConfigDir.dir`); else, without a settings
folder, `ideil-recover/` in the folder `userTempDir` answered, and then only when `fileExists`
found nothing at that name or `privateDir` accepted what is there. -/
theorem dir_some (w w' : Void IO.RealWorld) (d : System.FilePath)
    (h : Ideil.Project.Recovery.dir w = .ok (some d) w') :
    (∃ w₁, (dirOverride.get : IO (Option System.FilePath)) w = .ok (some d) w₁) ∨
      ∃ w₁, (dirOverride.get : IO (Option System.FilePath)) w = .ok none w₁ ∧
        ((∃ home w₂, Ideil.Project.ConfigDir.dir w₁ = .ok (some home) w₂ ∧
            d = home / "recover") ∨
          ∃ w₂ base w₃ e w₄ pv w₅, Ideil.Project.ConfigDir.dir w₁ = .ok none w₂ ∧
            userTempDir w₂ = .ok (some base) w₃ ∧ d = base / "ideil-recover" ∧
            Ideil.Rt.IO.fileExists d w₃ = .ok e w₄ ∧ privateDir d false w₄ = .ok pv w₅ ∧
            (e = false ∨ pv = true)) := by
  change runIO Ideil.Project.Recovery.dir w = _ at h
  simp only [Ideil.Project.Recovery.dir] at h
  rw [runIO_bind] at h
  rcases hg : runIO (dirOverride.get : IO (Option System.FilePath)) w with ⟨o, w1⟩ | ⟨e, w1⟩
  · rw [hg] at h
    rcases o with _ | d0
    · refine Or.inr ⟨w1, hg, ?_⟩
      simp only [runIO_bind] at h
      rcases hc : runIO Ideil.Project.ConfigDir.dir w1 with ⟨home, w2⟩ | ⟨e, w2⟩
      · rw [hc] at h
        rcases home with _ | hm
        · simp only [Option.isSome_none, Bool.false_eq_true, ↓reduceIte, tempDir, runIO_bind] at h
          rcases hu : runIO userTempDir w2 with ⟨base?, w3⟩ | ⟨e, w3⟩
          · rw [hu] at h
            rcases base? with _ | base
            · simp [runIO_pure, dirFrom, dirIn] at h
            · simp only [runIO_bind] at h
              rcases hf : runIO (Ideil.Rt.IO.fileExists (tempDirIn base)) w3 with
                ⟨e, w4⟩ | ⟨err, w4⟩
              · rw [hf] at h
                simp only at h
                rcases hpv : runIO (privateDir (tempDirIn base)) w4 with ⟨pv, w5⟩ | ⟨err, w5⟩
                · rw [hpv] at h
                  refine Or.inr ⟨w2, base, w3, e, w4, pv, w5, hc, hu, ?_⟩
                  cases e <;> cases pv <;>
                    simp_all [runIO_pure, dirFrom, dirIn, tempDirIn] <;>
                    exact ⟨h.1 ▸ hf, h.1 ▸ hpv⟩
                · rw [hpv] at h; simp at h
              · rw [hf] at h; simp at h
          · rw [hu] at h; simp at h
        · refine Or.inl ⟨hm, w2, hc, ?_⟩
          simp [runIO_bind, runIO_pure, dirFrom, dirIn] at h
          exact h.1.symm
      · rw [hc] at h; simp at h
    · simp only [runIO_pure, EST.Out.ok.injEq, Option.some.injEq] at h
      exact Or.inl ⟨w1, h.1 ▸ hg⟩
  · rw [hg] at h; simp at h

example : dirFrom (some "/h") (some "/t/ideil-recover") =
      some (("/h" : System.FilePath) / "recover") ∧
    dirFrom none (some "/t/ideil-recover") = some "/t/ideil-recover" :=
  ⟨(dirFrom_eq_some_iff _ _ _).mpr (Or.inl ⟨_, rfl, rfl⟩),
    (dirFrom_eq_some_iff _ _ _).mpr (Or.inr ⟨rfl, rfl⟩)⟩

end IdeilProofs.Project.Recovery
