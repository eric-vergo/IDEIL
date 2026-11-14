/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintAnchors
import IdeilProofs.Support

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
open IdeilProofs.Support

/-- On a platform whose separator is `/` (macOS), a path `sourceRelOk` accepts, joined to a
directory `base`, is `base`, a `/` and the path, which has no `..` component, starts with neither
`/` nor `~` and holds no backslash or NUL: it cannot replace the directory or climb out of it. -/
theorem sourceRelOk_join (base : System.FilePath) (rel : String)
    (hw : System.Platform.isWindows = false) (h : sourceRelOk rel = true) :
    (base / rel).toString = base.toString ++ "/" ++ rel ∧ ".." ∉ rel.splitOn "/" ∧
      ¬ rel.startsWith "~" ∧ '\\' ∉ rel.toList ∧ '\x00' ∉ rel.toList := by
  simp only [sourceRelOk, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, -⟩ := h
  refine ⟨join_rel base rel hw (by simp [h2]), by simpa using h6, by simp [h3], ?_, ?_⟩
  · simpa [String.contains_eq_contains_toSlice, String.Slice.contains_char_eq] using h4
  · simpa [String.contains_eq_contains_toSlice, String.Slice.contains_char_eq] using h5

-- The hypothesis can be met: a module path is accepted, a climbing or absolute one refused
-- (evaluated: `String.splitOn` does not reduce in the kernel).
#guard sourceRelOk "Cayley/Soundness/X.lean" && !sourceRelOk "../x.lean" && !sourceRelOk "/x.lean"

end IdeilProofs.Project.BlueprintAnchors
