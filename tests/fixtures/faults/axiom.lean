-- Fault fixture: a custom axiom. Expect the kernel check to flag `boom` in the axioms
-- of `uses_boom` (e.g. via #print axioms).
axiom boom : False

theorem uses_boom : 1 = 2 := boom.elim

#print axioms uses_boom
