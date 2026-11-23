namespace N
section
theorem a : True := trivial
example : 1 = 1 := rfl
end
mutual
partial def f (n : Nat) : Nat := g n
partial def g (n : Nat) : Nat := f n
end
unsafe instance foo : ToString Nat := ⟨fun _ => ""⟩
unsafe def ugImpl : Nat := 7
@[implemented_by ugImpl] def ib : Nat := 3
open Nat in unsafe def hid : Nat := 1
set_option pp.all true in
example : 2 = 2 := rfl
end N
example : True := trivial
