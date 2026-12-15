/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.GoalTiming

/-!
# Goals while the file is checked

The engine bridge's goals requests while the engine elaborates the file (`EngineBridge.poll`,
`pollGoals`, `goalsReached`), on a stand-in engine that reports its progress line by line, as the
supervised worker and Lean's server do:

1. **A position not reached yet** waits: no request, and the infoview shows
   `EngineBridge.waitingGoalsNote` in place of the goals, once (not the old goals marked
   `(updating…)`).
2. **Reached**: once the progress passes the position's line the goals are asked for and shown,
   while the engine still checks the rest of the file.
3. **A move to a line below the progress** waits again (the note once) and is asked for when the
   progress passes it.
4. **Idle**: the position asked for while checking is asked for once more when the engine is idle.
5. **One request in flight** throughout, also when the progress passes many positions at once.
6. **Not the current text** (an unsent edit): nothing is asked even at a reached line, and the
   goals stay, marked `(updating…)`, since the check's progress on the new text is not known.
-/

namespace LeanTests.GoalsWhileChecking

open Ideil.Core Ideil.UI Ideil.UI.EngineBridge LeanTests.GoalTiming
open LeanTests.Support (Check)

/-- The stand-in engine's status: elaborating and at which (0-based) line. -/
structure Progress where
  /-- Elaborating. -/
  busy : IO.Ref Bool
  /-- The line being elaborated. -/
  line : IO.Ref (Option Nat)

/-- The stub engine of `GoalTiming` (goals `⊢ line <n>`) with its status read from `pr`. It opened
the file, so the run it states finished is fresh (`EngineStatus.fresh`), as an IDEiL engine states
it after an open: the re-check that the first finished run asks for runs on it, with no restart. -/
def progressEngine (st : Stub) (pr : Progress) : Ideil.Engine.Engine :=
  { stubEngine st with
    status := do
      let b ← pr.busy.get
      return { busy := b, progressLine := ← pr.line.get, lastError := none, label := "stub",
               finished := if b then none else some 0, fresh := !b } }

/-- A bridge of `kind` on `GoalTiming.path` with the progress engine, after its first poll. -/
def progressBridge (st : Stub) (pr : Progress) (kind : EngineKind := .supervised) : IO Bridge := do
  let br ← EngineBridge.new { kind } path
  br.sh.engine.set (some (progressEngine st pr))
  br.loc.modify fun l => { l with noEngine := false, autoShow? := some false }
  return br

/-- One tab of 400 lines with the infoview shown, the cursor on line `l`. -/
def stateOn (l : Nat) : State :=
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines ((Array.range 400).map fun i => s!"-- {i}"), doc := { path } } :
      EditorDoc).withLang
  let s := State.ofDoc d 160 40
  let s := { s with prefs := { s.prefs with infoview := true } }
  s.setBuf (s.buf.setCursor ⟨l, 0⟩)

/-- What one step saw: the lines asked for so far, whether goals were shown (their line), whether
the infoview was marked waiting. -/
structure Seen where
  /-- The line of the goals shown, if any. -/
  shown : Option Nat := none
  /-- The infoview marked `(updating…)`. -/
  marked : Bool := false
  /-- The infoview shown `waitingGoalsNote` in place of the goals. -/
  waiting : Bool := false
deriving Repr

/-- What the updates `us` show. -/
def seenOf (us : Array EngineUpdate) : Seen :=
  let isNote (u : EngineUpdate) := u.goals.any (·.1.note? == some waitingGoalsNote)
  { shown := us.findSome? fun u => if isNote u then none else u.goals.map (·.2.line),
    marked := us.any (·.infoStale == some true), waiting := us.any isNote }

/-- An engine poll (`poll`) then two ticks (`pollGoals`), with the cursor on `l`, on the monotonic
clock `poll` reads, after a rest longer than `goalsRestMs` (a move is then asked for at once); the
answer of a request is waited for (the stub answers at once), so the next tick shows it. -/
def step (br : Bridge) (l : Nat) : IO Seen := do
  IO.sleep (goalsRestMs + 20).toUInt32
  let s := stateOn l
  let a ← poll br s
  settle br
  let b ← pollGoals br s
  settle br
  let c ← pollGoals br s
  return seenOf (a ++ b ++ c)

