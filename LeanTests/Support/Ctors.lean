/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Elab.Term

/-!
# The constructors of an inductive type, read from the type

`ctorNames% T` is the array of the last name components of the constructors of the inductive type
`T`, in declaration order (index `i` is the constructor whose `ctorIdx` is `i`). A table that must
hold a sample of every constructor compares against it, so a constructor added later without a row
fails the check by name instead of passing a count kept by hand (`uncovered`).
-/

namespace LeanTests.Support

open Lean Elab Term in
/-- `ctorNames% T`: the constructors of the inductive type `T` by their last name component, in
declaration order, as an `Array String` literal. An error when `T` is not an inductive type. -/
elab "ctorNames% " t:ident : term => do
  let n ← realizeGlobalConstNoOverloadWithInfo t
  let info ← getConstInfoInduct n
  let names := info.ctors.map fun c => c.componentsRev.head!.toString
  let elems := names.toArray.map fun s => mkStrLit s
  return mkApp2 (mkConst ``List.toArray [Level.zero]) (mkConst ``String)
    (elems.foldr (fun e acc => mkApp3 (mkConst ``List.cons [Level.zero]) (mkConst ``String) e acc)
      (mkApp (mkConst ``List.nil [Level.zero]) (mkConst ``String)))

/-- The names in `ctors` (a `ctorNames%` array) whose index is not among `seen` (the `ctorIdx` of
a table's rows): the constructors the table has no row for, in declaration order. -/
def uncovered (ctors : Array String) (seen : List Nat) : List String :=
  (List.range ctors.size).filterMap fun i => if seen.contains i then none else ctors[i]?

end LeanTests.Support
