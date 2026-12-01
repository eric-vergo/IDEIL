/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.OwnSource
import IdeilProofs.Support

/-!
# Links into IDEiL's own source

These are properties of `Ideil.Project.OwnSource`, which opens the file of an `ideil:source` link.
The path must pass `relOk`: it is relative, it has no `..`, and it is a Lean, C or Objective-C
file. IDEiL opens the file only when its real path is below the real path of the source tree. The
statement about `resolve` is about its `IO` definition, for all values that the system calls
return (`fileExists`, `realpath(3)` through `ConfigDir.canonical`). The C library is responsible
for what these calls do.

## Main statements

* `IdeilProofs.Project.OwnSource.relOk_join`: an accepted path joined to the tree is the tree, a
  `/` and the path, with no `..` component.
* `IdeilProofs.Project.OwnSource.resolve_within`: a file that `resolve` opens is `root / rel` for
  an accepted `rel`. Its real path starts with the real path of the tree and a `/`.
-/

namespace IdeilProofs.Project.OwnSource

open Ideil.Project Ideil.Project.OwnSource
open IdeilProofs.Support

/-- On a platform with the separator `/` (macOS), take a path that `relOk` accepts. Joined to the
source tree, it is the tree, a `/` and the path. The path has no `..` component. -/
theorem relOk_join (root : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : relOk rel = true) :
    (root / rel).toString = root.toString ++ "/" ++ rel ∧ ".." ∉ rel.splitOn "/" := by
  simp only [relOk, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨⟨⟨⟨⟨-, h2⟩, -⟩, -⟩, -⟩, h6⟩, -⟩ := h
  exact ⟨join_rel root rel hw (by simp [h2]), by simpa using h6⟩

/-- A file that `resolve root rel` opens is `root / rel`, for a path that `relOk` accepts and that
`fileExists` found. Then `resolve` reads the real paths of the tree and of the file. Each read
occurs in the world that the call before it left. The real path of the file starts with the real
path of the tree, followed by a `/`. Thus a link in the tree to a location outside it is not opened.
-/
theorem resolve_within (root : System.FilePath) (rel : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : resolve root rel w = .ok (some p) w') :
    relOk rel = true ∧ p = root / rel ∧
      ∃ w₁ b w₂ q w₃, Ideil.Rt.IO.fileExists p w = .ok true w₁ ∧
        ConfigDir.canonical root.toString w₁ = .ok b w₂ ∧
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
            exact ⟨by simpa using hr, rfl, _, b, w3, q, w4,
              by rw [hand.1] at hfe; exact hfe, hb, hq, hand.2⟩
          · simp at hc
        · simp at hc
      · simp [runIO_pure] at h
    · simp at h
  · simp at h

end IdeilProofs.Project.OwnSource
