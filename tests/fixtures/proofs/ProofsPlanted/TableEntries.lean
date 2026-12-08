/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# Compiler tables that say a call is something other than its value

Planted for the proofs check's self-test: the compiler compiles a call of a projection as a field
read, a call of a `noConfusion` by its table entry and a `casesOn` as a case split, whatever the
callee's value. Here a metaprogram makes `first` (the field `a` to the kernel) a projection of
the field `b`, gives `same` a `noConfusion` entry, and tags `other` as an auxiliary recursor.
The check must refuse each entry.
-/

namespace ProofsPlanted.TableEntries

/-- Two numbers. -/
structure Box where
  /-- The first. -/
  a : Nat
  /-- The second. -/
  b : Nat

/-- The field `a` to the kernel. -/
def first (x : Box) : Nat := x.a

/-- `x` to the kernel. -/
def same (x : Nat) : Nat := x

/-- `x + 1` to the kernel. -/
def other (x : Nat) : Nat := x + 1

open Lean Elab Command in
run_cmd liftTermElabM do
  modifyEnv fun env => addProjectionFnInfo env ``first ``Box.mk 0 1 false
  modifyEnv fun env => markNoConfusion env ``same (.perCtor 1 0)
  modifyEnv fun env => markAuxRecursor env ``other

end ProofsPlanted.TableEntries
