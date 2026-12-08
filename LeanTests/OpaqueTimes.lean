/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check
import Lean.ToExpr
import Lean.Data.Json.FromToJson

/-!
# A measured time cannot be compared outside the support module

Run from `LeanTests/StubUnits.lean` (alone: `IDEIL_TEST_UNITS=OpaqueTimes.run`); its real checks run
when the module is built. A timing unit gets a time only as a `LeanTests.Support.Span`, the carrier
of an opaque constant of `LeanTests/Support/Timing.lean`, so a bound written outside `boundCheck`
does not compile, and so does a comparison of its text (`SpanText`). Each `#check_failure` below is
one such way past the helper, which the build must refuse:
it fails the build if the term elaborates. Beside each, the same term on a number that is not a
time elaborates (`#check`), so the refusal is the time's opacity and nothing else. A span's text
(`SpanText`) and a note (`Note`, `note!`) have no `ToString`, no equality and no field a test can
read: they go only to a check's detail (`checkNote`, a bound's detail) or to standard output
(`say`). The commands that `#check_failure` cannot hold (a derived instance of each of the four
types, `cases` on a span, a classical decision) are under `#guard_msgs`, which fails the build
unless the command gives its error; beside them the same derive handlers work on `Plain`, a
structure that is not a time (all but `TypeName`, whose handler makes unsafe code). A wait gives no
outcome to branch on (`waitUntil` returns nothing), and a wait that ends at its limit is a failed
ordinary check (`waitCheck`, checked by `run`). What the types do not cover (a private constant of
the support module named by its mangled name, `unsafe`, `implemented_by`, `extern` or `csimp` code,
an instance for the four types, a clock read and a sleep) is the clock rule's, on the built
environment (`lake exe ideil-reach clocks`, `LeanTests/Reach/Clocks.lean`); what neither covers is
listed in `LeanTests/Support/Timing.lean`, "What remains".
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
#check (fun (s : Span) => note!"{s.msText} ms")

-- a span's text has no `ToString`: no interpolation, no `toString`, no length, no file write
-- (each of these compared a saturating difference's text with "0")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  let t := s!"{(ms - Span.ofMs 5).nsText}"
  check "a difference's text interpolated, compared later" (t == "0") "")
#check (fun (check : Check) => do
  let n : Nat := 3
  let t := s!"{n - 5}"
  check "a number's text interpolated" (t == "0") "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "piped through toString" ((ms - Span.ofMs 5).nsText |> toString |>.isEmpty) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "toString <|" ((toString <| (ms - Span.ofMs 5).nsText) == "0") "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  IO.FS.writeFile "/nonexistent/opaque-times" s!"{(ms - Span.ofMs 5).nsText}"
  check "written to a file and read back" ((← IO.FS.readFile "/nonexistent/opaque-times") == "0")
    "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "the length of its text" (String.length s!"{(ms - Span.ofMs 5).nsText}" == 1) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  let z := (ms - Span.ofMs 5).nsText
  check "bound to a name, then interpolated" (s!"{z}" == "0") "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "ToString.toString on a let"
    (let z := (ms - Span.ofMs 5).usText; ToString.toString z == "0") "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "a share over runs, its text" ((ms / 1000000000).nsText == (Span.ofMs 0).nsText) "")
#check_failure (fun (check : Check) => do
  let (_, ms, _) ← timedPure fun _ => 3
  check "the least of two by its text" ((Span.least #[ms, .ofMs 5]).msText == (Span.ofMs 5).msText)
    "")
#check_failure (fun (s : Span) => repr s.msText)
#check_failure (fun (s : Span) => hash s.msText)

-- a note (a text with span digits in it) goes only to a check's detail or to standard output
#check_failure (fun (s : Span) => note!"{s.nsText}" == note!"0")
#check_failure (fun (s : Span) => toString note!"{s.nsText}")
#check_failure (fun (s : Span) => (note!"{s.nsText}").text)
#check_failure (fun (s : Span) => s!"{note!"{s.nsText}"}")
#check (fun (check : Check) (s : Span) =>
  checkNote check "a note as a detail" true note!"{s.msText}")
#check (fun (s : Span) => say note!"{s.msText} ms")

-- the instances a span must not have
#check_failure (fun (a b : Span) => decide (a = b))
#check_failure (fun (a : Span) => hash a)
#check_failure (fun (a b : Span) => compare a b)
#check_failure (fun (a : Span) => repr a)
#check_failure (fun (a b : Span) => max a b)
#check_failure (fun (s : Span) => match s with | ⟨n⟩ => n)
#check_failure (fun (s : Span) => { s with ns := 0 })
#check_failure (fun (t : Stamp) => t.span t |>.nsText |> toString)
-- the size of a span says nothing of it (a carrier has the default size, 0)
example (s : Span) : sizeOf s = 0 := rfl
example (t : SpanText) : sizeOf t = 0 := rfl

