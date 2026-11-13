import AutoBpFix.Basic

/-- Not proved yet. -/
theorem open_question : ∀ n : Nat, n + 0 = n := by sorry

theorem uses_open : 1 + 0 = 1 := open_question 1

axiom my_axiom : ∀ n : Nat, n = n

theorem uses_axiom : (3 : Nat) = 3 := my_axiom 3

theorem by_native : 2 ^ 10 = 1024 := by native_decide

private theorem hidden : True := trivial

theorem uses_hidden : True := hidden

theorem two_ne : [1, 2] ≠ [] := by simp

/-- The first element of a nonempty list. -/
def safeHead (xs : List Nat) (h : xs ≠ []) : Nat := xs.head h

/-- Reaches `two_ne` only through the auxiliary lemma Lean abstracts the proof into. -/
def first : Nat := safeHead [1, 2] (Ne.symm (Ne.symm two_ne))
