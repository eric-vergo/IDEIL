-- Released under Apache 2.0 license as described in the file LICENSE.
-- Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-- A proof by `decide +kernel` deep enough that Lean's kernel accepts it and con-leche runs out of
-- fuel (exit 3, "no answer"): tests/kernel/run.sh.
def build : Nat → Nat
  | 0 => 0
  | n+1 => build n + 1
theorem deep : build 100000 = 100000 := by decide +kernel
