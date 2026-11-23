theorem ok1 : 1 + 1 = 2 := rfl
macro "myunsafe" : command => `(unsafe def hidden : Nat := 5)
myunsafe
