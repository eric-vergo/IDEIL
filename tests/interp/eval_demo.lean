def fib : Nat → Nat
  | 0 => 0
  | 1 => 1
  | n + 2 => fib n + fib (n + 1)

#eval fib 20
#eval s!"fib 10 = {fib 10}"
#eval (List.range 5).map (· * 2^64)
#eval Float.sin 1.0
#eval IO.println "io is not interpreted"
