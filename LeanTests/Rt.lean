import Ideil.Rt.Bignum
import Ideil.Rt.IO

/-! `ideil-rt-test`: `Ideil.Rt.Bignum` against the runtime `Nat` on 10,000
deterministic random cases plus edge cases, a short timing, and `Ideil.Rt.IO`
checks (files, directories, processes). -/

open Ideil Ideil.Rt

/-- splitmix64. -/
structure Rng where
  s : UInt64

def Rng.next (r : Rng) : UInt64 × Rng :=
  let s := r.s + 0x9E3779B97F4A7C15
  let z := (s ^^^ (s >>> 30)) * 0xBF58476D1CE4E5B9
  let z := (z ^^^ (z >>> 27)) * 0x94D049BB133111EB
  (z ^^^ (z >>> 31), ⟨s⟩)

def Rng.below (r : Rng) (n : Nat) : Nat × Rng :=
  let (x, r) := r.next
  (x.toNat % n, r)

/-- A random natural of up to `maxBits` bits. Limbs are drawn from random,
all-ones, zero and high-bit patterns so carries, borrows and Algorithm D's
add-back step get exercised. -/
def Rng.big (r : Rng) (maxBits : Nat := 512) : Nat × Rng := Id.run do
  let (bits, r) := r.below (maxBits + 1)
  let mut r := r
  let nl := (bits + 63) / 64
  let mut n := 0
  for _ in [0:nl] do
    let (kind, r1) := r.below 8
    let (x, r2) := r1.next
    r := r2
    let l : UInt64 := match kind with
      | 0 => 0xFFFFFFFFFFFFFFFF
      | 1 => 0
      | 2 => 0x8000000000000000
      | 3 => 0xFFFFFFFF
      | 4 => 0xFFFFFFFF00000000
      | _ => x
    n := n * 2 ^ 64 + l.toNat
  return (n % 2 ^ bits, r)

structure Tally where
  passed : Nat := 0
  failed : Nat := 0
  shown : Nat := 0

def edge : Array Nat := #[0, 1, 2, 3, 10, 2 ^ 32 - 1, 2 ^ 32, 2 ^ 63, 2 ^ 64 - 1, 2 ^ 64, 2 ^ 64 + 1,
  2 ^ 128, 2 ^ 128 - 1, 2 ^ 192 - 1, 2 ^ 256 - 1, 10 ^ 19, 10 ^ 19 - 1, 10 ^ 38,
  0x7fffffff800000000000000000000000, 0x800000000000000000000003,
  0x80000000000000000000000000000000, 0x7fffffff00000000ffffffff, 2 ^ 512 - 1]

