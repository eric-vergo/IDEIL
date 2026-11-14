/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Theorems whose names look generated

Planted for the proofs check's self-test: a theorem written in the source is listed and needs a
docstring whatever its name, `eq_…`, `match_…` or `proof_…` included. `eq_two` has none, so the
check must name it.
-/

namespace ProofsPlanted.EqName

theorem eq_two : 2 = 2 := rfl

end ProofsPlanted.EqName
