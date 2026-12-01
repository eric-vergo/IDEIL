/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# A theorem about the constructor index Lean generates

Planted for the proofs check's self-test: Lean generates `Color.ctorIdx` for the enumeration and
has the compiler run it as `Color.ctorIdx._impl`, the tag of the value's object. That is the
compiler's representation of constructors, not code put in a definition's place, so the check
must pass this module.
-/

namespace ProofsPlanted.CtorIdx

/-- Three colours. -/
inductive Color where
  | red
  | green
  | blue

/-- The position of a colour in the list of constructors. -/
def position (c : Color) : Nat := c.ctorIdx

/-- `green` is the second constructor. -/
theorem position_green : position .green = 1 := rfl

end ProofsPlanted.CtorIdx
