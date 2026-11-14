/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Fuzz harness

Random inputs for IDEiL's parsers and pure helpers, checked against an oracle, with the failing
inputs shrunk and kept as regression cases. The targets are in the other `LeanTests/Fuzz/`
modules; `LeanTests/FuzzMain.lean` runs them (`ideil-fuzz`, the `fuzz` stage of `scripts/qa.sh`).

Every input is a byte string, whatever the target reads: a target's generator writes bytes
biased towards its grammar (an alphabet of the characters and tokens that matter to it), and a
target that needs more than text (a grid size, an edit, a chunking) reads its parameters from the
input's first bytes with a `Reader`, which gives zero past the end. So one shrinker and one
fixture format (`tests/fixtures/fuzz/<target>/<hash>.bin`, the raw bytes) serve every target,
and every byte string is a valid input of every target.

A check fails when its oracle returns a message or when the code under test panics: a Lean
`a[i]!` out of range or a `get!` on `none` prints a `PANIC` message on Lean's standard error and
goes on with a default value, so `runCheck` points the standard error at a buffer while the check
runs and counts anything written there as a failure.

## Main definitions

* `Rng`: xorshift64*, reproducible from a seed.
* `Gen`, `Gen.below`, `Gen.pick`, `Gen.bytesOver`, `Gen.tokens`, `Gen.withParams`, `Gen.mutate`:
  generators.
* `Reader`: the parameters of a structured input, read from its bytes.
* `Target`: a named generator and oracle.
* `runCheck`, `shrink`: one checked input, a failing input made small.
-/

namespace LeanTests.Fuzz

/-! ## Random numbers -/

/-- The state of an xorshift64* generator (never zero). -/
structure Rng where
  /-- The 64-bit state. -/
  s : UInt64
  deriving Repr, Inhabited

/-- A generator started from `seed`: the seed mixed by one splitmix64 step, so that nearby
seeds give unrelated streams; never the zero state. -/
def Rng.ofSeed (seed : Nat) : Rng :=
  let z := seed.toUInt64 + 0x9E3779B97F4A7C15
  let z := (z ^^^ (z >>> 30)) * 0xBF58476D1CE4E5B9
  let z := (z ^^^ (z >>> 27)) * 0x94D049BB133111EB
  let z := z ^^^ (z >>> 31)
  ⟨if z == 0 then 1 else z⟩

/-- The next 64 random bits and the advanced generator. -/
def Rng.next (r : Rng) : UInt64 × Rng :=
  let x := r.s
  let x := x ^^^ (x >>> 12)
  let x := x ^^^ (x <<< 25)
  let x := x ^^^ (x >>> 27)
  (x * 2685821657736338717, ⟨x⟩)

/-! ## Generators -/

/-- What a generator carries: the random state and the size scale (1 in the `qa.sh` stage; a
long run raises it for longer inputs). -/
structure GenState where
  /-- The random state. -/
  rng : Rng
  /-- Lengths are drawn below `maxLen * scale`. -/
  scale : Nat := 1

/-- A generator of random values. -/
abbrev Gen := StateM GenState

/-- A number below `n` (0 when `n` is 0). -/
def Gen.below (n : Nat) : Gen Nat := do
  let st ← get
  let (v, r) := st.rng.next
  set { st with rng := r }
  return (v >>> 11).toNat % max n 1

/-- A length below `maxLen` times the size scale. -/
def Gen.len (maxLen : Nat) : Gen Nat := do
  Gen.below (maxLen * (← get).scale)

/-- One element of `xs`, uniformly (the default value when `xs` is empty). -/
def Gen.pick {α : Type} [Inhabited α] (xs : Array α) : Gen α := do
  return xs[← Gen.below xs.size]!

/-- A byte string of length below `maxLen` (scaled) over the bytes `alpha`. -/
def Gen.bytesOver (alpha : Array UInt8) (maxLen : Nat) : Gen ByteArray := do
  let n ← Gen.len maxLen
  let mut b := ByteArray.emptyWithCapacity n
  for _ in [0:n] do
    b := b.push (← Gen.pick alpha)
  return b

/-- The UTF-8 bytes of fewer than `maxTokens` (scaled) tokens drawn from `toks`: the grammar's
keywords, delimiters and escapes, so the input reaches the parser's interesting states. -/
def Gen.tokens (toks : Array String) (maxTokens : Nat) : Gen ByteArray := do
  let n ← Gen.len maxTokens
  let mut s := ""
  for _ in [0:n] do
    s := s ++ (← Gen.pick toks)
  return s.toUTF8

