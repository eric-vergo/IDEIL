/-! A small clean file: a definition and three theorems. -/

namespace Clean

/-- Twice a number. -/
def double (n : Nat) : Nat := 2 * n

theorem double_eq (n : Nat) : double n = n + n := by
  unfold double; omega

theorem double_add (a b : Nat) : double (a + b) = double a + double b := by
  unfold double; omega

theorem double_mul (a b : Nat) : double (a * b) = double a * b := by
  unfold double; rw [Nat.mul_assoc]

/-- A filler fact number 1. -/
theorem filler1 (n : Nat) : n + 1 = 1 + n := Nat.add_comm n 1

/-- A filler fact number 2. -/
theorem filler2 (n : Nat) : n + 2 = 2 + n := Nat.add_comm n 2

/-- A filler fact number 3. -/
theorem filler3 (n : Nat) : n + 3 = 3 + n := Nat.add_comm n 3

/-- A filler fact number 4. -/
theorem filler4 (n : Nat) : n + 4 = 4 + n := Nat.add_comm n 4

/-- A filler fact number 5. -/
theorem filler5 (n : Nat) : n + 5 = 5 + n := Nat.add_comm n 5

/-- A filler fact number 6. -/
theorem filler6 (n : Nat) : n + 6 = 6 + n := Nat.add_comm n 6

/-- A filler fact number 7. -/
theorem filler7 (n : Nat) : n + 7 = 7 + n := Nat.add_comm n 7

/-- A filler fact number 8. -/
theorem filler8 (n : Nat) : n + 8 = 8 + n := Nat.add_comm n 8

/-- A filler fact number 9. -/
theorem filler9 (n : Nat) : n + 9 = 9 + n := Nat.add_comm n 9

/-- A filler fact number 10. -/
theorem filler10 (n : Nat) : n + 10 = 10 + n := Nat.add_comm n 10

/-- A filler fact number 11. -/
theorem filler11 (n : Nat) : n + 11 = 11 + n := Nat.add_comm n 11

/-- A filler fact number 12. -/
theorem filler12 (n : Nat) : n + 12 = 12 + n := Nat.add_comm n 12

/-- A filler fact number 13. -/
theorem filler13 (n : Nat) : n + 13 = 13 + n := Nat.add_comm n 13

/-- A filler fact number 14. -/
theorem filler14 (n : Nat) : n + 14 = 14 + n := Nat.add_comm n 14

/-- A filler fact number 15. -/
theorem filler15 (n : Nat) : n + 15 = 15 + n := Nat.add_comm n 15

/-- A filler fact number 16. -/
theorem filler16 (n : Nat) : n + 16 = 16 + n := Nat.add_comm n 16

end Clean