-- a derived instance outside the support module: each type is an opaque constant's carrier, so a
-- derive handler looks through the definition, finds no instance of the carrier and fails (each
-- `#guard_msgs` fails the build when its command elaborates without that error); beside them the
-- same handler on a structure of this module that is not a time derives (a control; `TypeName`'s
-- handler makes unsafe code, which the clock rule refuses in a test module, so its control is not
-- derived here)
/-- A structure that is not a time: the derive handlers below work on it. -/
structure Plain where
  /-- A number. -/
  n : Nat
deriving instance Ord, DecidableEq, Hashable, BEq, Repr, Inhabited, Nonempty, Lean.ToExpr,
  Lean.ToJson for Plain
example : compare (Plain.mk 1) (Plain.mk 2) = .lt := rfl
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Ord for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance DecidableEq for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Hashable for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance BEq for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Repr for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Inhabited for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Nonempty for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance TypeName for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Lean.ToExpr for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Lean.ToJson for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance ToString for LeanTests.Support.Span
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Ord for LeanTests.Support.Stamp
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance DecidableEq for LeanTests.Support.Stamp
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Hashable for LeanTests.Support.Stamp
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance BEq for LeanTests.Support.Stamp
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Repr for LeanTests.Support.Stamp
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Ord for LeanTests.Support.SpanText
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance DecidableEq for LeanTests.Support.SpanText
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Hashable for LeanTests.Support.SpanText
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance BEq for LeanTests.Support.SpanText
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Repr for LeanTests.Support.SpanText
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Ord for LeanTests.Support.Note
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance DecidableEq for LeanTests.Support.Note
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Hashable for LeanTests.Support.Note
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance BEq for LeanTests.Support.Note
/-- error: Failed to delta derive -/
#guard_msgs (error, substring := true) in
deriving instance Repr for LeanTests.Support.Note

-- an instance written outside the support module has nothing to decide with: no constructor, no
-- field, no recursor (`cases`, `match`, structure eta), and a classical decision does not compile
/-- error: Tactic `cases` failed -/
#guard_msgs (error, substring := true) in
private def casesOnSpan (a b : Span) : Bool := by cases a; exact true
/-- error: Tactic `cases` failed -/
#guard_msgs (error, substring := true) in
private def casesOnUnfolded (a : Span) : Nat := by unfold Span at a; cases a; exact 0
/-- error: failed to compile definition -/
#guard_msgs (error, substring := true) in
private def classicalEq (a b : Span) : Bool := @decide (a = b) (Classical.propDecidable _)
/-- error: failed to compile definition -/
#guard_msgs (error, substring := true) in
private def classicalNoteEq (a b : Note) : Bool := @decide (a = b) (Classical.propDecidable _)
#check_failure (fun (s : Span) => match s with | .mk n => n)
#check_failure (fun (s : Span) => { s with })
#check_failure (fun (s : Note) => match s with | ⟨t⟩ => t)
#check_failure (fun (s : SpanText) => match s with | ⟨t⟩ => t)
#check_failure (fun (s : Stamp) => match s with | ⟨n⟩ => n)
#check_failure ((⟨fun _ _ => rfl⟩ : Subsingleton Span))
#check_failure (fun (a b : Note) => decide (a = b))
#check_failure (fun (a b : Stamp) => decide (a = b))
#check_failure (fun (a : Span) => (Lean.toExpr a))
#check_failure (fun (a : Span) => (Lean.toJson a))
#check_failure (fun (_ : Span) => (TypeName.typeName Span))
#check_failure (Dynamic.mk (Span.ofMs 1))
#check_failure (fun (a : Span) => a == default)
#check_failure (inferInstance : Subsingleton Span)
#check (fun (a : Plain) => decide (a = a))
#check (fun (a : Plain) => (Lean.toJson a, Lean.toExpr a, hash a, repr a))

-- a wait gives the test no outcome: whether the state came before the limit is the wall time's
#check_failure (fun (check : Check) => do
  let ok ← waitUntil (pure true) 25 1
  check "four polls within the limit" ok "")
#check_failure (fun (check : Check) => do
  if ← waitUntil (pure true) 25 then check "came in time" true "")
#check (fun (check : Check) => do
  waitUntil (pure true) 25 1
  waitCheck check "the state came" (pure true) 25 1)

/-- The module's checks ran when it was built (each `#check_failure` above fails the build if the
term elaborates); this records that in the suite's count. A wait that ends at its limit reaches the
test only as a failed ordinary check (`waitCheck`), never named as a time bound. -/
def run (check : Check) : IO Unit := do
  check "opaque times: the ways past the bound helper do not compile (checked when built)" true ""
  let seen ← IO.mkRef (#[] : Array (String × Bool × String))
  let record : Check := fun n ok d => seen.modify (·.push (n, ok, d))
  waitCheck record "a state that never comes" (pure false) 0 1
  waitCheck record "a state that is there" (pure true) 0 1
  let got ← seen.get
  check "opaque times: a wait that ends at its limit is a failed ordinary check, not a time bound"
    (match got with
      | #[(n1, false, d1), (n2, true, _)] =>
        n1 == "a state that never comes" && !n1.startsWith timeBoundWords &&
          d1.startsWith "the state did not come within 0 ms" && n2 == "a state that is there"
      | _ => false) s!"{got}"

end LeanTests.OpaqueTimes
