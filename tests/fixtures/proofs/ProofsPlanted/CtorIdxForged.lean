/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A constructor index with compiled code that is not the compiler's

Planted for the proofs check's self-test: Lean compiles the constructor index `T.ctorIdx` of a type
with more than one constructor as `T.ctorIdx._impl`, which reads the tag of the value's object.
Here a metaprogram gives the index of a one-constructor type a `T.ctorIdx._impl` of its own, of
the right name, type and safety, whose value is `7`. The check must refuse it: only the compiler's
exact form is its own representation of constructors.
-/

namespace ProofsPlanted.CtorIdxForged

/-- A type with one constructor. -/
structure Pair where
  /-- The first number. -/
  a : Nat
  /-- The second number. -/
  b : Nat

/-- Not the tag of the value's object. -/
unsafe def Pair.ctorIdx._impl (_ : Pair) : Nat := 7

open Lean Elab Command in
run_cmd liftTermElabM do
  setImplementedBy ``Pair.ctorIdx ``Pair.ctorIdx._impl

end ProofsPlanted.CtorIdxForged
