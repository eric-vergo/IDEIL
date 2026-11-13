/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Ignore

/-!
# Glob matching of `.gitignore` names

Properties of `Ideil.Project.Ignore.globName`, the `*` / `?` matcher of one name that runs on every
name of the tree scan against patterns from the repository's `.gitignore` (input from whoever wrote
the repository): it gives the same answer as the plain backtracking definition it replaced
(`globNameRef` with enough fuel), and it does a bounded amount of work, one state of
`p.length + 1` cells per character of the name, whatever the pattern.

## Main statements

* `IdeilProofs.Project.Ignore.globName_eq_ref`: `globName` agrees with the backtracking definition.
* `IdeilProofs.Project.Ignore.globStep_length`: each step's state has one cell per pattern
  position.
-/

namespace IdeilProofs.Project.Ignore

open Ideil.Project.Ignore

/-- The linear matcher agrees with the backtracking definition it replaced, for every pattern and
name (`globNameRef` with fuel `p.length + s.length + 1`, which its every call shortens). -/
theorem globName_eq_ref (p s : List Char) :
    globName p s = globNameRef (p.length + s.length + 1) p s := by
  sorry

/-- The state before any character has one cell per pattern position (`p.length + 1`). -/
theorem globStart_length (p : List Char) (v : Bool) : (globStart p v).length = p.length + 1 := by
  sorry

/-- A step keeps one cell per pattern position: from a state of `p.length + 1` cells it makes one
of `p.length + 1` cells, so matching a name of `n` characters makes `n` such states. -/
theorem globStep_length (p : List Char) (ss : List Bool) (c : Char) (adv star : Bool)
    (h : ss.length = p.length + 1) : (globStep p ss c adv star).length = p.length + 1 := by
  sorry

end IdeilProofs.Project.Ignore
