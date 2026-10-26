theorem fine : 1 + 1 = 2 := rfl                     -- accomplished
theorem holed : 2 + 2 = 4 := by sorry               -- sorry
theorem viaHoled : 2 + 2 = 4 ∧ 1 = 1 := ⟨holed, rfl⟩   -- sorry: transitive, no warning, still tagged goalsAccomplished
def dropsArg (n m : Nat) : Nat := n                 -- warning (unused variable `m`)
theorem broken : 1 = 2 := by decide                  -- error
def plain : Nat := 3                                 -- ok
example : 1 = 1 := rfl                               -- accomplished (Prop example)
example : Nat := 5                                   -- ok
mutual
  def isEven : Nat → Bool | 0 => true | n + 1 => isOdd n
  def isOdd : Nat → Bool | 0 => false | n + 1 => isEven n
end                                                  -- two `ok` entries
instance : Inhabited Unit := ⟨()⟩                    -- ok, name `instance : Inhabited Unit`
