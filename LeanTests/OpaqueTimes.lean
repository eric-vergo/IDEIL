/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check

/-!
# A measured time cannot be compared outside the support module

Run from `LeanTests/StubUnits.lean` (alone: `IDEIL_TEST_UNITS=OpaqueTimes.run`); its real checks run
when the module is built. A timing unit gets a time only as a `LeanTests.Support.Span`, whose value
is private to `LeanTests/Support/Timing.lean`, so a bound written outside `boundCheck` does not
compile, and so does a comparison of its text (`SpanText`). Each `#check_failure` below is one such
way past the helper, which the build must refuse:
it fails the build if the term elaborates. Beside each, the same term on a number that is not a
time elaborates (`#check`), so the refusal is the time's opacity and nothing else. The ways that
read a clock themselves are the static check's (`scripts/retry_rule.py`,
`lean_clocks_outside_support`).
-/

namespace LeanTests.OpaqueTimes

open LeanTests.Support

/-- A product function that takes a number, as a bound through code outside `LeanTests` would. -/
def withinBudget (ms limit : Nat) : Bool := ms ≤ limit

-- a bound as an `if` inside the check's condition
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound as an if" (if ms > Span.ofMs 5 then false else true) "")
#check (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  boundCheck check "the same bound through the helper" ms (.ofMs 5)
  let n : Nat := 3
  check "a number as an if" (if n > 5 then false else true) "")

-- `Nat.ble` and `Nat.blt` on the measured value
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound by Nat.ble" (Nat.ble ms 5) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound by Nat.blt" (Nat.blt ms 5) "")
#check (fun (check : Check) => check "a number by Nat.ble" (Nat.ble 3 5) "")

-- `==` and a subtraction on the measured value
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound by subtraction" (ms - 5 == 0) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound by equality" (ms == Span.ofMs 3) "")

-- `check` passed on under another name
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  let expect := check
  expect "a bound through an alias" (ms < Span.ofMs 5) "")
#check (fun (check : Check) => do
  let expect := check
  expect "a number through an alias" ((3 : Nat) < 5) "")

-- a bound through a function outside the support module
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a bound through a product function" (withinBudget ms 5) "")
#check (fun (check : Check) => check "a number through it" (withinBudget 3 5) "")

-- the time read out of the span or the stamp
#check_failure (fun (s : Span) => s.ns)
#check_failure (fun (s : Span) => s.1)
#check_failure (fun (t : Stamp) => t.ns)
#check_failure (Span.mk 3)

-- a bound kept in a mutable flag set in a branch on a later line
#check_failure (fun (check : Check) => do
  let mut ok := true
  let (_, ms, _) ← timedPure fun _ => 3
  if ms > Span.ofMs 5 then
    ok := false
  check "a verdict set in a branch" ok "")

-- `countPair` given a bound of a measured value
#check_failure (fun (r : IO.Ref (Nat × Nat)) => do
  let (_, ms, _) ← timedPure fun _ => 3
  countPair r "bound by countPair" (ms ≤ Span.ofMs 5) (fun _ => "x"))

-- a measured time's text: no number behind it, no equality, no order (`SpanText`)
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "the text parsed" (ms.nsText.toNat! < 5000000) "")
#check (fun (check : Check) => check "a number's text parsed" ("3".toNat! < 5000000) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a saturating difference's text" ((ms - Span.ofMs 5).nsText == (Span.ofMs 0).nsText) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  let five := Span.ofMs 5
  check "the largest of two by its text" ((Span.largest #[ms, five]).msText == five.msText) "")
#check_failure (fun (a b : SpanText) => a == b)
#check_failure (fun (a : SpanText) => a.text)
-- a span shows only through its text forms, never through `toString` of the span itself
#check_failure (fun (s : Span) => toString s)
#check (fun (s : Span) => s!"{s.msText} ms")

/-- The module's checks ran when it was built (each `#check_failure` above fails the build if the
term elaborates); this records that in the suite's count. -/
def run (check : Check) : IO Unit :=
  check "opaque times: the ways past the bound helper do not compile (checked when built)" true ""

end LeanTests.OpaqueTimes
