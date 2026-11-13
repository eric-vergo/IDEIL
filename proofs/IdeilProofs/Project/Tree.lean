/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree

/-!
# Workspace walks and symbolic links

Properties of `Ideil.Project.Tree.walkEntry`, the one decision every workspace walk (Go to File,
Find and Replace in Files, the sorry scan) makes about an entry of a listed directory: a walk
descends only into what `lstat` (which never follows a link) reports as a directory, so a link to
a folder is never followed and a link cycle cannot trap a walk; a link is listed only when it
names a file whose real path lies below the workspace's real path. The statements are about the
`IO` definition, for whatever the system calls return; that `lstat`, `stat` and `realpath(3)` do
what their names say is the C side's part.

`Ideil.Rt.IO.removeAll`, the permanent delete, is `partial` (its recursion depth is the folder's),
so its rule (a link anywhere in the tree is unlinked, nothing behind it is touched) is not proved
here.

## Main statements

* `IdeilProofs.Project.Tree.walkEntry_descend`: a walk descends only into an `lstat` directory.
* `IdeilProofs.Project.Tree.walkEntry_list`: a listed entry is an `lstat` file, or a link whose
  real path lies below the workspace's.
-/

namespace IdeilProofs.Project.Tree

open Ideil.Project Ideil.Project.Tree

/-- A walk descends into the entry `p` only when `lstat p` (which does not follow a link) reports
a directory. -/
theorem walkEntry_descend (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok (some true) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .dir := by
  sorry

/-- A walk lists the entry `p` only when `lstat p` reports a file, or reports a link whose real
path (`ConfigDir.canonical`) starts with the workspace's real path and a `/`. -/
theorem walkEntry_list (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok (some false) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧
      (st.kind = .file ∨ (st.kind = .link ∧ ∃ real w₂ w₃,
        ConfigDir.canonical p.toString w₂ = .ok real w₃ ∧ real.startsWith (rootReal ++ "/"))) := by
  sorry

end IdeilProofs.Project.Tree
