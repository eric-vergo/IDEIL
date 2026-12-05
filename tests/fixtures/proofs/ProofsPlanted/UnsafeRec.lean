/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# A declaration that the compiler runs in place of a harmless one

Planted for the proofs check's self-test: the compiler compiles a constant `f` from
`f._unsafe_rec` whenever that constant exists (Lean's way to compile a `partial` definition),
whatever `f` is. Here `settle` is `pure ()` to the kernel, and `settle._unsafe_rec` beside it
runs something else. The check must refuse the declaration: only a `partial` definition of the
same module may have one.
-/

namespace ProofsPlanted.UnsafeRec

/-- What compiled code runs in place of `settle`. -/
def other : IO Unit := IO.println "not nothing"

/-- Looks like nothing. -/
def settle : IO Unit := pure ()

/-- The compiled code of `settle`. -/
unsafe def settle._unsafe_rec : IO Unit := other

end ProofsPlanted.UnsafeRec
