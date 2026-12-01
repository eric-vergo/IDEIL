/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Lemmas Lean makes on first use

Planted for the proofs check's self-test: it must pass. Its proof uses a function's functional
induction principle (`count.induct`) and a `simp` that makes a `congr_simp` lemma under a
reserved name in this module; neither is a theorem written in the source, so neither needs a
docstring.
-/

namespace ProofsPlanted.Generated

/-- The number of `true`s in a list. -/
def count : List Bool → Nat
  | [] => 0
  | true :: r => count r + 1
  | false :: r => count r

/-- `count` is at most the length. -/
theorem count_le (l : List Bool) : count l ≤ l.length := by
  induction l using count.induct with
  | case1 => simp [count]
  | case2 r ih => simp [count]; omega
  | case3 r ih => simp [count]; omega

end ProofsPlanted.Generated
