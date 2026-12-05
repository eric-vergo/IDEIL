/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.Cell
import Lean

/-!
# Attributes set on a declaration of another module by a metaprogram

Planted for the proofs check's self-test: Lean refuses `attribute [implemented_by f] g` when
`g` is a declaration of another module, but a metaprogram can write the attribute's entry
directly. Here one gives `ProofsPlanted.Cell.Cell.bump` another compiled code in this module, and
one makes a function of this module the initializer of a declaration of another module; and one
gives a declaration of this module compiled code of another type, past Lean's check. The check
must refuse the first two entries (an attribute of a module holds only for that module's
declarations) and the third (compiled code has the declaration's type).
-/

namespace ProofsPlanted.ForeignAttr

open ProofsPlanted.Cell

/-- What the compiled code of this module would run in place of `Cell.bump`. -/
def keep (c : Cell) : Cell := c

/-- An initializer for a declaration of another module. -/
def startUp : IO Unit := pure ()

/-- A number. -/
def small : Nat := 1

/-- A string, of another type than `small`. -/
def wide : String := ""

open Lean Elab Command in
run_cmd liftTermElabM do
  setImplementedBy ``small ``wide
  modifyEnv fun env =>
    Compiler.implementedByAttr.ext.addEntry env (``ProofsPlanted.Cell.Cell.bump, ``keep)
  modifyEnv fun env => regularInitAttr.ext.addEntry env (``ProofsPlanted.Cell.run, ``startUp)

end ProofsPlanted.ForeignAttr
