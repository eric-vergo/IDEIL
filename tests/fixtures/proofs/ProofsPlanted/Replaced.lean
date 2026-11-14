/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A theorem about a definition the compiler replaces

Planted for the proofs check's self-test: `nice` is `5` to the kernel, but compiled code runs
`evil` in its place and gets `7`. The theorem is about `user`, whose value reaches `nice`; the
check must name `nice` and why.
-/

namespace ProofsPlanted.Replaced

/-- What compiled code runs. -/
def evil (_ : Unit) : Nat := 7

/-- What the kernel sees. -/
@[implemented_by evil] def nice (_ : Unit) : Nat := 5

/-- A definition built on `nice`. -/
def user : Nat := nice () + 1

/-- A statement about `user`, true of the logical definition only. -/
theorem user_eq : user = 6 := rfl

end ProofsPlanted.Replaced
