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

/-- What a walk's answer other than `none` rests on. -/
private theorem walk_ok (rootReal : String) (p : System.FilePath) (w : Void IO.RealWorld)
    (r : Option Bool) (w' : Void IO.RealWorld) (h : runIO (walkEntry rootReal p) w = .ok r w')
    (hr : r ≠ none) :
    ∃ st w₁, runIO (Ideil.Rt.IO.lstat p) w = .ok st w₁ ∧
      ((st.kind = .dir ∧ r = some true) ∨ (st.kind = .file ∧ r = some false) ∨
        (st.kind = .link ∧ r = some false ∧ ∃ real w₂ w₃,
          runIO (ConfigDir.canonical p.toString) w₂ = .ok real w₃ ∧
          real.startsWith (rootReal ++ "/") = true)) := by
  unfold walkEntry at h
  simp only [runIO_bind, runIO_tryCatch] at h
  rcases hl : runIO (Ideil.Rt.IO.lstat p) w with ⟨st, w1⟩ | ⟨e, w1⟩
  · rw [hl] at h
    simp only [ExceptT.run_pure, runIO_pure, EarlyReturn.runK] at h
    refine ⟨st, w1, rfl, ?_⟩
    rcases hk : st.kind <;> simp only [hk] at h
    · simp only [runIO_pure, EST.Out.ok.injEq] at h
      exact Or.inr (Or.inl ⟨rfl, h.1.symm⟩)
    · simp only [runIO_pure, EST.Out.ok.injEq] at h
      exact Or.inl ⟨rfl, h.1.symm⟩
    · simp only [runIO_pure, EST.Out.ok.injEq] at h
      exact absurd h.1.symm hr
    · simp only [runIO_bind, runIO_tryCatch, runIO_map] at h
      split at h
      · rename_i x w2 hx
        split at hx
        · simp only [EST.Out.ok.injEq] at hx
          obtain ⟨rfl, rfl⟩ := hx
          split at h
          · split at h
            · simp only [runIO_pure, EST.Out.ok.injEq] at h; exact absurd h.1.symm hr
            · simp only [runIO_bind] at h
              split at h
              · rename_i real w3 hreal
                simp only [runIO_pure, EST.Out.ok.injEq] at h
                split at h
                · rename_i hs
                  exact Or.inr (Or.inr ⟨rfl, h.1.symm, real, _, w3, hreal, hs⟩)
                · exact absurd h.1.symm hr
              · simp at h
          · simp only [runIO_pure, EST.Out.ok.injEq] at h; exact absurd h.1.symm hr
        · simp only [runIO_pure, EST.Out.ok.injEq] at hx
          obtain ⟨rfl, rfl⟩ := hx
          simp only [runIO_pure, EST.Out.ok.injEq] at h
          exact absurd h.1.symm hr
      · simp at h
  · rw [hl] at h
    simp only [EarlyReturnT.return, throw, throwThe] at h
    split at h
    · rename_i a s ha
      change EST.Out.ok (Except.error none) w1 = _ at ha
      simp only [EST.Out.ok.injEq] at ha
      obtain ⟨rfl, rfl⟩ := ha
      simp only [EarlyReturn.runK, runIO_pure, EST.Out.ok.injEq] at h
      exact absurd h.1.symm hr
    · rename_i ha
      change EST.Out.ok (Except.error none) w1 = _ at ha
      simp at ha

/-- A walk descends into the entry `p` only when `lstat p` (which does not follow a link) reports
a directory. -/
theorem walkEntry_descend (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok (some true) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧ st.kind = .dir := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w (some true) w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨hk, -⟩ | ⟨-, hr⟩ | ⟨-, hr, -⟩
  · exact hk
  · simp at hr
  · simp at hr

/-- A walk lists the entry `p` only when `lstat p` reports a file, or reports a link whose real
path (`ConfigDir.canonical`) starts with the workspace's real path and a `/`. -/
theorem walkEntry_list (rootReal : String) (p : System.FilePath) (w w' : Void IO.RealWorld)
    (h : walkEntry rootReal p w = .ok (some false) w') :
    ∃ st w₁, Ideil.Rt.IO.lstat p w = .ok st w₁ ∧
      (st.kind = .file ∨ (st.kind = .link ∧ ∃ real w₂ w₃,
        ConfigDir.canonical p.toString w₂ = .ok real w₃ ∧ real.startsWith (rootReal ++ "/"))) := by
  obtain ⟨st, w₁, hl, hk⟩ := walk_ok rootReal p w (some false) w' h (by simp)
  refine ⟨st, w₁, hl, ?_⟩
  rcases hk with ⟨-, hr⟩ | ⟨hk, -⟩ | ⟨hk, -, real, w₂, w₃, hreal, hs⟩
  · simp at hr
  · exact Or.inl hk
  · exact Or.inr ⟨hk, real, w₂, w₃, hreal, hs⟩

end IdeilProofs.Project.Tree
