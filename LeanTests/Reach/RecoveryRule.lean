/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.Graph

/-!
# The recovery rule of the reach gate

A recovery copy, or the folder of an instance, of another computer is never removed, renamed or
written by this computer (`docs/SECURITY.md` S-11). In `Ideil/Project/Recovery.lean` every such
change takes an `Ours` (`Recovery.ours?`), whose constructor is private to that file. This rule
holds the code outside that file to it, on the built environment of the programs: no declaration
outside `Ideil.Project.Recovery` refers both to a constant of `Ideil.Project.Recovery` and to a
function that removes, renames or writes a file by its path (`changers`), unless
`LeanTests/Reach/Allow.lean` (`recoveryAllow`) names it with its reason (its write is not under
the recovery folder). So a path that the code gets from the recovery functions and changes in the
same declaration is a finding: it must go through `Recovery.ours?`.

What it does not see: a recovery path handed to a helper that does not itself refer to the
recovery functions (the helper changes it unseen), or one kept in a structure and changed
elsewhere. The creation of a missing folder (`mkdir`, `ensureDir`, `ensureRoot`) is not a change
of this rule: it removes and overwrites nothing.
-/

open Lean

namespace LeanTests.Reach.RecoveryRule

/-- The module whose constants are the recovery folder's functions. -/
def recoveryModule : Name := `Ideil.Project.Recovery

/-- The functions that remove, rename or write a file or a folder by its path: the runtime's
(`Ideil.Rt.IO`) and the toolchain's (`IO.FS`). -/
def changers : Array Name :=
  #[`Ideil.Rt.IO.remove, `Ideil.Rt.IO.removeAll, `Ideil.Rt.IO.rename,
    `Ideil.Rt.IO.renameExclusive, `Ideil.Rt.IO.writeBytes, `Ideil.Rt.IO.writeFile,
    `Ideil.Rt.IO.writePrivate, `Ideil.Rt.IO.writeDurable, `Ideil.Rt.IO.sysUnlink,
    `Ideil.Rt.IO.sysRmdir, `Ideil.Rt.IO.sysRename, `Ideil.Rt.IO.sysRenameExcl,
    `Ideil.Rt.IO.sysRemoveTree, `Ideil.Rt.IO.sysOpenExcl, `Ideil.Rt.IO.Fd.openWrite,
    `Ideil.Rt.IO.Fd.openPrivate, `IO.FS.removeFile, `IO.FS.removeDir, `IO.FS.removeDirAll,
    `IO.FS.rename, `IO.FS.writeFile, `IO.FS.writeBinFile]

/-- The findings of `w`, as `R <module> <declaration> <recovery constant> <changer>` lines: each
declaration outside the recovery module (and outside the toolchain and the tests) that refers to a
constant of the recovery module and to one of `changers`, by the declaration that holds it
(`World.owners`); and `RM <changer>` for each changer that `w` holds (so a stale name is seen). -/
def lines (w : World) : Array String := Id.run do
  let own := w.owners
  let mut out : Std.HashSet String := {}
  for (n, ci) in w.env.constants.map₁ do
    unless w.isSubject n do continue
    let m := w.moduleOf n
    if m == recoveryModule || (`LeanTests).isPrefixOf m then continue
    let uses := w.uses ci
    let some r := uses.find? (w.moduleOf · == recoveryModule) | continue
    let some c := uses.find? changers.contains | continue
    let decl := (privateToUserName (own.getD n n)).eraseMacroScopes
    out := out.insert s!"R\t{m}\t{decl}\t{privateToUserName r}\t{c}"
  for c in changers do
    if w.env.contains c then out := out.insert s!"RM\t{c}"
  return out.toArray

end LeanTests.Reach.RecoveryRule
