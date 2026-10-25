/-! Fixture module `A`: a theorem that `B` uses. -/

namespace Lakeproj

theorem double_eq (n : Nat) : n + n = 2 * n := by omega

def answer : Nat := 42

end Lakeproj
