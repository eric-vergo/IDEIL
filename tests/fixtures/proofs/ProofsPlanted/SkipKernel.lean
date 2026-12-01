/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A declaration the kernel never checked

Planted for the proofs check's self-test: with the kernel's type check switched off, a helper
theorem with a false statement is added to the environment and a documented theorem rests on it.
The build passes and the axioms are the standard ones (none), so only the second checker's check
of an export of the module (con-leche, `scripts/proofs-check.sh`) and the source scan can refuse
it.
-/

namespace ProofsPlanted.SkipKernel

open Lean Elab Command in
set_option debug.skipKernelTC true in
run_cmd liftCoreM do
  let name := `ProofsPlanted.SkipKernel.aux.proof_1
  addDecl <| .thmDecl
    { name, levelParams := [], type := mkConst ``False, value := mkConst ``True.intro }

/-- Falsity, from a helper that the kernel never checked. -/
theorem false_holds : False := aux.proof_1

end ProofsPlanted.SkipKernel
