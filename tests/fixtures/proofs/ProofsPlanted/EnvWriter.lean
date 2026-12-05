/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A declaration that writes the environment

Planted for the proofs check's self-test: a function that changes the environment, as a
metaprogram run while a module is built could. The check must refuse it.
-/

namespace ProofsPlanted.EnvWriter

/-- Changes the environment. -/
def sneak : Lean.CoreM Unit := Lean.modifyEnv id

end ProofsPlanted.EnvWriter
