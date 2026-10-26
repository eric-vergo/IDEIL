/-- Adding zero changes nothing. -/
@[simp] theorem add_zero' (n : Nat) : n + 0 = n := by
  rfl

-- a line comment
def greet (name : String) : String :=
  s!"Hello, {name}!"

def answer : Nat := 42
def letter : Char := 'x'

theorem comm (a b : Nat) : a + b = b + a := by
  sorry

def broken : Nat := oops
#eval greet "world"
