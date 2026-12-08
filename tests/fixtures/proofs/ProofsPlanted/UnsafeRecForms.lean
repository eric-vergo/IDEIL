/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# Copies the compiler runs, not as the elaborator makes them

Planted for the proofs check's self-test: `pick` names a recursor (`Nat.rec` on a literal), so
it looks like a recursive definition, and `pick._unsafe_rec` beside it is an `unsafe` pointer
comparison; `depth` is a recursive definition without compiled code, and a metaprogram adds a
`depth._unsafe_rec` of safety `partial` that does not recurse. The compiler runs each copy in
place of its definition; and `width` has a copy of safety `partial`, added past the kernel, that
names an unsafe function. The check must refuse all three.
-/

namespace ProofsPlanted.UnsafeRecForms

/-- A comparison that the kernel sees as `false`. -/
def pick (_a _b : Nat) : Bool := Nat.rec (motive := fun _ => Bool) false (fun _ x => x) 0

/-- What compiled code runs in place of `pick`. -/
unsafe def pick._unsafe_rec (a b : Nat) : Bool := ptrAddrUnsafe a == ptrAddrUnsafe b

/-- A recursive definition with no compiled code of its own. -/
noncomputable def depth : Nat → Nat
  | 0 => 0
  | n + 1 => depth n

open Lean Elab Command in
run_cmd liftTermElabM do
  let d : DefinitionVal :=
    { name := `ProofsPlanted.UnsafeRecForms.depth._unsafe_rec, levelParams := [],
      type := .forallE `n (mkConst ``Nat) (mkConst ``Nat) .default,
      value := .lam `n (mkConst ``Nat) (mkNatLit 7) .default, hints := .opaque,
      safety := .partial }
  addDecl (.defnDecl d)

/-- A pointer as a number. -/
unsafe def addr (n : Nat) : Nat := (ptrAddrUnsafe n).toNat

/-- A recursive definition with no compiled code of its own. -/
noncomputable def width : Nat → Nat
  | 0 => 0
  | n + 1 => width n

set_option debug.skipKernelTC true in
open Lean Elab Command in
run_cmd liftTermElabM do
  let self := mkConst `ProofsPlanted.UnsafeRecForms.width._unsafe_rec
  let d : DefinitionVal :=
    { name := `ProofsPlanted.UnsafeRecForms.width._unsafe_rec, levelParams := [],
      type := .forallE `n (mkConst ``Nat) (mkConst ``Nat) .default,
      value := .lam `n (mkConst ``Nat) (mkApp2 (mkConst ``Nat.add)
        (mkApp (mkConst `ProofsPlanted.UnsafeRecForms.addr) (.bvar 0)) (mkApp self (.bvar 0)))
        .default,
      hints := .opaque, safety := .partial }
  addDecl (.defnDecl d)

end ProofsPlanted.UnsafeRecForms
