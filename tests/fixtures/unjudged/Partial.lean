theorem ok1 : 1 + 1 = 2 := rfl
partial def loop (n : Nat) : Nat := if n = 0 then 0 else loop (n + 1)
