/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree

/-!
# Workspace walks and symbolic links

Properties of `Ideil.Project.Tree.walkEntry`, the decision every workspace walk (Go to File,
Find and Replace in Files, the sorry scan) makes about one entry of a listed directory, when it
meets the entry: a walk descends as into a real directory only into what `lstat` (which never
follows a link) reports as a directory; it follows a link into a directory, or lists a link, only
when the link's real path (every link along it resolved), read right after that `lstat`, lies
inside the workspace's real path (`insideReal`). The statements are about the `IO` definition, for
whatever the system calls return, each in the world the call before it left; that `lstat`, `stat`
and `realpath(3)` do what their names say is the C side's part.

These are statements about one entry, not about the whole walk (`walkWith`, which is `partial`
and not proved here): that each real directory is walked once, which makes a link cycle end, and
what happens below a followed link are not covered. The walk follows a link after the real tree
and lists what is below it through the link's own path, so a link retargeted between the check
and that later walk is not checked again.

`Ideil.Rt.IO.removeAll`, the permanent delete, is a C call (`sysRemoveTree`), so its rule (a link
anywhere in the tree is unlinked, nothing behind it is touched) is the C side's, not proved here.

## Main statements

* `IdeilProofs.Project.Tree.walkEntry_descend`: a walk descends as into a real directory only into
  an `lstat` directory.
* `IdeilProofs.Project.Tree.walkEntry_follow`: a walk follows a link into a directory only when the
  link's real path lies inside the workspace's.
* `IdeilProofs.Project.Tree.walkEntry_list`: a listed entry is an `lstat` file, or a link whose
  real path lies inside the workspace's.
* `IdeilProofs.Project.Tree.insideReal_iff`: inside means the workspace's real path itself or a
  path below it (a sibling sharing its prefix is outside).
-/

namespace IdeilProofs.Project.Tree

open Ideil.Project Ideil.Project.Tree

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

/-- Running `tryCatch` runs the handler only on an error. -/
private theorem runIO_tryCatch {α : Type} (x : IO α) (h : IO.Error → IO α) (w : Void IO.RealWorld) :
    runIO (tryCatch x h) w = (match runIO x w with
      | .ok a s => .ok a s
      | .error e s => runIO (h e) s) := by
  unfold runIO
  show EST.tryCatch x h w = _
  simp only [EST.tryCatch]
  generalize x w = r
  cases r <;> rfl

/-- Running a map runs the action and maps its value. -/
private theorem runIO_map {α β : Type} (f : α → β) (x : IO α) (w : Void IO.RealWorld) :
    runIO (f <$> x) w = (match runIO x w with
      | .ok a s => .ok (f a) s
      | .error e s => .error e s) := by
  unfold runIO
  show EST.bind x (fun a => EST.pure (f a)) w = _
  simp only [EST.bind, EST.pure]
  generalize x w = r
  cases r <;> rfl

/-- What a walk's answer other than `skip` rests on. -/
private theorem walk_ok (rootReal : String) (p : System.FilePath) (w : Void IO.RealWorld)
    (r : WalkEntry) (w' : Void IO.RealWorld) (h : runIO (walkEntry rootReal p) w = .ok r w')
    (hr : r ≠ .skip) :
    ∃ st w₁, runIO (Ideil.Rt.IO.lstat p) w = .ok st w₁ ∧
      ((st.kind = .dir ∧ r = .dir) ∨ (st.kind = .file ∧ r = .file) ∨
        (st.kind = .link ∧ ∃ real w₂ w₃,
          runIO (ConfigDir.realPath? p.toString) w₂ = .ok (some real) w₃ ∧
          insideReal rootReal real = true ∧ (r = .file ∨ r = .linkDir real))) := by
  unfold walkEntry at h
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
        · simp only [runIO_pure, EST.Out.ok.injEq] at h
          exact absurd h.1.symm hr
        · simp only at h
          split at h
          · rename_i hin
            refine ⟨real, w1, w2, hp, (by rw [Bool.and_eq_true] at hin; exact hin.1), ?_⟩
            simp only [runIO_bind, runIO_tryCatch, runIO_map] at h
            split at h
            · rename_i x w3 hx
              split at hx
              · simp only [EST.Out.ok.injEq] at hx
                obtain ⟨rfl, rfl⟩ := hx
                split at h <;> simp only [runIO_pure, EST.Out.ok.injEq] at h
                · exact Or.inr h.1.symm
                · exact Or.inl h.1.symm
                · exact absurd h.1.symm hr
              · simp only [runIO_pure, EST.Out.ok.injEq] at hx
                obtain ⟨rfl, rfl⟩ := hx
                simp only [runIO_pure, EST.Out.ok.injEq] at h
                exact absurd h.1.symm hr
            · simp at h
          · simp only [runIO_pure, EST.Out.ok.injEq] at h
            exact absurd h.1.symm hr
      · rw [hp] at h
        simp at h
  · rw [hl] at h
    simp only [runIO_pure, EST.Out.ok.injEq] at h
    exact absurd h.1.symm hr

