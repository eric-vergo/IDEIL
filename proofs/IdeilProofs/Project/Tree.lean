/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree
import IdeilProofs.Support

/-!
# Workspace walks and symbolic links

These are properties of `Ideil.Project.Tree.walkEntry`. Each workspace walk (Go to File, Find and
Replace in Files, the sorry scan) uses this decision for each entry of a listed directory:

* A walk goes into an entry as into a real directory only if `lstat` reports a directory. `lstat`
  never follows a link.
* A walk follows a link into a directory, or lists a link, only on two conditions. The real path
  of the link must be in the real path of the workspace (`insideReal`). It must not be in a `.git`
  folder there (`underGit`). This real path has each link along it resolved, and the walk reads it
  directly after that `lstat`.

The statements are about the `IO` definition, for all values that the system calls return. Each
call is in the world that the call before it left. The C side is responsible for what `lstat`,
`stat` and `realpath(3)` do.

These statements are about one entry, not about the whole walk (`walkWith`, which is `partial` and
not proved here). Thus these facts are not covered:

* each real directory is walked one time, and thus a link cycle stops;
* the limits on files and depth;
* the walk skips an entry named `.git` before it asks `walkEntry` about it;
* what occurs below a followed link.

The `.git` rule proved here is the rule about links. The walk does not follow or list a link whose
real path is in a `.git` folder of the workspace. The walk follows a link after the real tree. It
lists the items below the link through the path of the link itself. Thus, if the target of a link
changes between the check and that later walk, the walk does not check the link again.

`Ideil.Rt.IO.removeAll`, the permanent delete, is a C call (`sysRemoveTree`). Thus its rule is the
responsibility of the C side, and it is not proved here. The rule is that a link at any location in
the tree is unlinked, and that nothing behind the link is touched.

## Main statements

* `IdeilProofs.Project.Tree.walkEntry_descend`: a walk goes into an entry as into a real directory
  only if it is an `lstat` directory.
* `IdeilProofs.Project.Tree.walkEntry_follow`: a walk follows a link into a directory only if the
  real path of the link is in the workspace. That real path must also not be in a `.git` folder
  there.
* `IdeilProofs.Project.Tree.walkEntry_list`: a listed entry is an `lstat` file, or a link whose
  real path is in the workspace, and not in a `.git` folder there.
* `IdeilProofs.Project.Tree.underGit_iff`: "in a `.git` folder" means that a component below the
  real path of the workspace is `.git`.
* `IdeilProofs.Project.Tree.insideReal_iff`: "inside" means the real path of the workspace itself,
  or a path below it. A sibling with the same prefix is outside.
-/

namespace IdeilProofs.Project.Tree

open Ideil.Project Ideil.Project.Tree
open IdeilProofs.Support

