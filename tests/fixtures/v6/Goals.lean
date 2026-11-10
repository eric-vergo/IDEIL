/-! Round 5 V6: the infoview body's reference file (goals, hypotheses, messages). -/

theorem add_comm' (a b c : Nat) (h₁ : a ≤ b) (h₂ : b ≤ c) : a + b = b + a ∧ a ≤ c := by
  constructor
  · exact Nat.add_comm a b
  · exact Nat.le_trans h₁ h₂

theorem two_goals (p q : Prop) (hp : p) (hq : q) : p ∧ q := by
  constructor
  exact hp
  exact hq

#eval 2 + 2

theorem broken (n : Nat) : n + 0 = n := by
  simp
  exact oops
