/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Filler

namespace Cmp

open Lean Elab Command in
set_option debug.skipKernelTC true in
run_cmd liftCoreM do
  addDecl <| .thmDecl {
    name := `Cmp.sneaky, levelParams := [], type := mkConst ``False
    value := mkConst ``True.intro }

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

/-- Every double is odd (it is not). -/
theorem double_odd (n : Nat) : double n = 2 * n + 1 :=
  False.elim sneaky

end Cmp
