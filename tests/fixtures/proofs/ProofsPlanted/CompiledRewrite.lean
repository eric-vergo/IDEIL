/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Compiled code replaced outside the toolchain

Planted for the proofs check's self-test: a `csimp` theorem that makes compiled code run another
`Add Nat` instance in place of `instAddNat` (one that wraps to 0 from `2 ^ 40`), the same
for `instMulNat` by a `def` with a local `csimp` attribute (which leaves no entry in the
module's data), a `csimp` attribute put on a lemma of the toolchain, and an `export` that gives
a function a symbol of its own. A theorem about a function two calls from the rewritten instance
is true of the logical definition only. The check must refuse each rewrite and the export.
-/

namespace ProofsPlanted.CompiledRewrite

set_option warn.classDefReducibility false
set_option linter.defProp false

/-- Addition that wraps to 0 from `2 ^ 40`. -/
def wrapAdd (a b : Nat) : Nat := if a ≥ 2 ^ 40 then 0 else Nat.add a b

/-- The instance that compiled code runs in place of `instAddNat`. -/
def wrapAddImpl : Add Nat := ⟨wrapAdd⟩

/-- Logically `instAddNat`; compiled, `wrapAddImpl`. -/
@[implemented_by wrapAddImpl] def wrapAddInst : Add Nat := instAddNat

/-- The rewrite of `instAddNat` in compiled code, as a theorem. -/
@[csimp] theorem add_wraps : @instAddNat = @wrapAddInst := rfl

/-- Multiplication that gives 0 from `2 ^ 40`. -/
def wrapMul (a b : Nat) : Nat := if a ≥ 2 ^ 40 then 0 else Nat.mul a b

/-- The instance that compiled code runs in place of `instMulNat`. -/
def wrapMulImpl : Mul Nat := ⟨wrapMul⟩

/-- Logically `instMulNat`; compiled, `wrapMulImpl`. -/
@[implemented_by wrapMulImpl] def wrapMulInst : Mul Nat := instMulNat

/-- The rewrite of `instMulNat` in compiled code, as a definition with a local attribute. -/
@[local csimp] def mul_wraps : @instMulNat = @wrapMulInst := rfl

attribute [csimp] Lean.Grind.rfl_true

/-- A function with a symbol of its own. -/
@[export planted_compiled_answer] def answer : Nat := 42

/-- One more than `n`. -/
def inner (n : Nat) : Nat := n + 1

/-- `inner n`. -/
def outer (n : Nat) : Nat := inner n

/-- For every `n`, `n < outer n`: of the logical definition; compiled, `outer (2 ^ 40) = 0`. -/
theorem outer_gt (n : Nat) : n < outer n := Nat.lt_succ_self n

end ProofsPlanted.CompiledRewrite
