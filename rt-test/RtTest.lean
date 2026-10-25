/-!
# rt-test: WP-10 differential workload and allocator microbenchmark

Plain Lean; it knows nothing about IdeilSys. `rt-test/run.sh` links the same compiled object
twice: against the stock runtime, and against the runtime with the allocator and
`lean_dec_ref_cold` replaced by the Lean-written `IdeilSys` ones. Stdout of `rt-test` (no
arguments) must be byte-identical between the two. `rt-test bench [n]` prints timings instead.
-/

/-- 64-bit FNV-style mix, deterministic across runs. -/
@[inline] def mix (h x : UInt64) : UInt64 := (h ^^^ x) * 0x100000001b3

/-- xorshift64 PRNG. -/
@[inline] def rng (s : UInt64) : UInt64 :=
  let s := s ^^^ (s <<< 13)
  let s := s ^^^ (s >>> 7)
  s ^^^ (s <<< 17)

inductive Tree where
  | leaf
  | node (l : Tree) (v : UInt64) (r : Tree)

def Tree.build : Nat → UInt64 → Tree
  | 0, _ => .leaf
  | d + 1, v => .node (Tree.build d (2 * v)) v (Tree.build d (2 * v + 1))

def Tree.sum : Tree → UInt64 × Nat
  | .leaf => (0, 0)
  | .node l v r =>
    let (a, n) := l.sum
    let (b, m) := r.sum
    (mix (a + b) v, n + m + 1)

/-- Build `x :: acc` cells in a loop (n cells). -/
def buildList (n : Nat) : List Nat := Id.run do
  let mut acc := []
  for i in [0:n] do acc := i :: acc
  return acc

def listWork (n : Nat) : UInt64 × Nat :=
  let xs := buildList n
  let ys := xs.map (· * 3)
  let zs := ys.filter (· % 2 == 0)
  let h := zs.foldl (fun h x => mix h x.toUInt64) 0
  (h, zs.length + ys.length)

def arrayWork (n : Nat) : UInt64 × Nat := Id.run do
  let mut a : Array (Option (Nat × String)) := #[]
  for i in [0:n] do
    a := a.push (if i % 7 == 0 then none else some (i, s!"v{i}"))
  -- Replace every third slot (frees the old boxed value).
  for i in [0:n] do
    if i % 3 == 0 then a := a.set! i (some (i + 1, "r"))
  let mut h : UInt64 := 0
  for x in a do
    match x with
    | none => h := mix h 7
    | some (k, s) => h := mix (mix h k.toUInt64) s.length.toUInt64
  return (h, a.size)

def stringWork (n : Nat) : UInt64 × Nat := Id.run do
  let mut s := ""
  let mut h : UInt64 := 0
  for i in [0:n] do
    let piece := toString (i * 2654435761 % 1000003)
    s := s ++ piece ++ ","
    if s.length > 4000 then
      h := mix h (hash s)
      s := s.drop 1000 |>.toString
  return (mix h (hash s), s.length)

def closureWork (n : Nat) : UInt64 × Nat :=
  let fs : List (Nat → Nat) := (List.range n).map fun i => fun x => x * i + 1
  let t : Thunk Nat := Thunk.mk fun _ => fs.foldl (fun acc f => f acc % 1000000007) 1
  let ba := (List.range n).foldl (fun (b : ByteArray) i => b.push (i % 251).toUInt8) ByteArray.empty
  let hb := ba.foldl (fun h b => mix h b.toUInt64) 0
  (mix t.get.toUInt64 hb, ba.size)

def treeWork (depth reps : Nat) : UInt64 × Nat := Id.run do
  let mut h : UInt64 := 0
  let mut n := 0
  for r in [0:reps] do
    let (a, m) := (Tree.build depth r.toUInt64).sum
    h := mix h a
    n := n + m
  return (h, n)

/-- `k` comes from the command line so no workload is a closed term (closed terms are evaluated
once at initialisation and marked persistent, so they would never be freed). -/
def workload (k : Nat) : IO Unit := do
  let report (name : String) (r : UInt64 × Nat) : IO Unit :=
    IO.println s!"{name}: checksum={r.1} count={r.2}"
  report "lists" (listWork (300000 * k))
  report "arrays" (arrayWork (200000 * k))
  report "strings" (stringWork (50000 * k))
  report "closures+thunk+bytes" (closureWork (100000 * k))
  report "tree" (treeWork (16 + k - 1) 8)

/-! ## Microbenchmark patterns. Each returns (objects allocated, checksum) so nothing is dead. -/

/-- LIFO: cons n cells, then drop the list (head first = newest first). -/
def benchLifo (n : Nat) : Nat × UInt64 :=
  let xs := buildList n
  (n, xs.headD 0 |>.toUInt64)

/-- FIFO: n one-field boxes in an array, then drop it (index order = allocation order). -/
def benchFifo (n : Nat) : Nat × UInt64 := Id.run do
  let mut a : Array (Option Nat) := Array.mkEmpty n
  for i in [0:n] do a := a.push (some i)
  return (n, a.size.toUInt64)

/-- Random sizes (8..1024 bytes of payload), freed in random order. -/
def benchRandom (n : Nat) : Nat × UInt64 := Id.run do
  let mut a : Array ByteArray := Array.mkEmpty n
  let mut s : UInt64 := 88172645463325252
  for _ in [0:n] do
    s := rng s
    a := a.push (ByteArray.emptyWithCapacity (8 + (s % 1017).toNat))
  for _ in [0:n] do
    s := rng s
    a := a.set! (s % n.toUInt64).toNat ByteArray.empty
  return (n, a.size.toUInt64)

/-- Tree build + teardown: 2^depth - 1 nodes. -/
def benchTree (depth : Nat) : Nat × UInt64 :=
  let t := Tree.build depth 1
  match t with
  | .leaf => (0, 0)
  | .node _ v _ => (2 ^ depth - 1, v)

def timeIt (name : String) (reps : Nat) (f : Unit → Nat × UInt64) : IO Unit := do
  let t0 ← IO.monoNanosNow
  let mut ops := 0
  let mut h : UInt64 := 0
  for _ in [0:reps] do
    let (k, c) := f ()
    ops := ops + k
    h := mix h c
  let t1 ← IO.monoNanosNow
  let ns := t1 - t0
  let per := (ns * 100 / ops).toFloat / 100.0
  IO.println s!"{name}\t{ops}\t{ns / 1000000}\t{per}\t{h}"

/-- `n` (objects per round) comes from the command line, for the same reason as in `workload`. -/
def bench (n : Nat) : IO Unit := do
  IO.println "pattern\tobjects\twall_ms\tns_per_alloc_free\tchecksum"
  timeIt "lifo-list" 10 fun _ => benchLifo n
  timeIt "fifo-array" 10 fun _ => benchFifo n
  timeIt "random-size" 5 fun _ => benchRandom n
  timeIt "tree-teardown" 5 fun _ => benchTree (Nat.log2 n + 1)

def main (args : List String) : IO Unit := do
  match args with
  | ["bench", n] => bench n.toNat!
  | ["bench"] => bench 1000000
  | [k] => workload k.toNat!
  | _ => workload 1