/-- `b` with one to four random byte mutations: a byte replaced by any value, a byte deleted, a
byte inserted, a chunk repeated, or the end cut off. Mixed into the structured generators so the
refusal paths of a decoder stay covered next to the inputs it accepts. -/
def Gen.mutate (b : ByteArray) : Gen ByteArray := do
  let mut b := b
  for _ in [0:(← Gen.below 4) + 1] do
    let i ← Gen.below (b.size + 1)
    match ← Gen.below 5 with
    | 0 => if i < b.size then b := b.set! i (← Gen.below 256).toUInt8
    | 1 => if i < b.size then b := b.extract 0 i ++ b.extract (i + 1) b.size
    | 2 => b := b.extract 0 i ++ ByteArray.mk #[(← Gen.below 256).toUInt8] ++ b.extract i b.size
    | 3 =>
      let k ← Gen.below 16
      b := b.extract 0 (i + k) ++ b.extract i b.size
    | _ => b := b.extract 0 i
  return b

/-- `k` random parameter bytes (read back with a `Reader`) followed by the body. -/
def Gen.withParams (k : Nat) (body : Gen ByteArray) : Gen ByteArray := do
  let mut b := ByteArray.emptyWithCapacity k
  for _ in [0:k] do
    b := b.push (← Gen.below 256).toUInt8
  return b ++ (← body)

/-- The characters of `s`, one token each. -/
def chars (s : String) : Array String := s.toList.toArray.map String.singleton

/-- Every byte value, for targets that read raw bytes. -/
def allBytes : Array UInt8 := (Array.range 256).map (·.toUInt8)

/-! ## Reading an input's parameters -/

/-- A position in an input's bytes: structured targets read their parameters from the front. -/
structure Reader where
  /-- The input. -/
  bytes : ByteArray
  /-- The next byte to read. -/
  pos : Nat := 0

/-- The next byte, 0 past the end of the input. -/
def Reader.byte : StateM Reader Nat := do
  let r ← get
  set { r with pos := r.pos + 1 }
  return if r.pos < r.bytes.size then r.bytes[r.pos]!.toNat else 0

/-- A number below `n` from the next byte (0 when `n` is 0). -/
def Reader.below (n : Nat) : StateM Reader Nat := do
  return (← Reader.byte) % max n 1

/-- The bytes not read yet. -/
def Reader.rest : StateM Reader ByteArray := do
  let r ← get
  set { r with pos := r.bytes.size }
  return r.bytes.extract r.pos r.bytes.size

/-- Run a reader over `b`. -/
def Reader.run {α : Type} (b : ByteArray) (act : StateM Reader α) : α :=
  (act.run { bytes := b }).1

/-- A byte string as text: valid UTF-8 as it is, otherwise every byte outside ASCII as U+FFFD
(so a shrunk input that cut a character in two is still text). -/
def text (b : ByteArray) : String :=
  match String.fromUTF8? b with
  | some s => s
  | none => String.ofList (b.toList.map fun x => if x < 128 then Char.ofNat x.toNat else '�')

/-- An input shown in a failure line: a Lean string literal when it is UTF-8, else its bytes. -/
def showInput (b : ByteArray) : String :=
  match String.fromUTF8? b with
  | some s => s.quote
  | none => s!"bytes {b.toList}"

/-! ## Targets -/

/-- One fuzzed parser or helper: its generator and its oracle. -/
structure Target where
  /-- The name: the fixture folder `tests/fixtures/fuzz/<name>/` and `--target`. -/
  name : String
  /-- What is checked, one line (`--list`). -/
  doc : String
  /-- Random inputs. -/
  gen : Gen ByteArray
  /-- `none` when the input passes, else what went wrong. -/
  check : ByteArray → IO (Option String)
  /-- Inputs per run, in quarters of the run's count (a slow target less, a fast one more). -/
  weight : Nat := 4
  /-- A known defect that is not fixed yet: the row of `docs/qa/BUGS.md` that names it, for an
  input that shows it (such an input is counted, not failed); `none` for any other input. The
  package that fixes the defect removes its case here. -/
  knownOpen : ByteArray → Option String := fun _ => none
  /-- Whether an input reaches the oracle's real check rather than a refusal the oracle passes
  (a decoder's `.error`, a parser's `none`); `none`: the target does not count it. A target
  whose oracle only checks what its parser accepts sets it, so a run shows how many inputs were
  checked. -/
  reaches : Option (ByteArray → Bool) := none
  /-- The smallest share of a run's inputs, in percent, that must reach the oracle (`reaches`): a
  generator that stops producing accepted inputs fails the run instead of passing everything. -/
  minReachPct : Nat := 0

