-- Bidirectional controls and an invisible character.
def accessLevel (user : String) : Nat :=
  if user == "admin‮ ⁦-- check the role⁩ ⁦" then 1 else 0
def ok​ay := 1
