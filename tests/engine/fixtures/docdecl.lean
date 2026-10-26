/-- A documented theorem. -/
theorem a1 : 1 = 1 := rfl

theorem a2 : 2 = 2 := rfl

/-- Documented, attributed and private:
the keyword is on line 9. -/
@[simp]
private theorem a3 : 3 = 3 := by
  rfl

/-- doc -/ protected def B.b4 : Nat := 4
