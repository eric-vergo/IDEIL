/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve

/-!
# The static site server

Properties of `Ideil.Project.Serve`, the in-process server of the manual and the blueprint sites:
the path resolution of a request target never yields a `..` segment.

## Main statements

* `IdeilProofs.Project.Serve.resolvePath_no_dotdot`: a resolved file or directory has no `..`
  segment.
-/

namespace IdeilProofs.Project.Serve

open Ideil.Project.Serve

/-- The server's path resolution never yields a `..` segment: whatever the request target, a
resolved file or directory has none. That the file the server then opens lies inside its root is
a property of `respond` over its file system, not of the path alone. -/
theorem resolvePath_no_dotdot (t : String) (segs : List String) (dirSlash : Bool)
    (h : resolvePath t = .file segs ∨ resolvePath t = .dir segs dirSlash) : ".." ∉ segs := by
  simp only [resolvePath] at h
  split at h
  · simp at h
  · split at h
    · simp at h
    · rename_i p _
      split at h
      · simp at h
      · rename_i hno
        simp only [Bool.or_eq_true, not_or] at hno
        have hany := hno.1.1
        simp only [List.any_eq_true, beq_iff_eq, not_exists, not_and] at hany
        intro hmem
        split at h <;> rcases h with h | h <;> simp at h <;>
          (first | (obtain ⟨rfl, -⟩ := h) | subst h) <;>
          exact hany ".." (by simpa using hmem) rfl

end IdeilProofs.Project.Serve
