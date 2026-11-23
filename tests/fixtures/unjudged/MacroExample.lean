theorem ok1 : 1 + 1 = 2 := rfl
macro "myex" : command => `(example : 2 + 2 = 4 := rfl)
myex
