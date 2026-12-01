import Lean
open Lean Elab Command
elab "myelab" : command => do elabCommand (← `(example : 2 + 2 = 4 := rfl))
theorem ok1 : 1 + 1 = 2 := rfl
myelab