/-- The checks (see the module docstring) on a bridge of `kind` (the supervised worker's and the
external server's take the same steps). -/
def run (check : Check) (kind : EngineKind := .supervised) : IO Unit := do
  let st ← Stub.new
  let pr : Progress := { busy := ← IO.mkRef true, line := ← IO.mkRef (some 2) }
  let br ← progressBridge st pr kind
  -- 1. the cursor on line 5, the engine at line 2
  let s1 ← step br 5
  let s1b ← step br 5
  check "goals while checking: a position below the progress is not asked for"
    ((← st.asked.get).isEmpty) s!"{← st.asked.get}"
  check "goals while checking: the infoview says it waits for Lean, once, instead of old goals"
    (s1.waiting && !s1b.waiting && !s1.marked && s1.shown.isNone) s!"{repr s1} {repr s1b}"
  -- 2. the progress passes line 5 (now at 6): asked and shown while the engine is still busy
  pr.line.set (some 6)
  let s2 ← step br 5
  check "goals while checking: once the progress passes the line, its goals are asked for and \
    shown while the rest is checked"
    ((← st.asked.get).toList == [5] && s2.shown == some 5 && (← pr.busy.get)) s!"{repr s2}"
  pr.line.set (some 200)
  let s2b ← step br 5
  check "goals while checking: the progress moving on asks nothing more for the same position"
    ((← st.asked.get).toList == [5] && s2b.shown.isNone && !s2b.marked) s!"{repr s2b}"
  -- 3. a move to line 300, below the progress at 200: waits, marked once; asked once passed
  let s3 ← step br 300
  let s3b ← step br 300
  check "goals while checking: a move below the progress waits for Lean, said once"
    ((← st.asked.get).toList == [5] && s3.waiting && !s3b.waiting) s!"{repr s3} {repr s3b}"
  pr.line.set (some 301)
  let s3c ← step br 300
  check "goals while checking: and is asked for and shown when the progress passes it"
    ((← st.asked.get).toList == [5, 300] && s3c.shown == some 300) s!"{repr s3c}"
  -- 4. idle: the position asked for while checking is asked for once more
  pr.busy.set false
  pr.line.set none
  let s4 ← step br 300
  let s4b ← step br 300
  check "goals while checking: once idle, the position asked for while checking is asked again, \
    once" ((← st.asked.get).toList == [5, 300, 300] && s4.shown == some 300 && s4b.shown.isNone)
    s!"{← st.asked.get} {repr s4}"
  -- 5. one request in flight
  check "goals while checking: never two requests in flight" ((← st.maxInFlight.get) == 1)
    s!"{← st.maxInFlight.get}"
  -- 6. an unsent edit: nothing asked at a reached line
  pr.busy.set true
  pr.line.set (some 350)
  br.loc.modify fun l => { l with pending := true, lastEditMs := 1000000000000 }
  let s6 ← step br 10
  check "goals while checking: with an edit the engine does not hold yet, nothing is asked"
    ((← st.asked.get).toList == [5, 300, 300] && s6.shown.isNone) s!"{← st.asked.get}"
  check "goals while checking: and the goals stay, marked updating, not replaced by the note"
    (s6.marked && !s6.waiting) s!"{repr s6}"

/-- 7. An engine that appears between two polls (its creation was the op in flight): nothing is
asked before a poll has read its status (a request then went out before the file was checked, and
the engine's answer after its goal timeout was "no goals", never asked again). -/
def startChecks (check : Check) : IO Unit := do
  let st ← Stub.new
  let pr : Progress := { busy := ← IO.mkRef false, line := ← IO.mkRef none }
  let br ← EngineBridge.new { kind := .supervised } path
  br.loc.modify fun l => { l with noEngine := false, autoShow? := some false }
  -- a poll while the engine is being created (no engine yet: the op that creates it is in flight)
  br.sh.opBusy.set true
  discard <| poll br (stateOn 5)
  -- the engine is there now (the op ended); ticks before the next poll ask nothing
  br.sh.engine.set (some (progressEngine st pr))
  br.sh.opBusy.set false
  IO.sleep (goalsRestMs + 20).toUInt32
  discard <| pollGoals br (stateOn 5)
  settle br
  check "goals while checking: an engine that appeared since the last poll is not asked before a \
    poll read its status" ((← st.asked.get).isEmpty) s!"{← st.asked.get}"
  -- the poll reads it idle: asked
  discard <| poll br (stateOn 5)
  settle br
  check "goals while checking: and is asked once a poll read it idle"
    ((← st.asked.get).toList == [5]) s!"{← st.asked.get}"

/-- Runs the checks of this module: steps 1-6 for the supervised and the external engine. -/
def runAll (check : Check) : IO Unit := do
  run check
  run (fun n ok d => check s!"{n} (external engine)" ok d) .external
  startChecks check

end LeanTests.GoalsWhileChecking
