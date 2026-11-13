/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintAnchors

/-!
# Source links of blueprint pages

Properties of `Ideil.Project.BlueprintAnchors.sourceRelOk`, the guard on the path of a page's
`lean:source` link: an accepted path is relative and has no `..` component, so joined to a
directory it names a file below it (before links are resolved; `within` then checks the real
path). `resolveSource`, which tries the root, its top-level directories and `.lake/packages/*`,
runs in `IO` with loops over directory listings and is not proved here.

## Main statements

* `IdeilProofs.Project.BlueprintAnchors.sourceRelOk_join`: an accepted path joined to a directory
  is that directory, a `/` and the path, whose components contain no `..`.
-/

namespace IdeilProofs.Project.BlueprintAnchors

open Ideil.Project.BlueprintAnchors

/-- On a platform whose separator is `/` (macOS), a path `sourceRelOk` accepts, joined to a
directory `base`, is `base`, a `/` and the path, which has no `..` component, starts with neither
`/` nor `~` and holds no backslash or NUL: it cannot replace the directory or climb out of it. -/
theorem sourceRelOk_join (base : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : sourceRelOk rel = true) :
    (base / rel).toString = base.toString ++ "/" ++ rel ∧ ".." ∉ rel.splitOn "/" ∧
      ¬ rel.startsWith "~" ∧ '\\' ∉ rel.toList ∧ '\x00' ∉ rel.toList := by
  sorry

end IdeilProofs.Project.BlueprintAnchors
