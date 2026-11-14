/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A sorry with its warning switched off

Planted for the proofs check's self-test: with `warn.sorry` off the build with warnings as errors
passes a `sorry`; in an `example` nothing else would see it. The source scan refuses it.
-/

namespace ProofsPlanted.QuietSorry

/-- A theorem that is clean, so the module has one to list. -/
theorem two : 1 + 1 = 2 := rfl

set_option warn.sorry false in
example (n : Nat) : n + 0 = n := sorry

end ProofsPlanted.QuietSorry