/-- What a walk's answer other than `skip` rests on. -/
private theorem walk_ok (rootReal : String) (p : System.FilePath) (w : Void IO.RealWorld)
    (r : WalkEntry) (w' : Void IO.RealWorld) (h : runIO (walkEntry rootReal p) w = .ok r w')
    (hr : r ≠ .skip) :
    ∃ st w₁, runIO (Ideil.Rt.IO.lstat p) w = .ok st w₁ ∧
      ((st.kind = .dir ∧ r = .dir) ∨ (st.kind = .file ∧ r = .file) ∨
        (st.kind = .link ∧ ∃ real w₂,
          runIO (ConfigDir.realPath? p.toString) w₁ = .ok (some real) w₂ ∧
          insideReal rootReal real = true ∧ underGit rootReal real = false ∧
          (r = .file ∨ r = .linkDir real))) := by
  unfold walkEntry inspectEntry at h
  simp only [runIO_bind, runIO_tryCatch, runIO_map] at h
  rcases hl : runIO (Ideil.Rt.IO.lstat p) w with ⟨st, w1⟩ | ⟨e, w1⟩
  · rw [hl] at h
    refine ⟨st, w1, rfl, ?_⟩
    rcases hk : st.kind <;> simp only [hk, runIO_pure, EST.Out.ok.injEq] at h
    · exact Or.inr (Or.inl ⟨rfl, h.1.symm⟩)
    · exact Or.inl ⟨rfl, h.1.symm⟩
    · exact absurd h.1.symm hr
    · refine Or.inr (Or.inr ⟨rfl, ?_⟩)
      simp only [runIO_bind] at h
      rcases hp : runIO (ConfigDir.realPath? p.toString) w1 with ⟨real?, w2⟩ | ⟨e, w2⟩
      · rw [hp] at h
        rcases real? with _ | real
        · simp only [runIO_bind, runIO_pure, EST.Out.ok.injEq] at h
          exact absurd h.1.symm hr
        · simp only at h
          split at h
          · rename_i hin
            rw [Bool.and_eq_true, Bool.not_eq_true'] at hin
            refine ⟨real, w2, rfl, hin.1, hin.2, ?_⟩
            simp only [runIO_bind, runIO_tryCatch, runIO_map] at h
            split at h
            · rename_i x w3 hx
              split at hx
              · simp only [EST.Out.ok.injEq] at hx
                obtain ⟨rfl, rfl⟩ := hx
                split at h <;> simp only [runIO_bind, runIO_pure, EST.Out.ok.injEq] at h
                · exact Or.inr h.1.symm
                · exact Or.inl h.1.symm
                · exact absurd h.1.symm hr
                · exact absurd h.1.symm hr
              · simp only [runIO_pure, EST.Out.ok.injEq] at hx
                obtain ⟨rfl, rfl⟩ := hx
                simp only [runIO_bind, runIO_pure, EST.Out.ok.injEq] at h
                exact absurd h.1.symm hr
            · simp at h
          · simp only [runIO_pure, EST.Out.ok.injEq] at h
            exact absurd h.1.symm hr
      · rw [hp] at h
        simp at h
  · rw [hl] at h
    simp only [runIO_bind, runIO_pure, EST.Out.ok.injEq] at h
    exact absurd h.1.symm hr

/-- A walk goes into the entry `p` as a real directory only when `lstat p` reports a directory.
`lstat` does not follow a link. -/
theorem walkEntry_descend (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok .dir w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .dir := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w .dir w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨hk, -⟩ | ⟨-, hr⟩ | ⟨_, _, _, _, _, _, hr⟩
  · exact hk
  · simp at hr
  · rcases hr with hr | hr <;> simp at hr

/-- A walk follows the entry `p` into the directory `real` only when `lstat p` reports a link with
these properties. The real path of the link (`ConfigDir.realPath?`, with each link along it
resolved) is read directly after that `lstat`. This real path is `real`, and it is in the real
path of the workspace (`insideReal`). It is not in a `.git` folder there (`underGit`). -/
theorem walkEntry_follow (rootReal real : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : walkEntry rootReal p w = .ok (.linkDir real) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .link ∧ ∃ w₂,
      ConfigDir.realPath? p.toString w₁ = .ok (some real) w₂ ∧
      insideReal rootReal real = true ∧ underGit rootReal real = false := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w (.linkDir real) w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨-, hr⟩ | ⟨-, hr⟩ | ⟨hk, real', w₂, hreal, hin, hgit, hr⟩
  · simp at hr
  · simp at hr
  · rcases hr with hr | hr
    · simp at hr
    · simp only [WalkEntry.linkDir.injEq] at hr
      subst hr
      exact ⟨hk, w₂, hreal, hin, hgit⟩

/-- A walk lists the entry `p` only when `lstat p` reports a file or a link. For a link, the real
path (`ConfigDir.realPath?`) is read directly after that `lstat`. This real path is in the real
path of the workspace (`insideReal`), and not in a `.git` folder there (`underGit`). -/
theorem walkEntry_list (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok .file w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧
      (st.kind = .file ∨ (st.kind = .link ∧ ∃ real w₂,
        ConfigDir.realPath? p.toString w₁ = .ok (some real) w₂ ∧
        insideReal rootReal real = true ∧ underGit rootReal real = false)) := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w .file w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨-, hr⟩ | ⟨hk, -⟩ | ⟨hk, real, w₂, hreal, hin, hgit, -⟩
  · simp at hr
  · exact Or.inl hk
  · exact Or.inr ⟨hk, real, w₂, hreal, hin, hgit⟩

/-- `insideReal` is true for the real path of the workspace itself and for a path below it. It is
not true for other paths. Thus a sibling folder whose name starts with the name of the workspace
is outside. -/
theorem insideReal_iff (rootReal real : String) :
    insideReal rootReal real = true ↔
      (real = rootReal ∨ real.startsWith (Ideil.Core.Path.withSlash rootReal) = true) := by
  simp [insideReal, Ideil.Core.Path.within]

/-- `underGit` is true for a real path exactly when two conditions are true. The path is not the
real path of the workspace. One of its components after the real path of the workspace and a slash
is `.git`. -/
theorem underGit_iff (rootReal real : String) :
    underGit rootReal real = true ↔
      (real ≠ rootReal ∧ ".git" ∈
        (real.drop (Ideil.Core.Path.withSlash rootReal).length).toString.splitOn "/") := by
  simp [underGit]

end IdeilProofs.Project.Tree
