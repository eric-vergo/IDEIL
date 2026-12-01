-- Elaborates for several seconds (an interpreted loop), for the checks that the
-- editor stays responsive while the engine is busy.
def a : Nat := 1

#eval Id.run do
  let mut s := 0
  for i in [0:20000000] do
    s := s + i % 7
  return s
