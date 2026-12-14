/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Measured times, opaque outside this module

The one place where a timing unit reads a clock, and the one place where a measured time is
compared with a bound. A test gets a time only as a `Span` (from `Stamp.now` and `Stamp.span`,
`timeOf`, `timeOfPure`, `timed`, `timedPure`), whose value is private to this module: a test can
add, subtract (to zero at the least), scale, share out over runs, sum and take medians,
percentiles, the least or the largest of spans: each result is a `Span` again, which has no text
and no equality, so no such operation maps "within the bound" to a value a test can recognise. A
test can show a span, never compare one.

**What the types guarantee.** In safe code that names no private constant of this module,
nothing turns a `Span` into a value a program can look at. Each of `Span`, `Stamp`, `SpanText` (a
span's digits, `Span.msText` and the like) and `Note` (a text with span digits in it, `note!`) is
the carrier of an `opaque` constant (`NonemptyType`, as Lean's `ST.Ref`): it has no constructor,
no field, no recursor and no `casesOn`, and the kernel cannot unfold it. So no instance written or
derived outside this module can decide anything about one: `deriving instance` (`Ord`,
`DecidableEq`, `Hashable`, `BEq`, `Repr`, `ToString`, `Inhabited`, `Nonempty`, `TypeName`,
`ToExpr`, `ToJson`) fails, `cases`, `match` and a structure update do not elaborate, a classical
decision does not compile to code, and `decide` and `rfl` cannot reduce a carrier. The only
functions that take one and give back something observable are the bounds (`boundCheck`,
`boundCheckAll`, `loadBoundTime`, `Measured.report`: a check through the test's callback, its name
`time bound exceeded: <name>` when it fails, `timeBoundWords`) and the floor of a wait
(`floorCheck`, an ordinary check), and a `Note` goes only to a check's detail (`checkNote` and the
bounds' `detail`) or to standard output (`say`), which returns nothing. So a comparison of a time,
of its text or of anything made from them does not compile; `LeanTests/OpaqueTimes.lean` holds each
such form as a `#check_failure`, and each derived instance and `cases` under `#guard_msgs`. A note
made from a string goes through `Note.ofString`, so the coercion names no private constant.

**What the clock rule adds.** The types say nothing about code that names a private constant of
this module (by its mangled name, in an `elab`) or that is compiled from something else than the
Lean it reads (`unsafe`, `implemented_by`, `extern`, `csimp`). The clock rule on the built
environment (`lake exe ideil-reach clocks`, `LeanTests/Reach/Clocks.lean`, in the reach stage of
every gate) is the check that decides: it reads every constant that a test module declares, as the
compiler sees it, so a macro, an `elab`, code elaborated from a string literal or a name bound to a
clock is the same reference as the plain spelling. No such constant refers to a private constant of
this module; none is unsafe, implemented by another function, bound to C or a `csimp`
replacement, or refers to `unsafeCast`, `ptrAddrUnsafe`, `lcProof`, the unsafe runs of `IO` or the
evaluators of `Lean`, outside the modules of `scripts/native-allow.txt` (which name no measured
time and declare no native code over any type); none is an instance of a class for the four types;
and none refers to a clock source or to a timer source (a sleep, a timer, an observer of a task's
end) unless `scripts/clock-allow.txt` names its declaration with the reason. The sources are every
constant, of the toolchain and of IDEiL, from which a clock or a timer is reachable, whatever its
name and its type. The
static rule over the source text (`scripts/retry_rule.py`, `lean_clocks_outside_support`) is a
fast first line; it also holds every function that a timing unit reaches to reading no clock at
all.

**What remains** is outside what either says: a check callback of the test's own handed to a
bound, to `checkNote` or to `waitCheck`, which then sees the outcome or the detail's text; whether
`measureTwice` retried; a count the test keeps itself (how often its wait's condition was asked, or
a counter that a task increments while the work runs and that the test reads after it, with no
observer of the task's end); a wait of this module used as a timer (the work in a task,
`waitUntil`, then the state read: the documented form of a wait for a state, which a slow machine
fails as an ordinary check, never retried); what a declaration that `clock-allow.txt` names takes
from the sources its row records (the row records each source and how many times the declaration
refers to it, and the rule fails on a change of them, but a time limit that the declaration sets on
a wait of the product is read in the row's reason, not found); a test that reads back
its own output or log file; a time that another process reports (a child that prints one) or the
time of a whole process measured from outside it; a polymorphic function outside `LeanTests`
compiled from unsafe code; a clock reading that native code keeps in memory and another function
gives back, when the native call graph does not see it and it is not listed by hand; and a wait
that native code makes through Objective-C messages (the window's event poll). A wait for a state
uses `waitUntil`, which reads the clock here and returns nothing (the test reads the state
afterwards), or `waitCheck`, which reports a wait that ended at its limit as a failed ordinary
check.

The CPU time of the test process is read from `ps -o cputime=` (user plus system time, centiseconds
on macOS and procps): a wall-clock bound measured the load (`50k first frame < 150 ms` failed at
169 ms under a parallel build and passed at 122 ms alone).
-/

namespace LeanTests.Support

/-- A check's callback: the check's name, whether it held, a detail shown on failure. -/
abbrev Check := String → Bool → String → IO Unit

/-! ### The opaque carriers

Each of the four types below is the carrier of an `opaque` constant (`NonemptyType`), as Lean's own
`ST.Ref` is: it has no constructor, no field, no recursor and no `casesOn`, and the kernel cannot
unfold it, so no `match`, `cases`, structure update, derived instance (`deriving instance`, which
looks through the definition and finds no instance of the carrier), `decide` or `rfl` outside this
module can see its value. The only maps between a value and a number or a string are the private
`opaque` constants `mk` and `ns` (or `text`), compiled as the identity (`implemented_by` an
`unsafeCast`: a carrier is held at run time as the `Nat` or `String` it was made from). -/

/-- The carrier of `Span` (opaque). -/
private opaque SpanPointed : NonemptyType.{0}

/-- A measured time. Its value is opaque outside this module: a span can be added, subtracted,
scaled, summed and shown in a `Note`, never compared or read (see the module doc). -/
def Span : Type := SpanPointed.type

instance : Nonempty Span := SpanPointed.property

/-- The run-time form of `Span.mk`: the number itself. -/
private unsafe def Span.mkImpl (n : Nat) : Span := unsafeCast n

/-- The span of `n` nanoseconds. -/
@[implemented_by Span.mkImpl] private opaque Span.mk (n : Nat) : Span

/-- The run-time form of `Span.ns`: the number itself. -/
private unsafe def Span.nsImpl (s : Span) : Nat := unsafeCast s

/-- The time of `s` in nanoseconds. -/
@[implemented_by Span.nsImpl] private opaque Span.ns (s : Span) : Nat

namespace Span

/-- No time. -/
def zero : Span := mk 0

/-- `n` nanoseconds (a limit, or a constant of a bound). -/
def ofNs (n : Nat) : Span := mk n

/-- `n` microseconds. -/
def ofUs (n : Nat) : Span := mk (n * 1000)

/-- `n` milliseconds. -/
def ofMs (n : Nat) : Span := mk (n * 1000000)

/-- `x` milliseconds (a fractional limit), rounded down to a nanosecond. -/
def ofMsFloat (x : Float) : Span := mk (x * 1000000).toUInt64.toNat

instance : Add Span := ⟨fun a b => mk (a.ns + b.ns)⟩
/-- The time from `b` to `a` (zero when `b` is longer): a span again, which only a bound or a note
can take. -/
instance : Sub Span := ⟨fun a b => mk (a.ns - b.ns)⟩
instance : HMul Nat Span Span := ⟨fun k a => mk (k * a.ns)⟩
instance : HMul Span Nat Span := ⟨fun a k => mk (a.ns * k)⟩
/-- A span shared out over `k` runs (the time of one): a span again, which only a bound or a note
can take. -/
instance : HDiv Span Nat Span := ⟨fun a k => mk (a.ns / k)⟩
instance : Inhabited Span := ⟨zero⟩

/-- The sum of `xs`. -/
def sum (xs : Array Span) : Span := mk (xs.foldl (fun a x => a + x.ns) 0)

/-- `xs` sorted from the shortest. -/
private def sorted (xs : Array Span) : Array Nat := (xs.map (·.ns)).qsort (· < ·)

/-- The median of `xs` (the upper one of an even count; zero for none). -/
def median (xs : Array Span) : Span := mk ((sorted xs).getD (xs.size / 2) 0)

/-- The value at `num / den` of `xs` sorted from the shortest (`percentile xs 9 10`: the 90th
percentile), zero for none. -/
def percentile (xs : Array Span) (num den : Nat) : Span :=
  mk ((sorted xs).getD (xs.size * num / den) 0)

/-- The shortest of `xs` (zero for none). -/
def least (xs : Array Span) : Span := mk ((sorted xs).getD 0 0)

/-- The longest of `xs` (zero for none). -/
def largest (xs : Array Span) : Span := mk (xs.foldl (fun a x => max a x.ns) 0)

end Span

/-- The carrier of `SpanText` (opaque). -/
private opaque SpanTextPointed : NonemptyType.{0}

/-- A span shown for a reader (`Span.msText` and the like): its value rounded to three significant
digits (`1234567` µs shows as `1230000`), with no unit. Like `Span`, it is opaque outside this
module: it has no `ToString`, no equality, no order and no way back to a number or a string, and it
goes only into a `Note` (`note!`), which goes only to a check's detail or to standard output, so
the text of a measured time decides no check. -/
def SpanText : Type := SpanTextPointed.type

instance : Nonempty SpanText := SpanTextPointed.property

/-- The run-time form of `SpanText.mk`: the string itself. -/
private unsafe def SpanText.mkImpl (t : String) : SpanText := unsafeCast t

/-- The span text `t`. -/
@[implemented_by SpanText.mkImpl] private opaque SpanText.mk (t : String) : SpanText

/-- The run-time form of `SpanText.text`: the string itself. -/
private unsafe def SpanText.textImpl (t : SpanText) : String := unsafeCast t

/-- The string of `t`. -/
@[implemented_by SpanText.textImpl] private opaque SpanText.text (t : SpanText) : String

/-- The carrier of `Note` (opaque). -/
private opaque NotePointed : NonemptyType.{0}

/-- A text for a reader that may hold span digits (`SpanText`), made by `note!` (an interpolated
string whose parts are span texts, notes or any value with `ToString`), `++`, or a `String`. Like
`Span`, it is opaque outside this module: it has no `ToString` and no equality, and it goes only to
a check's detail (`checkNote`, the bounds' `detail`) or to standard output (`say`). -/
def Note : Type := NotePointed.type

instance : Nonempty Note := NotePointed.property

/-- The run-time form of `Note.mk`: the string itself. -/
private unsafe def Note.mkImpl (t : String) : Note := unsafeCast t

/-- The note `t`. -/
@[implemented_by Note.mkImpl] private opaque Note.mk (t : String) : Note

/-- The run-time form of `Note.text`: the string itself. -/
private unsafe def Note.textImpl (n : Note) : String := unsafeCast n

/-- The string of `n`. -/
@[implemented_by Note.textImpl] private opaque Note.text (n : Note) : String

instance : Append Note := ⟨fun a b => Note.mk (a.text ++ b.text)⟩
/-- The note of the text `t` (a text with no span digits). The coercion from `String` unfolds to
this function, so a test that makes a note from a string names no private constant of this
module. -/
def Note.ofString (t : String) : Note := Note.mk t

instance : Coe String Note := ⟨Note.ofString⟩
instance : Inhabited Note := ⟨Note.mk ""⟩

/-- The notes `ns` one after the other, `sep` between two. -/
def Note.join (sep : String) (ns : Array Note) : Note :=
  Note.mk (sep.intercalate (ns.map (·.text)).toList)

/-- What can be a part of a `Note`: a span's text, a note, or any value with `ToString`. -/
class ToNote (α : Type) where
  /-- The value as a note. -/
  toNote : α → Note

instance : ToNote SpanText := ⟨fun t => Note.mk t.text⟩
instance : ToNote Note := ⟨id⟩
instance (priority := low) {α : Type} [ToString α] : ToNote α := ⟨fun a => Note.mk (toString a)⟩
instance {α : Type} [ToNote α] : ToNote (Array α) :=
  ⟨fun xs =>
    Note.mk ("#[" ++ ", ".intercalate (xs.map fun x => (ToNote.toNote x).text).toList ++ "]")⟩

/-- `note!"…{x}…"`: an interpolated string as a `Note`, each part through `ToNote` (a span's text,
a note, any value with `ToString`). -/
syntax:max "note!" interpolatedStr(term) : term

macro_rules
  | `(note! $s) => do s.expandInterpolatedStr (← `(Note)) (← `(ToNote.toNote))

/-- Writes `n` and a line end to standard output (the suite's log), and returns nothing. -/
def say (n : Note) : IO Unit := IO.println n.text

/-- The check `name` through `check`, with `ok`, its detail the note `detail` (it may hold span
digits, which only the reader of the check's line sees). -/
def checkNote (check : String → Bool → String → IO Unit) (name : String) (ok : Bool)
    (detail : Note) : IO Unit :=
  check name ok detail.text

/-- `n` rounded to its three most significant digits (`123456` to `123000`; under 1000
unchanged). -/
private def sig3 (n : Nat) : Nat := Id.run do
  let mut p := 1
  while n / p ≥ 1000 do p := p * 10
  return (n + p / 2) / p * p

/-- `x` rounded to three significant digits, as text (`1.23`, `0.0456`, `123`). -/
private def sig3Float (x : Float) : String :=
  if x ≤ 0 then "0" else
  let e := Float.floor (Float.log10 x)
  let scale := Float.pow 10 (2 - e)
  let r := Float.round (x * scale) / scale
  if e ≥ 2 then toString r.toUInt64.toNat else
  -- (the digits after the point that three significant digits need)
  let places := (2 - e).toUInt64.toNat
  let whole := r.floor.toUInt64.toNat
  let frac := ((r - r.floor) * Float.pow 10 places.toFloat).round.toUInt64.toNat
  let fs := toString frac
  s!"{whole}.{String.ofList (List.replicate (places - min places fs.length) '0')}{fs}"

namespace Span

/-- The span in milliseconds, three significant digits, as text (`"12"`, `"1230"`). -/
def msText (a : Span) : SpanText := SpanText.mk (toString (sig3 (a.ns / 1000000)))

/-- The span in microseconds, three significant digits, as text (`"1230"`). -/
def usText (a : Span) : SpanText := SpanText.mk (toString (sig3 (a.ns / 1000)))

/-- The span in nanoseconds, three significant digits, as text. -/
def nsText (a : Span) : SpanText := SpanText.mk (toString (sig3 a.ns))

/-- The span in milliseconds with a fraction, three significant digits, as text (`"1.23"`). -/
def msFloatText (a : Span) : SpanText := SpanText.mk (sig3Float (a.ns.toFloat / 1000000))

/-- The span in microseconds with a fraction, three significant digits, as text. -/
def usFloatText (a : Span) : SpanText := SpanText.mk (sig3Float (a.ns.toFloat / 1000))

/-- `n` items in `a`, as items per second, three significant digits, as text (`"∞"` for no time). -/
def perSecondText (a : Span) (n : Nat) : SpanText :=
  SpanText.mk (if a.ns == 0 then "∞" else toString (sig3 (n * 1000000000 / a.ns)))

end Span

/-- The carrier of `Stamp` (opaque). -/
private opaque StampPointed : NonemptyType.{0}

/-- A reading of the monotonic clock. Like `Span`, it is opaque outside this module. -/
def Stamp : Type := StampPointed.type

instance : Nonempty Stamp := StampPointed.property

/-- The run-time form of `Stamp.mk`: the number itself. -/
private unsafe def Stamp.mkImpl (n : Nat) : Stamp := unsafeCast n

/-- The reading `n` (the clock's nanoseconds). -/
@[implemented_by Stamp.mkImpl] private opaque Stamp.mk (n : Nat) : Stamp

/-- The run-time form of `Stamp.ns`: the number itself. -/
private unsafe def Stamp.nsImpl (t : Stamp) : Nat := unsafeCast t

/-- The clock's nanoseconds of `t`. -/
@[implemented_by Stamp.nsImpl] private opaque Stamp.ns (t : Stamp) : Nat

/-- The monotonic clock now. -/
def Stamp.now : IO Stamp := return Stamp.mk (← IO.monoNanosNow)

/-- The time from `t0` to `t1` (zero when `t1` is earlier). -/
def Stamp.span (t0 t1 : Stamp) : Span := Span.ofNs (t1.ns - t0.ns)

/-- The time from `t0` to now. -/
def Stamp.elapsed (t0 : Stamp) : IO Span := return t0.span (← Stamp.now)

/-- `act` and its wall time. -/
def timeOf {α : Type} (act : IO α) : IO (α × Span) := do
  let t0 ← Stamp.now
  let a ← act
  return (a, t0.span (← Stamp.now))

/-- `f ()` evaluated and its wall time: a thunk, so the work happens between the two readings. -/
def timeOfPure {α : Type} (f : Unit → α) : IO (α × Span) := do
  let t0 ← Stamp.now
  let a ← IO.lazyPure f
  return (a, t0.span (← Stamp.now))

/-- Waits until `cond` holds, asking every `stepMs` milliseconds and at most `limitMs`
milliseconds in all. It returns nothing: whether the state came before the limit depends on the
wall time, so a test reads the state itself afterwards (an ordinary check of a state), or waits
with `waitCheck`, which reports a wait that ended at its limit as a failed check. -/
def waitUntil (cond : IO Bool) (limitMs : Nat) (stepMs : Nat := 10) : IO Unit := do
  let deadline := (← IO.monoMsNow) + limitMs
  repeat
    if ← cond then return
    if (← IO.monoMsNow) ≥ deadline then return
    IO.sleep stepMs.toUInt32
  return

/-- Waits as `waitUntil` does, then the check `name` through `check`: it holds when `cond` held
before the limit. A wait that ended at the limit is an ordinary failed check, its detail
`the state did not come within <limitMs> ms`, then `detail`; it is never named as a time bound
(`timeBoundWords`), so no retry passes it. -/
def waitCheck (check : Check) (name : String) (cond : IO Bool) (limitMs : Nat)
    (stepMs : Nat := 10) (detail : Note := "") : IO Unit := do
  let deadline := (← IO.monoMsNow) + limitMs
  let mut came := false
  repeat
    if ← cond then came := true; break
    if (← IO.monoMsNow) ≥ deadline then break
    IO.sleep stepMs.toUInt32
  let more := if detail.text.isEmpty then "" else s!"; {detail.text}"
  check name came s!"the state did not come within {limitMs} ms{more}"

/-- `0` or `1`, which the compiler cannot know: a unit sizes its work with it so that the work is
not computed once at compile time. It is a random bit (`IO.getRandomBytes`), never a clock's, so
nothing about a time can be read through it; the static rule takes it only bound to a name
(`let t ← runtimeBit`, `scripts/retry_rule.py`). -/
def runtimeBit : IO Nat := return ((← IO.getRandomBytes 1).get! 0).toNat % 2

/-- `[[H:]M:]S.cc` (ps's `cputime`) in milliseconds. -/
def parseCpuTime (t : String) : Option Nat := do
  let parts := (t.trimAscii.toString.splitOn ":").reverse
  let secParts := (parts.headD "").splitOn "."
  let s ← (secParts.headD "").toNat?
  let frac := secParts.getD 1 "0"
  let cs ← (frac.take 2).toString.toNat?
  let cs := if frac.length == 1 then cs * 10 else cs
  let m ← (parts.getD 1 "0").toNat?
  let h ← (parts.getD 2 "0").toNat?
  return ((h * 60 + m) * 60 + s) * 1000 + cs * 10

/-- This process's CPU time so far (ms), `none` when unknown. -/
private def cpuMs : IO (Option Nat) := do
  try
    let out ← IO.Process.output
      { cmd := "ps", args := #["-o", "cputime=", "-p", toString (← IO.Process.getPID)] }
    return if out.exitCode == 0 then parseCpuTime out.stdout else none
  catch _ => return none

/-- This process's CPU time so far, `none` when unknown. -/
def cpuNow : IO (Option Span) := return (← cpuMs).map Span.ofMs

/-- Run `act`; its CPU time when known, else its wall time, with the wall time. -/
def timed {α : Type} (act : IO α) : IO (α × Span × Span) := do
  let c0 ← cpuMs
  let w0 ← Stamp.now
  let a ← act
  let w1 ← Stamp.now
  let c1 ← cpuMs
  let wall := w0.span w1
  let cpu := match c0, c1 with | some x, some y => Span.ofMs (y - x) | _, _ => wall
  return (a, cpu, wall)

/-- Evaluate `f ()`; its CPU time when known, else its wall time, with the wall time. A thunk, so
the work happens between the two readings. -/
def timedPure {α : Type} (f : Unit → α) : IO (α × Span × Span) := timed (IO.lazyPure f)

/-- The words before the name of a failed bound (`boundCheck`): its `FAIL` line reads
`FAIL: time bound exceeded: <name>`, as a failed `load_bound` of the terminal suite reads
(`tests/pty/harness_py.py`). The retry rule (`scripts/timing-bound.txt`) lets a failed timing stage
pass on its retry only when each of its failed checks starts with them. -/
def timeBoundWords : String := "time bound exceeded: "

/-- A time bound of a timing unit: the check `name` holds when `measured ≤ limit`
(`measured < limit` with `strict`). This is the one way a test asserts a time bound; a state of the
same run (a count, a cursor, a text) is a check of its own, through `check`. A failed bound is named
`timeBoundWords ++ name`, a bound that holds `name`; the detail gives both values, then `detail`. -/
def boundCheck (check : Check) (name : String) (measured limit : Span) (detail : Note := "")
    (strict : Bool := false) : IO Unit :=
  let ok := if strict then measured.ns < limit.ns else measured.ns ≤ limit.ns
  let rel := if strict then "<" else "≤"
  let more := if detail.text.isEmpty then "" else s!"; {detail.text}"
  check (if ok then name else timeBoundWords ++ name) ok
    s!"measured {measured.usFloatText.text} µs, bound {rel} {limit.usFloatText.text} µs{more}"

/-- The floor of a wait (a wait that must last at least its timeout): the check `name` holds when
`measured ≥ floor`. A busy machine only makes a wait longer, so a failure is no load's: it is an
ordinary check, never named as a bound. The detail gives both values, then `detail`. -/
def floorCheck (check : Check) (name : String) (measured floor : Span) (detail : Note := "") :
    IO Unit :=
  let more := if detail.text.isEmpty then "" else s!"; {detail.text}"
  check name (measured.ns ≥ floor.ns)
    s!"measured {measured.usFloatText.text} µs, floor ≥ {floor.usFloatText.text} µs{more}"

/-- Many time bounds as one check `name`: it holds when each row's measured time is at most its
limit (a row: what is measured, the time, the limit). A failed one is named as `boundCheck` names
it, and its detail names each row over its limit, then `detail`. -/
def boundCheckAll (check : Check) (name : String) (rows : Array (String × Span × Span))
    (detail : Note := "") : IO Unit :=
  let over := rows.filter fun (_, v, l) => v.ns > l.ns
  let ok := over.isEmpty
  let shown := over.toList.map fun (n, v, l) =>
    s!"{n}: {v.msFloatText.text} ms (bound {l.msFloatText.text})"
  let more := if detail.text.isEmpty then "" else s!"; {detail.text}"
  check (if ok then name else timeBoundWords ++ name) ok
    s!"{rows.size} bounds, over: {shown}{more}"

/-- A bound of a timing unit on something other than a time (a count, a size, a memory figure):
the check `name` holds when `measured ≤ limit`, named as `boundCheck` names a time bound. -/
def countBound (check : Check) (name : String) (measured limit : Nat) (detail : Note := "") :
    IO Unit :=
  let ok := measured ≤ limit
  let more := if detail.text.isEmpty then "" else s!"; {detail.text}"
  check (if ok then name else timeBoundWords ++ name) ok
    s!"measured {measured}, bound ≤ {limit}{more}"

/-- One try of a timed measurement: the bounds it measured (a name, the measured time, the limit:
the bound holds when the time is at most the limit), its bounds on slow runs (`outliers`), and the
states of the same run (a name, whether it holds), with a detail for the report. -/
structure Measured where
  /-- The bounds: name, measured time, limit. -/
  bounds : Array (String × Span × Span) := #[]
  /-- The bounds on slow runs: name, the runs measured, the runs of the reference, a factor `k`
  and a slack `e`. The bound holds when at most `e` more of the runs measured than of the
  reference's are slower than `k` times the reference's median (a run that a stall of the machine
  slows hits both alike). -/
  outliers : Array (String × Array Span × Array Span × Nat × Nat) := #[]
  /-- The states: name, whether it holds. -/
  states : Array (String × Bool) := #[]
  /-- The numbers, for the report. -/
  detail : Note := ""

/-- The runs of `xs` slower than `k` times the median of `ref`. -/
private def slowRuns (xs ref : Array Span) (k : Nat) : Nat :=
  let line := k * (Span.median ref).ns
  (xs.filter (·.ns > line)).size

/-- Whether the slow-run bound `(xs, ref, k, e)` holds, and its numbers. -/
private def outlierHolds (xs ref : Array Span) (k e : Nat) : Bool × String :=
  let (a, b) := (slowRuns xs ref k, slowRuns ref ref k)
  (a ≤ b + e, s!"{a} runs over {k} × the reference's median, {b} of the reference's, slack {e}")

/-- Whether every bound of `m` holds. -/
private def Measured.boundsHold (m : Measured) : Bool :=
  m.bounds.all (fun (_, v, l) => v.ns ≤ l.ns) &&
    m.outliers.all fun (_, xs, ref, k, e) => (outlierHolds xs ref k e).1

/-- Reports `m` through `check`: each bound through `boundCheck` (a slow-run bound named as
`boundCheck` names a failed one), each state as an ordinary check, each with the detail. -/
def Measured.report (check : Check) (m : Measured) : IO Unit := do
  for (n, v, l) in m.bounds do boundCheck check n v l m.detail
  for (n, xs, ref, k, e) in m.outliers do
    let (ok, nums) := outlierHolds xs ref k e
    check (if ok then n else timeBoundWords ++ n) ok s!"{nums}; {m.detail.text}"
  for (n, ok) in m.states do check n ok m.detail.text

/-- `measure`, and again while a bound of the last try failed (a busy moment of the machine), at
most `tries` times in all: the last try, its detail naming the earlier ones'. A state holds only
when it held in every try, so a later try never hides a state that failed. -/
def measureTries (tries : Nat) (measure : IO Measured) : IO Measured := do
  let mut m ← measure
  for _ in [1:tries] do
    if m.boundsHold then break
    let m2 ← measure
    let states := m2.states.mapIdx fun i (n, ok) => (n, ok && (m.states[i]?.map (·.2)).getD true)
    m := { m2 with states, detail := note!"{m2.detail} (an earlier try: {m.detail})" }
  return m

/-- `measure` once, and once more when a bound of the first try failed (`measureTries 2`). -/
def measureTwice (measure : IO Measured) : IO Measured := measureTries 2 measure

/-- The 1-minute load average, from `sysctl` (0 when it cannot be read). -/
def loadAvg : IO Float := do
  try
    let out ← IO.Process.output { cmd := "/usr/sbin/sysctl", args := #["-n", "vm.loadavg"] }
    let toks := (out.stdout.splitOn " ").filter fun t => !t.isEmpty && t != "{" && t != "}"
    match toks.head? with
    | some t =>
      let (i, f) := match t.splitOn "." with | [a, b] => (a, b) | [a] => (a, "") | _ => ("0", "")
      let den := (10 : Float) ^ f.length.toFloat
      return i.toNat!.toFloat + f.toNat!.toFloat / den
    | none => return 0
  catch _ => return 0

/-- The failed checks of timing units that were reported not comparable (the load stayed high). -/
initialize notComparable : IO.Ref Nat ← IO.mkRef 0

/-- The 1-minute load average limit of the timing stage (`IDEIL_TIMING_MAX_LOAD`, default the
number of cores: above it the processes wait for a core, and a measured time measures the wait). -/
def timingMaxLoad : IO Float := do
  match (← IO.getEnv "IDEIL_TIMING_MAX_LOAD").bind String.toNat? with
  | some n => return n.toFloat
  | none =>
    try
      let out ← IO.Process.output { cmd := "/usr/sbin/sysctl", args := #["-n", "hw.ncpu"] }
      return (out.stdout.trimAscii.toString.toNat?.getD 8).toFloat
    catch _ => return 8

/-- `boundCheck` outside the timing stage (a suite without timing units, such as the engine suite,
whose bound is on a round trip between processes): a failure while the 1-minute load average is
above `timingMaxLoad` prints `NOT COMPARABLE: <name> (load <l> > <max>; <detail>)` on stderr and
counts as not comparable instead of failed. With `strict` the bound is `measured < limit`. -/
def loadBoundTime (check : Check) (name : String) (measured limit : Span) (detail : Note := "")
    (strict : Bool := false) : IO Unit := do
  if (if strict then measured.ns < limit.ns else measured.ns ≤ limit.ns) then
    return ← boundCheck check name measured limit detail strict
  let load ← loadAvg
  let maxLoad ← timingMaxLoad
  if load > maxLoad then
    IO.eprintln s!"NOT COMPARABLE: {name} (load {load} > {maxLoad}; measured \
      {measured.usFloatText.text} µs, bound {if strict then "<" else "≤"} \
      {limit.usFloatText.text} µs; {detail.text})"
    notComparable.modify (· + 1)
  else boundCheck check name measured limit detail strict

/-- Whether this process holds the machine-wide timing lock, or measures without it because it
gave up waiting (`withTimingLock` inside either runs its action at once). -/
initialize timingLockHeld : IO.Ref Bool ← IO.mkRef false

/-- The machine-wide timing lock's folder. -/
def timingLockDir : System.FilePath := "/tmp/ideil-timing.lock"

/-- Take the machine-wide timing lock (`/tmp/ideil-timing.lock`, its `owner` file naming `owner`),
trying every half second at most `tries` times; whether it was taken. -/
def acquireTimingLock (owner : String) (tries : Nat) : IO Bool := do
  for _ in [0:tries] do
    if ← (try IO.FS.createDir timingLockDir; pure true catch _ => pure false) then
      IO.FS.writeFile (timingLockDir / "owner") (owner ++ "\n")
      return true
    IO.sleep 500
  return false

/-- Give back a lock folder at `dir` that this process made (its `owner` file in it): the folder is
first renamed to a new name beside it that no other process knows (a rename moves a link itself,
never what it names), and only when what was renamed is a real folder are its `owner` file and then
the folder removed, each by itself (no recursive removal). A link that another process put at `dir`
is renamed back and what it names is never touched. -/
def releaseLockAt (dir : System.FilePath) : IO Unit := do
  let tag := (← IO.getRandomBytes 8).foldl (fun t b => t ++ toString b.toNat) ""
  let aside : System.FilePath := dir.toString ++ s!".released-{tag}"
  try IO.FS.rename dir aside catch _ => return
  let real ← try pure ((← aside.symlinkMetadata).type == .dir) catch _ => pure false
  unless real do
    try IO.FS.rename aside dir catch _ => pure ()
    return
  try IO.FS.removeFile (aside / "owner") catch _ => pure ()
  try IO.FS.removeDir aside catch _ => pure ()

/-- Give the machine-wide timing lock back (`releaseLockAt timingLockDir`). -/
def releaseTimingLock : IO Unit := releaseLockAt timingLockDir

/-- Run `act` under the machine-wide timing lock (`/tmp/ideil-timing.lock`, its `owner` file
naming `owner`), waiting for it up to 20 minutes; inside another `withTimingLock` of this process
(or while it measures without the lock, `timingLockHeld`) it runs at once. The lock is given back
when `act` ends or throws. -/
def withTimingLock {α : Type} (act : IO α) (owner : String) : IO α := do
  if ← timingLockHeld.get then return ← act
  unless ← acquireTimingLock owner 2400 do
    throw (IO.userError "timing lock: still held after 20 minutes")
  timingLockHeld.set true
  try
    act
  finally
    timingLockHeld.set false
    releaseTimingLock

end LeanTests.Support
