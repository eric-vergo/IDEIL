import Lean
open Lean Elab Command
theorem ok1 : 1 + 1 = 2 := rfl
run_cmd do elabCommand (← `(example : 2 + 2 = 4 := rfl))
