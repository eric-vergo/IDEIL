-- Fault fixture: evaluation panics. The engine must report it, not crash.
#eval (panic! "boom" : Nat)
