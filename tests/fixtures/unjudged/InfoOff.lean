import Lean
open Lean Elab Command
elab "info_off" : command => modifyInfoState fun s => { s with enabled := false }
theorem ok1 : 1 + 1 = 2 := rfl
info_off
theorem after : 1 = 1 := rfl
