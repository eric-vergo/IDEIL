syntax "ex!" : command
macro_rules | `(ex!) => `(theorem fromMacro : 3 = 3 := rfl
example : 4 = 4 := rfl)
theorem ok1 : 1 + 1 = 2 := rfl
ex!
