/-! WP5-O1: the outline of a file on another toolchain (external engine). -/
namespace Oldtc

/-- A pair of naturals. -/
structure Pair where
  fst : Nat
  snd : Nat

section Lemmas

/- a comment mentioning theorem fake : False -/
@[simp] theorem pair_fst (a b : Nat) : (Pair.mk a b).fst = a := rfl

private def helper (n : Nat) : String :=
  "def notADecl := 0"

end Lemmas

instance : Inhabited Pair := ⟨⟨0, 0⟩⟩

end Oldtc

example : Nat := 1
