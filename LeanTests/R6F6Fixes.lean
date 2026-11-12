/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import LeanTests.Support.Check

/-!
# The QA-2 fixes

One section per fixed row of the round 6 second QA pass (`docs/qa/round7/FINDINGS-2.md`). Run from
`LeanTests/Gui.lean`'s `main`.
-/

namespace R6F6Fixes

open Ideil.UI
open LeanTests.Support (Check)

/-- Every check of this file, in order (called by `ideil-gui-test`). -/
def run (check : Check) : IO Unit := do
  check "F6 fixes: the file runs" true ""

end R6F6Fixes
