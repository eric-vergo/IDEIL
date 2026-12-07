/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Embedded
import Ideil.Engine.Supervised
import Ideil.Engine.Worker
import LeanTests.Support.Check
import LeanTests.Support.Permits

/-!
# Goals while the rest of the file is checked

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`; `--goals-slow-tail` alone). A file
whose first lines hold a finished tactic proof and whose tail is slow to check (a command at line
200 that sleeps): while the engine is still checking line 200, its status reports it busy with its
progress there, and the goals at line 5 (inside the proof) are answered at once, as Lean's server
answers them for VS Code's infoview. Both engines the bridge asks: the embedded one and the
supervised worker (the default).
-/

namespace LeanTests.GoalsSlowTail

open LeanTests.Support (Check)
open Ideil.Engine

/-- How long the tail sleeps (ms). -/
def sleepMs : Nat := 8000

/-- The test file: a tactic proof on lines 1–6 (0-based 0–5), blank lines, and at line 201
(0-based 200) a command that sleeps `sleepMs`. -/
def text : String :=
  "theorem t (p q : Prop) (hp : p) (hq : q) : p ∧ q := by\n" ++
  "  constructor\n" ++
  "  · exact hp\n" ++
  "  · -- the goal here: q\n" ++
  "    exact hq\n" ++
  "\n" ++
  String.join (List.replicate 194 "\n") ++
  s!"#eval IO.sleep {sleepMs}\n" ++
  "theorem u : True := trivial\n"

/-- Opens the file on `eng`, waits until the engine reports its progress at line 200, then asks
for the goals at line 5 (0-based 4, inside `exact hq`): what the status said then, the goals, and
how long the answer took. -/
def probe (eng : Engine) (path : System.FilePath) :
    IO (Bool × Option Nat × Option String × LeanTests.Support.Span) := do
  eng.openDoc path text
  -- the engine reaches the sleeping command (its progress line), at most 60 s
  discard <| LeanTests.Support.waitUntil (do
    let st ← eng.status
    return st.busy && st.progressLine.any (· ≥ 200)) 60000 20
  let st ← eng.status
  let (g, took) ← LeanTests.Support.timeOf (eng.goalsStructuredAt ⟨4, 4⟩ 80)
  let after ← eng.status
  let shown := g.map fun g =>
    " | ".intercalate (g.goals.toList.map fun x => x.goalPrefix ++ x.type)
  return (after.busy && after.progressLine.any (· ≥ 200), st.progressLine, shown, took)

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  let emb ← Embedded.create (← LeanTests.Support.permit .engine) 60000
  let (busy, prog, goals, took) ← probe emb "/tmp/ideil-goals-slow-tail.lean"
  LeanTests.Support.say note!"goals while checking (embedded): busy {busy}, progress {prog}, \
    {took.msText} ms, {goals}"
  check "goals while checking (embedded): the goals at line 5 arrive while line 200 is checked"
    (busy && (goals.any fun g => (g.splitOn "⊢ q").length > 1))
    s!"busy {busy}, progress {prog}, {goals}"
  LeanTests.Support.loadBoundTime check
    "goals while checking (embedded): the answer within half the sleep of line 200" took
    (.ofMs (sleepMs / 2)) (strict := true)
  emb.shutdown
  let exe? ← try some <$> Supervised.findWorker catch _ => pure none
  let some exe := exe? | check "goals while checking: ideil-engine worker found" false ""; return
  let sup ← Supervised.create exe ({} : Worker.Args).toList 60000
    (gate := LeanTests.Support.permit .engine)
  let (busy, prog, goals, took) ← probe sup "/tmp/ideil-goals-slow-tail-sup.lean"
  LeanTests.Support.say note!"goals while checking (supervised): busy {busy}, progress {prog}, \
    {took.msText} ms, {goals}"
  check "goals while checking (supervised worker): the goals at line 5 arrive while line 200 is \
    checked" (busy && (goals.any fun g => (g.splitOn "⊢ q").length > 1))
    s!"busy {busy}, progress {prog}, {goals}"
  LeanTests.Support.loadBoundTime check
    "goals while checking (supervised worker): the answer within half the sleep of line 200" took
    (.ofMs (sleepMs / 2)) (strict := true)
  sup.shutdown

end LeanTests.GoalsSlowTail
