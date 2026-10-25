-- WP-11 differential corpus: 50 programs `pNN : String`, each evaluated by Lean's
-- `Environment.evalConst` and by `Ideil.Rt.Interp`; see LeanTests/Interp.lean.

-- arithmetic, Nat beyond 64 bits
def p01 : String := toString (2^100 + 3 * 2^64 - 17)
def p02 : String := toString ((List.range 30).foldl (fun acc i => acc * (i + 1)) 1)
def big (n : Nat) : Nat := n * n * n + 12345678901234567890123
def p03 : String := toString (big 98765432109876543210 % 1000000007)
def p04 : String := toString ((10^40) / 7 + (10^40) % 7 + Nat.gcd 1071 462)
def p05 : String := toString ((-17 : Int) / 5, (-17 : Int) % 5, (12 : Int) - 40)

-- recursion
def fib : Nat → Nat
  | 0 => 0
  | 1 => 1
  | n + 2 => fib n + fib (n + 1)
def p06 : String := toString (fib 20)
def ack : Nat → Nat → Nat
  | 0, n => n + 1
  | m + 1, 0 => ack m 1
  | m + 1, n + 1 => ack m (ack (m + 1) n)
def p07 : String := toString (ack 2 3)
def gcd' (a b : Nat) : Nat := if h : b = 0 then a else gcd' b (a % b)
termination_by b
decreasing_by exact Nat.mod_lt _ (Nat.pos_of_ne_zero h)
def p08 : String := toString (gcd' 1234567890 987654321)
def collatz (n : Nat) (fuel : Nat) : Nat :=
  match fuel with
  | 0 => 0
  | f + 1 => if n ≤ 1 then 0 else 1 + collatz (if n % 2 == 0 then n / 2 else 3 * n + 1) f
def p09 : String := toString (collatz 27 1000)
def digits (n : Nat) : List Nat := if n < 10 then [n] else digits (n / 10) ++ [n % 10]
def p10 : String := toString (digits 9081726354)

-- List / Array
def p11 : String := toString ((List.range 20).filter (· % 3 == 0) |>.map (fun x => x * x))
def p12 : String := toString (#[5, 3, 8, 1].map (· + 1) |>.foldl (· + ·) 0)
def p13 : String := toString ((List.range 10).reverse.zip (List.range 10) |>.map (fun (a, b) => a * b))
def p14 : String := toString (#[1, 2, 3, 4, 5, 6].filter (· % 2 == 0) |>.reverse)
def p15 : String := toString ([3, 1, 2].length + [4, 5].sum + (List.replicate 4 'x').length)

-- String building
def p16 : String := String.join (List.replicate 3 "ab") ++ "-" ++ "xyz".push '!'
def p17 : String := ", ".intercalate ((List.range 5).map toString)
def p18 : String := toString ("hello world".length, "héllo".utf8ByteSize, "abc" == "abc")
def p19 : String := String.mk ("stressed".toList.reverse)
def p20 : String := "Lean".toUpper ++ "LEAN".toLower ++ toString (decide ("a" < "b"))

-- match with nested patterns
def classify : List (Option Nat) → String
  | [] => "empty"
  | [none] => "one none"
  | some a :: some b :: _ => s!"two somes {a + b}"
  | some a :: _ => s!"some {a}"
  | none :: rest => s!"none then {rest.length}"
def p21 : String := " | ".intercalate
  [classify [], classify [none], classify [some 1, some 2], classify [some 5, none], classify [none, none, none]]
def zipWith3 : List Nat → List Nat → List Nat → List Nat
  | a :: as, b :: bs, c :: cs => (a + b * c) :: zipWith3 as bs cs
  | _, _, _ => []
def p22 : String := toString (zipWith3 [1, 2, 3] [4, 5, 6] [7, 8, 9, 10])
def p23 : String := toString (match (3, "x", [1, 2]) with
  | (0, _, _) => 0
  | (n + 1, "x", [a, b]) => n + a + b
  | _ => 99)

-- structures and inductives with scalar fields
structure Pt where
  x : UInt64
  y : UInt32
  tag : UInt8
  name : String
def Pt.norm1 (p : Pt) : UInt64 := p.x + p.y.toUInt64 + p.tag.toUInt64
def p24 : String :=
  let p : Pt := ⟨1000000000000, 70000, 200, "a"⟩
  let q := { p with y := 5, name := p.name ++ "b" }
  toString (p.norm1, q.norm1, q.name)
inductive Shape where
  | circle (r : Float)
  | rect (w h : UInt32)
  | dot
def Shape.area : Shape → Nat
  | .circle r => (r * r * 3).toUInt64.toNat
  | .rect w h => (w * h).toNat
  | .dot => 0
def p25 : String := toString ([Shape.circle 2.0, .rect 3 4, .dot].map Shape.area)
inductive Tree where
  | leaf
  | node (l : Tree) (v : Nat) (r : Tree)
def Tree.insert : Tree → Nat → Tree
  | .leaf, x => .node .leaf x .leaf
  | .node l v r, x => if x < v then .node (l.insert x) v r else .node l v (r.insert x)
def Tree.toList : Tree → List Nat
  | .leaf => []
  | .node l v r => l.toList ++ [v] ++ r.toList
def p26 : String := toString (([5, 2, 8, 1, 9, 3].foldl Tree.insert .leaf).toList)
structure Counter where
  count : Nat
  flag : Bool
  step : UInt16
def bump (c : Counter) : Counter := { c with count := c.count + c.step.toNat, flag := !c.flag }
def p27 : String := let c := (List.range 7).foldl (fun c _ => bump c) ⟨0, false, 3⟩
  toString (c.count, c.flag, c.step)

-- partial application and closures
def add3 (a b c : Nat) : Nat := a + b + c
def p28 : String := toString ((List.range 4).map (add3 10 20))
def compose (fs : List (Nat → Nat)) : Nat → Nat := fs.foldr (· ∘ ·) id
def p29 : String := toString (compose [(· + 1), (· * 2), (· - 3)] 10)
def mkAdder (k : Nat) : Nat → Nat := fun x => x + k
def p30 : String := toString ((List.range 5).map (mkAdder 100) |>.map (mkAdder 1))
def twice (f : Nat → Nat) : Nat → Nat := f ∘ f
def p31 : String := toString (twice (twice (· * 3)) 1)

-- Option / Except monads
def safeDiv (a b : Nat) : Option Nat := if b == 0 then none else some (a / b)
def p32 : String := toString (do let x ← safeDiv 100 5; let y ← safeDiv x 2; pure (x + y) : Option Nat)
def p33 : String := toString ((safeDiv 1 0).getD 42, (safeDiv 9 3).map (· + 1))
def parseDigit (c : Char) : Except String Nat :=
  if c.isDigit then .ok (c.toNat - '0'.toNat) else .error s!"bad char {c}"
def parseNum (s : String) : Except String Nat :=
  s.toList.foldlM (fun acc c => do return acc * 10 + (← parseDigit c)) 0
def p34 : String := match parseNum "12345", parseNum "12a45" with
  | .ok a, .error e => s!"{a} / {e}"
  | _, _ => "unexpected"

-- Id.run do loops
def p35 : String := toString <| Id.run do
  let mut s := 0
  for i in [0:100] do
    if i % 7 == 0 then s := s + i
  return s
def p36 : String := toString <| Id.run do
  let mut acc := #[]
  for x in [1, 2, 3, 4] do
    for y in [10, 20] do
      acc := acc.push (x * y)
  return acc
def p37 : String := toString <| Id.run do
  let mut i := 0
  let mut n := 1
  while n < 1000 do
    n := n * 3
    i := i + 1
  return (i, n)

-- UInt64 wrapping arithmetic
def p38 : String := toString ((0xFFFFFFFFFFFFFFFF : UInt64) + 2, (3 : UInt64) - 5, (1 : UInt64) <<< 63)
def fnv (s : String) : UInt64 :=
  s.toList.foldl (fun h c => (h ^^^ c.toNat.toUInt64) * 1099511628211) 14695981039346656037
def p39 : String := toString (fnv "hello", fnv "")
def p40 : String := toString ((200 : UInt8) + 100, (7 : UInt16) * 10000, (0 : UInt32) - 1)

-- Char handling
def caesar (k : Nat) (s : String) : String :=
  String.map (fun c => if c.isLower then Char.ofNat ((c.toNat - 97 + k) % 26 + 97) else c) s
def p41 : String := caesar 3 "hello, world"
def p42 : String := toString ("a1b2c3".toList.filter Char.isDigit |>.map (·.toNat - 48))

-- mutual recursion
mutual
def isEven : Nat → Bool
  | 0 => true
  | n + 1 => isOdd n
def isOdd : Nat → Bool
  | 0 => false
  | n + 1 => isEven n
end
def p43 : String := toString ((List.range 6).map isEven, isOdd 101)

-- algorithms
def sieve (n : Nat) : List Nat := Id.run do
  let mut a := Array.replicate (n + 1) true
  let mut out := []
  for i in [2:n+1] do
    if a[i]! then
      out := i :: out
      let mut j := i * i
      while j ≤ n do
        a := a.set! j false
        j := j + i
  return out.reverse
def p44 : String := toString (sieve 60)
def fibMemo (n : Nat) : Nat := Id.run do
  let mut a : Array Nat := #[0, 1]
  for i in [2:n+1] do
    a := a.push (a[i-1]! + a[i-2]!)
  return a[n]!
def p45 : String := toString (fibMemo 150)
def bsearch (a : Array Nat) (x : Nat) : Option Nat := Id.run do
  let mut lo := 0
  let mut hi := a.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if a[mid]! < x then lo := mid + 1 else hi := mid
  return if lo < a.size && a[lo]! == x then some lo else none
def p46 : String := toString ((List.range 10).map (fun i => bsearch #[1, 3, 5, 7, 9, 11] i))
def insertSorted (x : Nat) : List Nat → List Nat
  | [] => [x]
  | y :: ys => if x ≤ y then x :: y :: ys else y :: insertSorted x ys
def isort (xs : List Nat) : List Nat := xs.foldr insertSorted []
def p47 : String := toString (isort [9, 4, 7, 1, 8, 2, 6, 3, 5, 0])
def p48 : String := toString (#[9, 4, 7, 1, 8].qsort (· < ·))
def hanoi : Nat → String → String → String → List (String × String)
  | 0, _, _, _ => []
  | n + 1, a, b, c => hanoi n a c b ++ [(a, c)] ++ hanoi n b a c
def p49 : String := toString ((hanoi 10 "A" "B" "C").length, (hanoi 2 "A" "B" "C"))
def p50 : String := toString ((List.range 200).foldl (fun acc i => acc + i * i * i) 0, (List.range 5).reverse)

-- guards (not part of the 50; only our interpreter runs these)
partial def spin (n : Nat) : Nat := spin (n + 1)
def g01 : String := toString (spin 0)
def deep : Nat → Nat
  | 0 => 0
  | n + 1 => 1 + deep n
def g02 : String := toString (deep 1000000)
def g03 : String := toString (Task.spawn fun _ => 5).get
def g04 : String := toString (deep 3000)
def g05 : String := toString (deep 3900)
