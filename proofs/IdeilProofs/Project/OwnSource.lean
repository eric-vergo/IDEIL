/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.OwnSource

/-!
# Links into IDEiL's own source

Properties of `Ideil.Project.OwnSource`, which opens the file of an `ideil:source` link: the path
must pass `relOk` (relative, no `..`, a Lean, C or Objective-C file), and the file is opened only
when its real path lies below the source tree's real path. The statement about `resolve` is about
its `IO` definition, for whatever the system calls return (`fileExists`, `realpath(3)` through
`ConfigDir.canonical`); that those calls do what their names say is the C library's part.

## Main statements

* `IdeilProofs.Project.OwnSource.relOk_join`: an accepted path joined to the tree is the tree, a
  `/` and the path, with no `..` component.
* `IdeilProofs.Project.OwnSource.resolve_within`: a file `resolve` opens is `root / rel` for an
  accepted `rel`, and its real path starts with the tree's real path and a `/`.
-/

namespace IdeilProofs.Project.OwnSource

open Ideil.Project Ideil.Project.OwnSource

/-- An `IO` action run from world `w`: what its statements are about. -/
private def runIO {α : Type} (x : IO α) (w : Void IO.RealWorld) :
    EST.Out IO.Error IO.RealWorld α :=
  x w

/-- Running a bind runs the first action, then the second from its world. -/
private theorem runIO_bind {α β : Type} (x : IO α) (f : α → IO β) (w : Void IO.RealWorld) :
    runIO (x >>= f) w = (match runIO x w with
      | .ok a s => runIO (f a) s
      | .error e s => .error e s) := by
  unfold runIO
  show EST.bind x f w = _
  simp only [EST.bind]
  generalize x w = r
  cases r <;> rfl

/-- `pure` returns its value and leaves the world. -/
private theorem runIO_pure {α : Type} (a : α) (w : Void IO.RealWorld) :
    runIO (pure a : IO α) w = .ok a w := rfl

/-- On a `/` platform, a path not starting with `/` is joined after a `/`. -/
private theorem join_rel (base : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : ¬ rel.startsWith "/") :
    (base / rel).toString = base.toString ++ "/" ++ rel := by
  have hn : (System.FilePath.mk rel).isAbsolute = false := by
    simp only [System.FilePath.isAbsolute, System.FilePath.pathSeparators, hw, Bool.false_eq_true,
      ite_false, Bool.false_and, Bool.or_false, Id.run]
    rw [String.front_eq, String.front?_eq]
    simp only [String.startsWith_string_iff] at h
    rcases hl : rel.toList with _ | ⟨c, t⟩
    · simp
    · have : c ≠ '/' := by
        intro hc; apply h; subst hc; rw [hl]; exact ⟨t, by simp⟩
      simp [this]
  show (System.FilePath.join base ⟨rel⟩).toString = _
  simp [System.FilePath.join, hn, System.FilePath.pathSeparator, hw]

/-- On a platform whose separator is `/` (macOS), a path `relOk` accepts, joined to the source
tree, is the tree, a `/` and the path, which has no `..` component. -/
theorem relOk_join (root : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : relOk rel = true) :
    (root / rel).toString = root.toString ++ "/" ++ rel ∧ ".." ∉ rel.splitOn "/" := by
  simp only [relOk, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨⟨⟨⟨⟨-, h2⟩, -⟩, -⟩, -⟩, h6⟩, -⟩ := h
  exact ⟨join_rel root rel hw (by simp [h2]), by simpa using h6⟩

/-- A file `resolve root rel` opens is `root / rel` for a path `relOk` accepts, which
`fileExists` found; and the real paths `resolve` then read for the tree and the file, each in the
world the call before it left, are such that the file's starts with the tree's followed by a `/`:
a link inside the tree to elsewhere is not opened. -/
theorem resolve_within (root : System.FilePath) (rel : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : resolve root rel w = .ok (some p) w') :
    relOk rel = true ∧ p = root / rel ∧
      ∃ w₁ b w₂ q w₃, Ideil.Rt.IO.fileExists p w = .ok true w₁ ∧
        ConfigDir.canonical root.toString w₁ = .ok b w₂ ∧
        ConfigDir.canonical p.toString w₂ = .ok q w₃ ∧
        q.startsWith (Ideil.Core.Path.withSlash b) = true := by
  sorry
/-- The former statement, its worlds not tied. -/
private theorem resolve_within_old (root : System.FilePath) (rel : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : resolve root rel w = .ok (some p) w') :
    relOk rel = true ∧ p = root / rel ∧
      ∃ b q w₁ w₂ w₃, ConfigDir.canonical root.toString w₁ = .ok b w₂ ∧
        ConfigDir.canonical p.toString w₂ = .ok q w₃ ∧
        q.startsWith (Ideil.Core.Path.withSlash b) = true := by
  change runIO (resolve root rel) w = _ at h
  simp only [resolve, BlueprintAnchors.within] at h
  split at h
  · simp [runIO_pure] at h
  rename_i hr
  simp only [runIO_bind, runIO_pure] at h
  split at h
  · rename_i e1 w1 hfe
    split at h
    · rename_i c w2 hc
      split at h
      · rename_i hand
        simp only [runIO_pure, EST.Out.ok.injEq, Option.some.injEq] at h
        obtain ⟨rfl, -⟩ := h
        simp only [Bool.and_eq_true] at hand
        split at hc
        · rename_i b w3 hb
          split at hc
          · rename_i q w4 hq
            simp only [EST.Out.ok.injEq] at hc
            obtain ⟨rfl, -⟩ := hc
            exact ⟨by simpa using hr, rfl, b, q, _, w3, w4, hb, hq, hand.2⟩
          · simp at hc
        · simp at hc
      · simp [runIO_pure] at h
    · simp at h
  · simp at h

end IdeilProofs.Project.OwnSource
