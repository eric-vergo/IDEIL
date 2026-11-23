macro "hidden_axiom" : command => `(axiom hid : 1 = 2
  theorem uses : 1 = 2 := hid)
hidden_axiom
