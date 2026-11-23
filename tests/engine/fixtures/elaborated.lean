theorem ok1 : 1 + 1 = 2 := rfl
#guard_msgs in
example : 2 + 2 = 4 := rfl
macro "myex" : command => `(example : 2 + 2 = 4 := rfl)
myex
syntax "ex!" : command
macro_rules | `(ex!) => `(theorem fromMacro : 3 = 3 := rfl
example : 4 = 4 := rfl)
ex!
macro "myunsafe" : command => `(unsafe def hidden : Nat := 5)
myunsafe
def d1 : Nat := 3
recall d1 : Nat := 3
