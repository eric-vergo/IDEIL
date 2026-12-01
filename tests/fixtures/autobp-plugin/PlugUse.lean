/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import PlugInit

/-!
# A module of the project that imports the precompiled library
-/

/-- Uses the precompiled library's theorem. -/
theorem answer_ne_zero : 42 ≠ 0 := Nat.ne_of_gt answer_pos
