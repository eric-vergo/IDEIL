/-! A project on a much older toolchain (4.8.0): the external engine's plain route. -/

def double (n : Nat) : Nat := n + n

theorem double_pos (n : Nat) (h : 0 < n) : 0 < double n := by
  unfold double
  omega

def wrong : Nat := "not a number"
