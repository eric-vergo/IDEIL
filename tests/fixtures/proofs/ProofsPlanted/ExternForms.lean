/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import ProofsPlanted.CellRef

/-!
# C bindings that are more than C bindings

Planted for the proofs check's self-test: an `extern` whose type arguments are variables, so the
C code can give a value of any type (a cell among them); an `extern` with its C code inline in
the Lean source, where the scan of the C files does not see it; an `extern` on a definition with
a body, which compiled code replaces; and an `extern` whose type names the state. The check must
refuse each.
-/

namespace ProofsPlanted.ExternForms

open ProofsPlanted.Cell

/-- A cast done in C. -/
@[extern "planted_cast"] opaque castC {α β : Type} [Nonempty β] (a : α) : β

/-- C code written inline. -/
@[extern c inline "lean_box(0)"] opaque inlineC (n : @& Nat) : Nat

/-- One more than `n` to the kernel; compiled, the C function. -/
@[extern "planted_succ"] def succC (n : Nat) : Nat := n + 1

/-- The generation of a cell, read in C. -/
@[extern "planted_peek"] opaque peekC (c : @& Cell) : Nat

end ProofsPlanted.ExternForms
