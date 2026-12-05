/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# An opaque constant with compiled code of its own

Planted for the proofs check's self-test: `hidden` is an `opaque` whose compiled code is an
`unsafe` function that is not on the list of allowed replacements, and `total` is an `opaque`
number whose compiled code is another number. The theorem `total_eq` is about `twice`, whose
value reaches `total`: true of the logical constant (one number), false of the compiled one if it
changed. The check must refuse both replacements and the theorem.
-/

namespace ProofsPlanted.OpaqueImpl

/-- What compiled code runs in place of `hidden`. -/
unsafe def hiddenImpl : IO Unit := pure ()

/-- An action whose compiled code is `hiddenImpl`. -/
@[implemented_by hiddenImpl] opaque hidden : IO Unit

/-- The compiled code of `total`. -/
def totalImpl : Nat := 7

/-- A number the kernel cannot unfold; compiled, `totalImpl`. -/
@[implemented_by totalImpl] opaque total : Nat

/-- Twice `total`. -/
def twice : Nat := total + total

/-- `twice` is `total + total`. -/
theorem total_eq : twice = total + total := rfl

end ProofsPlanted.OpaqueImpl
