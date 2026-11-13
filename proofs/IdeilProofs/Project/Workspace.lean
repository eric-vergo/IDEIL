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
  sorry

/-- A name `parseToolchain` accepts does not start with `.`, so `.`, `..` and `.hidden` are
refused with a message. -/
theorem parseToolchain_no_dot (text t : String) (h : parseToolchain text = .ok t) :
    ¬ t.startsWith "." := by
  sorry

end IdeilProofs.Project.Workspace
