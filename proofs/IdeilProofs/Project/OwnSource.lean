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

/-- On a platform whose separator is `/` (macOS), a path `relOk` accepts, joined to the source
tree, is the tree, a `/` and the path, which has no `..` component. -/
theorem relOk_join (root : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : relOk rel = true) :
    (root / rel).toString = root.toString ++ "/" ++ rel ∧ ".." ∉ rel.splitOn "/" := by
  sorry

/-- A file `resolve root rel` opens is `root / rel` for a path `relOk` accepts, and the real
paths `resolve` read for the tree and the file (in that order) are such that the file's starts
with the tree's followed by a `/`: a link inside the tree to elsewhere is not opened. -/
theorem resolve_within (root : System.FilePath) (rel : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : resolve root rel w = .ok (some p) w') :
    relOk rel = true ∧ p = root / rel ∧
      ∃ b q w₁ w₂ w₃, ConfigDir.canonical root.toString w₁ = .ok b w₂ ∧
        ConfigDir.canonical p.toString w₂ = .ok q w₃ ∧
        q.startsWith (Ideil.Core.Path.withSlash b) = true := by
  sorry

end IdeilProofs.Project.OwnSource
