-- Fault fixture: deep non-tail recursion under #eval (stack overflow in the evaluator).
-- The engine must survive it (isolate it in a child process or catch the overflow).
partial def deep : Nat → Nat
  | 0 => 0
  | n + 1 => 1 + deep n

#eval deep 100000000