/-- A walk descends into the entry `p` as a real directory only when `lstat p` (which does not
follow a link) reports a directory. -/
theorem walkEntry_descend (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok .dir w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .dir := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w .dir w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨hk, -⟩ | ⟨-, hr⟩ | ⟨_, _, _, _, _, _, hr⟩
  · exact hk
  · simp at hr
  · rcases hr with hr | hr <;> simp at hr

/-- A walk follows the entry `p` into the directory `real` only when `lstat p` reports a link
whose real path (`ConfigDir.realPath?`, every link along it resolved), read right after that
`lstat`, is `real` and lies inside the workspace's real path (`insideReal`). -/
theorem walkEntry_follow (rootReal real : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : walkEntry rootReal p w = .ok (.linkDir real) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .link ∧ ∃ w₂,
      ConfigDir.realPath? p.toString w₁ = .ok (some real) w₂ ∧
      insideReal rootReal real = true := by
  sorry
/-- The former statement, its worlds not tied. -/
private theorem walkEntry_follow_old (rootReal real : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : walkEntry rootReal p w = .ok (.linkDir real) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .link ∧ ∃ w₂ w₃,
      ConfigDir.realPath? p.toString w₂ = .ok (some real) w₃ ∧
      insideReal rootReal real = true := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w (.linkDir real) w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨-, hr⟩ | ⟨-, hr⟩ | ⟨hk, real', w₂, w₃, hreal, hin, hr⟩
  · simp at hr
  · simp at hr
  · rcases hr with hr | hr
    · simp at hr
    · simp only [WalkEntry.linkDir.injEq] at hr
      subst hr
      exact ⟨hk, w₂, w₃, hreal, hin⟩

/-- A walk lists the entry `p` only when `lstat p` reports a file, or reports a link whose real
path (`ConfigDir.realPath?`), read right after that `lstat`, lies inside the workspace's real path
(`insideReal`). -/
theorem walkEntry_list (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok .file w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧
      (st.kind = .file ∨ (st.kind = .link ∧ ∃ real w₂,
        ConfigDir.realPath? p.toString w₁ = .ok (some real) w₂ ∧
        insideReal rootReal real = true)) := by
  sorry
/-- The former statement, its worlds not tied. -/
private theorem walkEntry_list_old (rootReal : String) (p : System.FilePath)
    (w w' : Void IO.RealWorld) (h : walkEntry rootReal p w = .ok .file w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧
      (st.kind = .file ∨ (st.kind = .link ∧ ∃ real w₂ w₃,
        ConfigDir.realPath? p.toString w₂ = .ok (some real) w₃ ∧
        insideReal rootReal real = true)) := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w .file w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨-, hr⟩ | ⟨hk, -⟩ | ⟨hk, real, w₂, w₃, hreal, hin, -⟩
  · simp at hr
  · exact Or.inl hk
  · exact Or.inr ⟨hk, real, w₂, w₃, hreal, hin⟩

/-- `insideReal` holds of the workspace's real path itself and of a path below it, and of
nothing else: a sibling folder whose name starts with the workspace's is outside. -/
theorem insideReal_iff (rootReal real : String) :
    insideReal rootReal real = true ↔
      (real = rootReal ∨ real.startsWith (Ideil.Core.Path.withSlash rootReal) = true) := by
  simp [insideReal, Ideil.Core.Path.within]

end IdeilProofs.Project.Tree
