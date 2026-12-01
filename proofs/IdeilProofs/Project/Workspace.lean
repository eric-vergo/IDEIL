/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Workspace

/-!
# Toolchain names

These are properties of the parser of `lean-toolchain` in `Ideil.Project.Workspace`. IDEiL looks
for the toolchain of a project in a directory under `toolchains/` of elan. This directory is one
path component. Thus a file of a project cannot make IDEiL run programs from a different location.

## Main statements

* `IdeilProofs.Project.Workspace.toolchainDir_one_component`: the directory is not empty, `.` or
  `..`, and holds no `/` and no NUL.
* `IdeilProofs.Project.Workspace.parseToolchain_no_dot`: an accepted name never starts with `.`.
-/

namespace IdeilProofs.Project.Workspace

open Ideil.Project

/-- The directory under `toolchains/` that a `lean-toolchain` text names is one path component. It
is not empty, not `.` and not `..`, and it has no `/` and no NUL. Thus `toolchains/<d>/bin` stays
in `toolchains/`. -/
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

/-- A name that `parseToolchain` accepts does not start with `.`. Thus the parser refuses `.`, `..`
and `.hidden`. -/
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
#guard toolchainDir? "leanprover/lean4:v4.36.0\n" == some "leanprover--lean4---v4.36.0"
#guard toolchainDir? ".." == none && toolchainDir? ".x" == none

end IdeilProofs.Project.Workspace
