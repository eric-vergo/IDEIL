/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Timing

/-!
# The units of a test main: shards and the timing stage

A test main whose body is written `units% do …` (the stub suite's `main` in `LeanTests/Gui.lean`)
treats every top-level line of the form `f … ck …` or `f … r …` (a test module's checks called
with the check callback `ck` or the result counter `r`) as a *unit*, numbered in the order of the
lines; every other line (the set-up, the totals) runs as written. A new test module's line is a
unit without anyone listing it. What runs is picked by the environment:

* nothing set: every unit, in order (`lake exe ideil-gui-test`).
* `IDEIL_TEST_SHARD=k/n` (`1 ≤ k ≤ n`): the units numbered `i` with `i % n = k - 1`, except the
  timing units: the shards of `scripts/qa.sh`, which together run every other unit once.
* `IDEIL_TEST_SHARD=timing`: the timing units alone, one after the other, each under the
  machine-wide timing lock (`withTimingLock`). A timing unit is one whose function's last name
  component contains `timing` (`V1Pixel.timing`, `ThDesigner.runTiming`): its checks bound a
  measured time. When one of its checks fails while the 1-minute load average is above
  `IDEIL_TIMING_MAX_LOAD` (default 33) the unit runs once more; when it then still fails above that
  load, each failed check prints `NOT COMPARABLE: <name> (load <l>)` on stderr and counts as not
  comparable instead of failed (`notComparable`); a failure at or below that load is a failure.
* `IDEIL_TEST_UNITS=a,b,…`: the units whose function is named `a`, `b`, … (the whole name or its
  last two components, `V1Pixel.timing`), timing units included, without the lock.

`IDEIL_TEST_UNIT_TIMES` (any value) prints one line per unit run on stdout:
`unit <TAB> <number> <TAB> <name> <TAB> <milliseconds> <TAB> <checks>`.
-/

namespace LeanTests.Support

/-- The checks counted so far by `count` and `countPair` (a unit's check count is the difference). -/
initialize checksSeen : IO.Ref Nat ← IO.mkRef 0

/-- The failed checks of timing units that were reported not comparable (the load stayed high). -/
initialize notComparable : IO.Ref Nat ← IO.mkRef 0

/-- One check held back while a timing unit runs: its name, whether it held, and what counting it
does (`count`'s ordinary work). -/
structure Held where
  /-- The check's name. -/
  name : String
  /-- Whether it held. -/
  ok : Bool
  /-- Count it as `count` would have. -/
  replay : IO Unit

/-- While a timing unit runs in the timing stage: the checks it made so far, held back. -/
initialize holding : IO.Ref (Option (Array Held)) ← IO.mkRef none

/-- Whether a function name is a timing unit's: its last component contains `timing`. -/
def isTimingUnit (name : String) : Bool :=
  let last := ((name.splitOn ".").getLast?.getD name).toLower
  (last.splitOn "timing").length > 1

/-- What the environment picks: a shard `(k, n)` (`k` from 0), the timing stage, a list of names,
or everything. -/
inductive UnitPick where
  /-- Every unit (nothing set). -/
  | all
  /-- Shard `k` of `n` (`k` from 0): the untimed units numbered `k` modulo `n`. -/
  | shard (k n : Nat)
  /-- The timing units alone, under the timing lock. -/
  | timing
  /-- The units with these names. -/
  | names (ns : List String)
  deriving Repr, BEq

/-- `IDEIL_TEST_SHARD` and `IDEIL_TEST_UNITS` read; a malformed shard is an error (a gate must not
run nothing and pass). -/
def unitPick : IO UnitPick := do
  if let some s ← IO.getEnv "IDEIL_TEST_SHARD" then
    if s == "timing" then return .timing
    match s.splitOn "/" with
    | [a, b] =>
      match a.toNat?, b.toNat? with
      | some k, some n => if 1 ≤ k && k ≤ n then return .shard (k - 1) n
      | _, _ => pure ()
    | _ => pure ()
    throw (IO.userError s!"IDEIL_TEST_SHARD={s}: want k/n with 1 ≤ k ≤ n, or timing")
  if let some s ← IO.getEnv "IDEIL_TEST_UNITS" then
    return .names ((s.splitOn ",").filter (!·.isEmpty))
  return .all

/-- Whether unit `i` named `name` runs under `p`. -/
def UnitPick.runs (p : UnitPick) (name : String) (i : Nat) : Bool :=
  match p with
  | .all => true
  | .shard k n => !isTimingUnit name && i % n == k
  | .timing => isTimingUnit name
  | .names ns =>
    let parts := name.splitOn "."
    let short := ".".intercalate (parts.drop (parts.length - 2))
    ns.contains name || ns.contains short

/-- The 1-minute load average limit of the timing stage (`IDEIL_TIMING_MAX_LOAD`, default 33). -/
def timingMaxLoad : IO Float := do
  match (← IO.getEnv "IDEIL_TIMING_MAX_LOAD").bind String.toNat? with
  | some n => return n.toFloat
  | none => return 33

/-- Run `act` holding its checks back; the held checks. When `act` throws, the checks it made are
counted as they are and the error goes on. -/
def holdChecks (act : IO Unit) : IO (Array Held) := do
  holding.set (some #[])
  let res ← act.toBaseIO
  let hs := (← holding.get).getD #[]
  holding.set none
  match res with
  | .ok () => return hs
  | .error e =>
    for h in hs do h.replay
    throw e

/-- A timing unit in the timing stage: under the timing lock, once more when a check failed above
the load limit, then its checks counted, or the failed ones reported not comparable. -/
def runTimingUnit (name : String) (act : IO Unit) : IO Unit := do
  let maxLoad ← timingMaxLoad
  let attempt : IO (Array Held × Float) := withTimingLock (owner := s!"timing unit {name}") do
    let hs ← holdChecks act
    return (hs, ← loadAvg)
  let first ← attempt
  let bad (r : Array Held × Float) := r.1.any (!·.ok) && r.2 > maxLoad
  let (hs, load) ← if bad first then attempt else pure first
  for h in hs do
    if h.ok || load ≤ maxLoad then h.replay
    else
      IO.eprintln s!"NOT COMPARABLE: {h.name} (load {load} > {maxLoad})"
      notComparable.modify (· + 1)

/-- Run test unit `i` (its function's name `name`) when the environment picks it
(`IDEIL_TEST_SHARD`, `IDEIL_TEST_UNITS`), with its time when `IDEIL_TEST_UNIT_TIMES` is set. -/
def testUnit (name : String) (i : Nat) (act : IO Unit) : IO Unit := do
  let p ← unitPick
  if !p.runs name i then return
  let c0 ← checksSeen.get
  let t0 ← IO.monoMsNow
  if p == .timing then runTimingUnit name act else act
  if (← IO.getEnv "IDEIL_TEST_UNIT_TIMES").isSome then
    IO.println s!"unit\t{i}\t{name}\t{(← IO.monoMsNow) - t0}\t{(← checksSeen.get) - c0}"

/-- `, <n> not comparable` when timing checks were reported not comparable, else `""` (for a test
main's totals line). -/
def notComparableNote : IO String := do
  let n ← notComparable.get
  return if n == 0 then "" else s!", {n} not comparable"

/-- `units% do …`: a `do` block whose top-level lines `f … ck …` / `f … r …` are test units
(`testUnit`), numbered in order; the module docstring says what runs. -/
syntax (name := unitsDo) "units% " "do " doSeq : term

/-- Whether a `do` element is a unit's line: `f a₁ … aₙ` with `f` a name and some `aᵢ` the
identifier `ck` or `r`; the name of `f`. -/
def unitLine? (e : Lean.Syntax) : Option Lean.Name :=
  if e.getKind != `Lean.Parser.Term.doExpr then none else
  let t := e[0]
  if t.getKind != `Lean.Parser.Term.app || !t[0].isIdent then none else
  if t[1].getArgs.any fun a => a.isIdent && (a.getId == `ck || a.getId == `r) then
    some t[0].getId
  else none

macro_rules
  | `(units% do $seq) => do
    let s := seq.raw
    let itemsIx := if s.getKind == `Lean.Parser.Term.doSeqBracketed then 1 else 0
    let mut items := s[itemsIx].getArgs
    let mut n := 0
    for j in [0:items.size] do
      let item := items[j]!
      if let some f := unitLine? item[0] then
        let t : Lean.TSyntax `term := ⟨item[0][0]⟩
        let e ← `(doElem| LeanTests.Support.testUnit $(Lean.Syntax.mkStrLit f.toString)
          $(Lean.Syntax.mkNumLit (toString n)) $t)
        items := items.set! j (item.setArg 0 e)
        n := n + 1
    let seq' : Lean.TSyntax `Lean.Parser.Term.doSeq := ⟨s.setArg itemsIx (s[itemsIx].setArgs items)⟩
    `(do $seq')

end LeanTests.Support