def main : IO UInt32 := do
  let t ← IO.mkRef ({} : Tally)
  let ck (name : String) (ok : Bool) (detail : Unit → String := fun _ => "") : IO Unit := do
    if ok then t.modify fun x => { x with passed := x.passed + 1 }
    else
      t.modify fun x => { x with failed := x.failed + 1, shown := x.shown + 1 }
      if (← t.get).shown ≤ 20 then IO.eprintln s!"FAIL {name}: {detail ()}"
  let norm (b : Big) := b.isNormalized
  let pair (a b k : Nat) : IO Unit := do
    let A := Big.ofNat a
    let B := Big.ofNat b
    let d := fun (_ : Unit) => s!"a={a} b={b}"
    ck "roundtrip" (A.toNat == a && norm A) d
    ck "add" (let r := A.add B; r.toNat == a + b && norm r) d
    ck "sub?" ((A.sub? B).map Big.toNat == (if b ≤ a then some (a - b) else none) &&
      ((A.sub? B).map norm).getD true) d
    ck "sub" (let r := A.sub B; r.toNat == a - b && norm r) d
    ck "mul" (let r := A.mul B; r.toNat == a * b && norm r) d
    ck "divMod" (let (q, r) := A.divMod B; q.toNat == a / b && r.toNat == a % b && norm q && norm r) d
    ck "compare" (Big.compare A B == Ord.compare a b) d
    ck "land" (let r := A.land B; r.toNat == a &&& b && norm r) d
    ck "lor" (let r := A.lor B; r.toNat == a ||| b && norm r) d
    ck "xor" (let r := A.xor B; r.toNat == a ^^^ b && norm r) d
    ck "shiftLeft" (let r := A.shiftLeft k; r.toNat == a <<< k && norm r) d
    ck "shiftRight" (let r := A.shiftRight k; r.toNat == a >>> k && norm r) d
    ck "gcd" (let r := A.gcd B; r.toNat == Nat.gcd a b && norm r) d
    ck "pow" (let e := k % 6; let r := (Big.ofNat (a % 2 ^ 100)).pow e; r.toNat == (a % 2 ^ 100) ^ e && norm r) d
    ck "toDecimalString" (A.toDecimalString == toString a) d
    ck "ofDecimalString" ((Big.ofDecimalString? (toString b)).map Big.toNat == some b) d
    ck "bitLength" (A.bitLength == a.log2 + (if a == 0 then 0 else 1)) d
  -- edge cases: every ordered pair, including equal operands
  for a in edge do
    for b in edge do
      pair a b 64
  -- divisor larger than dividend, equal operands
  let mut r : Rng := ⟨20261024⟩
  for i in [0:10000] do
    let (a, r1) := r.big
    let (b, r2) := r1.big (if i % 10 == 0 then 128 else 512)
    let (k, r3) := r2.below 200
    r := r3
    let b := if i % 50 == 0 then a else b
    pair a b k
  ck "ofDecimalString rejects" ((Big.ofDecimalString? "12a").isNone && (Big.ofDecimalString? "").isNone)
  ck "ofDecimalString 0" ((Big.ofDecimalString? "0000").map Big.toNat == some 0)
  let x ← t.get
  IO.println s!"rt bignum: {x.passed} passed, {x.failed} failed ({edge.size * edge.size + 10000} cases)"
  -- timing: 256-bit mul and 512/256-bit divMod, Big vs runtime Nat (GMP)
  let (a, r1) := r.next
  let mut ops : Array Nat := #[]
  let mut rr := r1
  for _ in [0:64] do
    let mut n := 0
    for _ in [0:4] do
      let (x, r') := rr.next
      rr := r'
      n := n * 2 ^ 64 + x.toNat
    ops := ops.push (n ||| 2 ^ 255)
  let _ := a
  let bigs := ops.map Big.ofNat
  let iters := 20000
  let time (label : String) (k : Nat → Nat) : IO Unit := do
    let t0 ← IO.monoNanosNow
    let mut acc := 0
    for i in [0:iters] do acc := acc + k i
    let dt := (← IO.monoNanosNow) - t0
    IO.println s!"  {label}: {iters * 1000000000 / max dt 1} ops/s (check {acc % 1000})"
  time "256-bit mul, Big" fun i => (bigs[i % 64]!.mul bigs[(i + 1) % 64]!).limbs.size
  time "256-bit mul, Nat" fun i => (ops[i % 64]! * ops[(i + 1) % 64]!).log2
  let prods := (Array.range 64).map fun i => bigs[i]!.mul bigs[(i + 7) % 64]!
  let prodsN := (Array.range 64).map fun i => ops[i]! * ops[(i + 7) % 64]! + i
  let prods := (Array.range 64).map fun i => prods[i]!.add (Big.ofNat i)
  time "512/256-bit divMod, Big" fun i => (prods[i % 64]!.divMod bigs[(i + 3) % 64]!).2.limbs.size
  time "512/256-bit divMod, Nat" fun i => (prodsN[i % 64]! % ops[(i + 3) % 64]!).log2
  -- Ideil.Rt.IO
  let io ← IO.mkRef ({} : Tally)
  let cio (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then io.modify fun x => { x with passed := x.passed + 1 }
    else
      io.modify fun x => { x with failed := x.failed + 1 }
      IO.eprintln s!"FAIL io {name} {detail}"
  let tmp ← Rt.IO.createTempDir
  let d := tmp / "a" / "b"
  Rt.IO.mkdirAll d
  cio "mkdirAll" (← Rt.IO.isDir d)
  Rt.IO.mkdirAll d
  let f := d / "x.txt"
  Rt.IO.writeFile f "héllo\nwörld\n"
  cio "readFile" ((← Rt.IO.readFile f) == "héllo\nwörld\n")
  let st ← Rt.IO.stat f
  cio "stat size" (st.size == "héllo\nwörld\n".utf8ByteSize && st.kind == .file) s!"{repr st}"
  cio "stat mtime" (st.mtimeSec > 1600000000)
  cio "exists" ((← Rt.IO.fileExists f) && !(← Rt.IO.fileExists (d / "nope")))
  let bad := d / "bad.txt"
  Rt.IO.writeBytes bad (ByteArray.mk #[0x61, 0x62, 0xff, 0x63])
  let msg ← try discard <| Rt.IO.readFile bad; pure "" catch e => pure (toString e)
  cio "invalid utf8" (msg.contains "not valid UTF-8" && msg.contains "offset 2") msg
  let big := String.ofList (List.replicate 300000 'z')
  Rt.IO.writeFile (d / "big") big
  cio "big file" ((← Rt.IO.readFile (d / "big")) == big)
  Rt.IO.rename (d / "big") (d / "big2")
  cio "rename" (!(← Rt.IO.fileExists (d / "big")) && (← Rt.IO.fileExists (d / "big2")))
  cio "listDir" ((← Rt.IO.listDir d) == #["bad.txt", "big2", "x.txt"]) s!"{← Rt.IO.listDir d}"
  let missing ← try discard <| Rt.IO.readFile (d / "nope"); pure "" catch e => pure (toString e)
  cio "missing file error" (missing.contains "no such file") missing
  let r1 ← Rt.IO.run { cmd := "sh", args := #["-c", "echo out; echo err >&2; exit 3"] }
  cio "run" (r1.map (fun o => (o.exitCode, o.stdout, o.stderr)) == some (3, "out\n", "err\n"))
  let r2 ← Rt.IO.run { cmd := "pwd", cwd := some d }
  let real := (← Rt.IO.run { cmd := "sh", args := #["-c", "cd \"$0\" && pwd -P", d.toString] })
  cio "run cwd" ((r2.map (·.stdout)) == (real.map (·.stdout)) || (r2.map (·.stdout)) == some s!"{d}\n")
  let r3 ← Rt.IO.run { cmd := "sh", args := #["-c", "echo $IDEIL_RT_X"], env := #[("IDEIL_RT_X", some "42")] }
  cio "run env" ((r3.map (·.stdout)) == some "42\n")
  let t0 ← Rt.IO.monoMs
  let r4 ← Rt.IO.run { cmd := "sleep", args := #["5"] } (timeoutMs? := some 200)
  let dt := (← Rt.IO.monoMs) - t0
  cio "run timeout" (r4.isNone && dt < 2000) s!"{dt} ms"
  let r5 ← try discard <| Rt.IO.run { cmd := "/nonexistent/prog" }; pure "" catch e => pure (toString e)
  cio "spawn missing exe" (!r5.isEmpty) r5
  let c ← Rt.IO.spawn { cmd := "sh", args := #["-c", "echo one; sleep 0.2; echo two; printf three"] }
  let lr ← Rt.IO.LineReader.new c.stdout?.get!
  let l1 ← lr.next
  let l2 ← lr.next
  let l3 ← lr.next
  let l4 ← lr.next
  let code ← c.wait
  cio "spawn lines" ([l1, l2, l3, l4] == [some "one", some "two", some "three", none] && code == 0)
    s!"{[l1, l2, l3, l4]}"
  c.stdout?.get!.close
  if let some e := c.stderr? then e.close
  Rt.IO.removeAll tmp
  cio "removeAll" (!(← Rt.IO.fileExists tmp))
  cio "lossy" (Rt.IO.decodeLossy (ByteArray.mk #[0x61, 0xff, 0x62]) == "a�b")
  let y ← io.get
  IO.println s!"rt io: {y.passed} passed, {y.failed} failed"
  return if x.failed + y.failed == 0 then 0 else 1
