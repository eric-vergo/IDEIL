/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# native_decide in an example

Planted for the proofs check's self-test: an `example` is elaborated and then dropped, so the
axiom its `native_decide` declares never reaches the built environment; the source scan refuses it.
-/

namespace ProofsPlanted.NativeExample

/-- A theorem that is clean, so the module has one to list. -/
theorem two : 1 + 1 = 2 := rfl

example : 10 * 10 = 100 := by native_decide

end ProofsPlanted.NativeExample
