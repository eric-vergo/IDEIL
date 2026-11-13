/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Workspace

/-!
# Toolchain names

Properties of the `lean-toolchain` parsing in `Ideil.Project.Workspace`: the directory IDEiL looks
in for a project's toolchain is one path component under elan's `toolchains/`, so a project's file
cannot make IDEiL run programs from elsewhere (elan's own proxies one level up, for one).

## Main statements

* `IdeilProofs.Project.Workspace.toolchainDir_one_component`: the directory is not empty, `.` or
  `..`, and holds no `/` and no NUL.
* `IdeilProofs.Project.Workspace.parseToolchain_no_dot`: an accepted name never starts with `.`.
-/

namespace IdeilProofs.Project.Workspace

open Ideil.Project

/-- The directory under `toolchains/` that a `lean-toolchain` text names is one path component:
not empty, not `.` or `..`, without `/` and without NUL; so `toolchains/<d>/bin` stays inside
`toolchains/`. -/
theorem toolchainDir_one_component (text d : String) (h : toolchainDir? text = some d) :
    d ≠ "" ∧ d ≠ "." ∧ d ≠ ".." ∧ '/' ∉ d.toList ∧ '\x00' ∉ d.toList := by
  unfold toolchainDir? at h
  split at h
  · simp at h
  · simp only at h
    split at h
    · rename_i hd
      simp only [Option.some.injEq] at h
      subst h
      simp only [isOneComponent, Bool.and_eq_true, Bool.not_eq_true', bne_iff_ne, ne_eq,
        String.contains_eq_contains_toSlice, String.Slice.contains_char_eq, String.copy_toSlice,
        decide_eq_false_iff_not] at hd
      obtain ⟨⟨⟨⟨he, h1⟩, h2⟩, h3⟩, h4⟩ := hd
      exact ⟨fun h => by simp [h] at he, h1, h2, h3, h4⟩
    · simp at h

/-- A name `parseToolchain` accepts does not start with `.`, so `.`, `..` and `.hidden` are
refused with a message. -/
theorem parseToolchain_no_dot (text t : String) (h : parseToolchain text = .ok t) :
    ¬ t.startsWith "." := by
  unfold parseToolchain at h
  simp only at h
  repeat (split at h; · simp at h)
  rename_i hd
  simp only [Except.ok.injEq] at h
  subst h
  simpa using hd

-- The hypotheses can be met: elan's usual name maps to one directory (evaluated, since the
-- kernel does not reduce `String.trimAscii`); `..` and `.x` are refused.
#guard toolchainDir? "leanprover/lean4:v4.35.0\n" == some "leanprover--lean4---v4.35.0"
#guard toolchainDir? ".." == none && toolchainDir? ".x" == none

end IdeilProofs.Project.Workspace
