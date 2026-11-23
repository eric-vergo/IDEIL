import Lean
open Lean Elab Command
elab "kept_back" : command => do
  withoutModifyingEnv do elabCommand (← `(theorem t4 : 2 + 2 = 4 := rfl))
theorem ok1 : 1 + 1 = 2 := rfl
kept_back
