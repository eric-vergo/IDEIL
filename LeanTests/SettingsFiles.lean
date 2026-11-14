/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ConfigDir
import LeanTests.Support.Check

/-!
# The settings folder's reader and writer
-/

namespace LeanTests.SettingsFiles

open LeanTests.Support (Check)

/-- The checks (see the module docstring). -/
def run (ck : Check) : IO Unit := do
  ck "settings files: placeholder" true ""

end LeanTests.SettingsFiles