/-- A target with a pure oracle. -/
def Target.pure (name doc : String) (gen : Gen ByteArray) (check : ByteArray → Option String)
    (weight : Nat := 4) : Target :=
  { name, doc, gen, check := fun b => return check b, weight }

/-- `none` when `ok`, else `some msg` (the message built only on failure). -/
def expect (ok : Bool) (msg : Unit → String) : Option String :=
  if ok then none else some (msg ())

/-- The first failure of a list of checks. -/
def firstFail (cs : List (Unit → Option String)) : Option String :=
  cs.findSome? fun c => c ()

/-- The first line of `s`, cut to 200 characters. -/
private def firstLine (s : String) : String :=
  ((s.splitOn "\n").headD "").take 200 |>.toString

/-- Run `t`'s check on `b` with Lean's standard error captured: the oracle's message, or the first
line of a panic message (or of anything else the code under test wrote there). An exception the
check throws is a failure too. -/
def runCheck (t : Target) (b : ByteArray) : IO (Option String) := do
  let buf ← IO.mkRef ({} : IO.FS.Stream.Buffer)
  let old ← IO.setStderr (IO.FS.Stream.ofBuffer buf)
  let r ← try t.check b catch e => pure (some s!"exception: {e}")
  let _ ← IO.setStderr old
  let out := (← buf.get).data
  if out.size > 0 then
    let msg := (text (out.extract 0 4096)).trimAscii.toString
    return some s!"panic or stderr output: {firstLine msg}"
  return r

/-! ## Shrinking -/

/-- `b` without the bytes `[i, i + k)`. -/
private def cut (b : ByteArray) (i k : Nat) : ByteArray :=
  b.extract 0 i ++ b.extract (i + k) b.size

/-- Simpler values to try for one byte, simplest first: `a`, `0`, a space, half the value; only
those below the byte itself, so every accepted change makes the input smaller in the order
(length, then bytes). -/
private def simpler (x : UInt8) : List UInt8 :=
  [0x61, 0x30, 0x20, x / 2].filter (· < x) |>.eraseDups

/-- A smaller input that still fails `fails`, from a failing `b`: chunks deleted (halves, then
quarters, down to single bytes) while the input still fails, then each byte replaced by a simpler
one; repeated until nothing changes or `budget` checks were spent. -/
def shrink (fails : ByteArray → IO Bool) (b : ByteArray) (budget : Nat := 4000) :
    IO ByteArray := do
  let mut b := b
  let mut left := budget
  let mut changed := true
  while changed && left > 0 do
    changed := false
    let mut k := max (b.size / 2) 1
    while k ≥ 1 && left > 0 do
      let mut i := 0
      while i + k ≤ b.size && left > 0 do
        left := left - 1
        let c := cut b i k
        if ← fails c then
          b := c
          changed := true
        else i := i + k
      if k == 1 then break
      k := k / 2
    let mut i := 0
    while i < b.size && left > 0 do
      for v in simpler b[i]! do
        if left == 0 then break
        left := left - 1
        let c := b.set! i v
        if ← fails c then
          b := c
          changed := true
          break
      i := i + 1
  return b

/-! ## Fixtures -/

/-- The 64-bit FNV-1a hash of `b`: a fixture's file name. -/
def hashBytes (b : ByteArray) : UInt64 :=
  b.foldl (fun h x => (h ^^^ x.toUInt64) * 0x100000001b3) 0xcbf29ce484222325

/-- 16 lower-case hex digits of `h`. -/
def hex16 (h : UInt64) : String := Id.run do
  let ds := "0123456789abcdef".toList.toArray
  let mut s := ""
  for k in [0:16] do
    s := s.push ds[((h >>> ((15 - k) * 4).toUInt64) &&& 0xf).toNat]!
  return s

end LeanTests.Fuzz
