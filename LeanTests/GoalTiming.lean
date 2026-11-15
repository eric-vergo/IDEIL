/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge
import LeanTests.Support.Check

/-!
# When the infoview asks for the goals

The engine bridge's goals requests after cursor moves (`EngineBridge.pollGoals`, `GoalsPace`), on
a stub engine and a clock the test sets, so every time below is exact:

1. **The pace** (pure): a move from rest is due at once, a move within `goalsRestMs` of the
   previous one only once the cursor has rested for `goalsRestMs`.
2. **One move**: the request goes out in the tick of the move, and its answer is shown in the
   first tick after it came (no wait for the engine poll).
3. **A burst of moves** (five, 10 ms apart): the first position is asked for at once, the last
   one `goalsRestMs` after the last move, and none in between.
4. **A held key** (thirty moves, 33 ms apart, an engine that takes 80 ms): never two requests in
   flight; the answer for a position the cursor left is not shown; the next request is for the
   position the cursor rests at, `goalsRestMs` after it stopped.
5. **A burst while a request is in flight** (an engine that takes 200 ms): the position the
   cursor rests at replaces the ones it passed, and is asked for as soon as the flight ends.
6. **The shared loop**: `afterTick` runs the goals step on a tick without an engine poll; an answer
   that changes the infoview's goals marks the next frame as an answer's (`Shell.answerFrame`:
   drawn at once, not paced as background work), one that changes nothing does not.
7. **The wake**: an answer whose goals differ from the last one ends the frame loop's idle wait
   (`answerWake`) once; an answer with the same goals does not.
-/

namespace LeanTests.GoalTiming

open Ideil.Core Ideil.UI Ideil.UI.EngineBridge
open LeanTests.Support (Check)

/-- What the stub engine has seen: the positions asked for, the requests in flight now and at
most, and whether the one in flight may answer. -/
structure Stub where
  /-- The lines asked for, in order. -/
  asked : IO.Ref (Array Nat)
  /-- Requests in flight now. -/
  inFlight : IO.Ref Nat
  /-- The most requests in flight at once. -/
  maxInFlight : IO.Ref Nat
  /-- `true`: answer at once; `false`: wait for `release`. -/
  auto : IO.Ref Bool
  /-- Set by the test to let the request in flight answer. -/
  release : IO.Ref Bool

/-- A fresh stub, answering at once. -/
def Stub.new : IO Stub := do
  return { asked := ← IO.mkRef #[], inFlight := ← IO.mkRef 0, maxInFlight := ← IO.mkRef 0,
           auto := ← IO.mkRef true, release := ← IO.mkRef false }

/-- An engine whose goals at a position are `⊢ line <n>`, recorded by `st`; idle, no errors. -/
def stubEngine (st : Stub) : Ideil.Engine.Engine where
  openDoc _ _ := pure ()
  update _ _ := pure ()
  status := pure { busy := false, progressLine := none, lastError := none, label := "stub",
                   finished := some 0 }
  diagnostics := pure #[]
  goalsAt p := do
    st.asked.modify (·.push p.line)
    let n ← st.inFlight.modifyGet fun n => (n + 1, n + 1)
    st.maxInFlight.modify (max n)
    -- a slow engine: until the test lets it answer (5 s at most)
    for _ in [0:5000] do
      if (← st.auto.get) || (← st.release.get) then break
      IO.sleep 1
    st.release.set false
    st.inFlight.modify (· - 1)
    return some { goals := #[s!"⊢ line {p.line}"] }
  waitIdle _ := pure true
  restart := pure ()
  shutdown := pure ()

/-- The test file's path. -/
def path : System.FilePath := "/w/goals.lean"

/-- A bridge following `path` with the stub engine `st`, idle (as after a finished check). -/
def bridge (st : Stub) : IO Bridge := do
  let br ← EngineBridge.new { kind := .supervised } path
  br.sh.engine.set (some (stubEngine st))
  br.loc.modify fun l =>
    { l with noEngine := false, wasBusy := false, elaborating := false, autoShow? := some false }
  return br

/-- One Lean tab of 100 lines on `path` with the infoview shown, the cursor on line `l`. -/
def stateAt (l : Nat) : State :=
  let d : EditorDoc :=
    ({ buf := Buffer.ofLines ((Array.range 100).map fun i => s!"-- {i}"), doc := { path } } :
      EditorDoc).withLang
  let s := State.ofDoc d 160 40
  let s := { s with prefs := { s.prefs with infoview := true } }
  s.setBuf (s.buf.setCursor ⟨l, 0⟩)

/-- Waits (real time, 5 s at most) until no goals request is in flight. -/
def settle (br : Bridge) : IO Unit := do
  for _ in [0:5000] do
    if !(← br.sh.goalsBusy.get) then return
    IO.sleep 1

/-- A run of ticks on the test's clock: the requests sent (tick time, line) and the goals shown
(tick time, line). -/
structure Log where
  /-- Requests: (clock ms, line). -/
  sent : Array (Nat × Nat) := #[]
  /-- Goals shown: (clock ms, line of the position). -/
  shown : Array (Nat × Nat) := #[]
deriving Repr

/-- One tick at `t` with the cursor on line `l`: `pollGoals`, and what it sent and showed; with
an engine that answers at once, the answer is waited for (real time), so it is there for the
next tick. -/
def tick (br : Bridge) (st : Stub) (log : Log) (t l : Nat) : IO Log := do
  let before := (← br.loc.get).goalsReq
  let us ← pollGoals br (stateAt l) (now? := some t)
  let loc ← br.loc.get
  let log := if loc.goalsReq != before then
      { log with sent := log.sent.push (t, (loc.goalsKey.map (·.1.line)).getD 0) } else log
  let log := us.foldl (fun g u => match u.goals with
    | some (_, p) => { g with shown := g.shown.push (t, p.line) }
    | none => g) log
  if ← st.auto.get then settle br
  return log

/-- Ticks every `step` ms from `t0` to `t1` (inclusive), the cursor on the line `lineAt t` says;
`releaseAt t` says whether a slow engine's request in flight may answer at `t` (the tick after
the release waits for it, real time). -/
def ticks (br : Bridge) (st : Stub) (log : Log) (t0 t1 step : Nat) (lineAt : Nat → Nat)
    (releaseAt : Nat → Bool := fun _ => false) : IO Log := do
  let mut log := log
  let mut t := t0
  while t ≤ t1 do
    if releaseAt t && (← br.sh.goalsBusy.get) then
      st.release.set true
      settle br
    log ← tick br st log t (lineAt t)
    t := t + step
  return log

/-- 1. The pace's rule on its own. -/
def paceChecks (check : Check) : IO Unit := do
  let k (l : Nat) : Pos × Nat × Nat := (⟨l, 0⟩, 0, 80)
  let p := ({} : GoalsPace).observe (k 1) 1000
  check "goals pace: the first position is due at once" (p.due 1000) ""
  let p := p.observe (k 2) 1100
  check "goals pace: a move after a rest of 100 ms is due at once" (p.fromRest && p.due 1100) ""
  let q := p.observe (k 3) 1120
  check "goals pace: a move 20 ms after the previous one waits for the rest time"
    (!q.fromRest && !q.due 1120 && !q.due (1120 + goalsRestMs - 1) && q.due (1120 + goalsRestMs))
    s!"{repr q}"
  check "goals pace: looking at the same key again changes nothing"
    ((q.observe (k 3) 1500).movedAt == 1120) ""
  check "goals pace: VS Code's infoview rest time (lean4.infoview.debounceTime, 50 ms)"
    (goalsRestMs == 50) ""

/-- 2-5. Moves on the stub engine. -/
def moveChecks (check : Check) : IO Unit := do
  -- 2. one move from rest
  let st ← Stub.new
  let br ← bridge st
  let log ← ticks br st {} 0 20 5 fun _ => 10
  let log ← ticks br st log 1000 1040 5 fun _ => 11
  check "goals: a move from rest is asked for in the tick of the move"
    (log.sent.toList == [(0, 10), (1000, 11)]) s!"{repr log}"
  check "goals: its answer is shown in the first tick after it came"
    (log.shown.toList == [(5, 10), (1005, 11)]) s!"{repr log}"
  -- 3. a burst: five moves 10 ms apart, then rest
  let st ← Stub.new
  let br ← bridge st
  let log ← ticks br st {} 0 20 5 fun _ => 10
  let line (t : Nat) := if t < 2000 then 10 else 12 + min 4 ((t - 2000) / 10)
  let log ← ticks br st { log with sent := #[], shown := #[] } 2000 2200 5 line
  let last := 2040 + goalsRestMs
  check "goals: a burst of moves asks for its first and its last position only"
    (log.sent.toList == [(2000, 12), (last, 16)]) s!"{repr log}"
  check "goals: the last position of a burst is shown once the cursor rested"
    (log.shown.back? == some (last + 5, 16) && (← st.asked.get).toList == [10, 12, 16])
    s!"{repr log} asked {← st.asked.get}"
  -- 4. a held key: thirty moves 33 ms apart, an engine that takes 80 ms
  let st ← Stub.new
  let br ← bridge st
  discard <| ticks br st {} 0 20 5 fun _ => 10
  st.auto.set false
  let held (t : Nat) := if t < 3000 then 10 else 20 + min 29 ((t - 3000) / 33)
  let stop := 3000 + 29 * 33
  -- the engine answers 80 ms after each request went out
  let sentAt ← IO.mkRef 0
  let mut hl : Log := {}
  let mut t := 3000
  while t ≤ stop + 400 do
    if (← br.sh.goalsBusy.get) && t ≥ (← sentAt.get) + 80 then
      st.release.set true
      settle br
    let n := hl.sent.size
    hl ← tick br st hl t (held t)
    if hl.sent.size > n then sentAt.set t
    t := t + 5
  -- the cursor is first seen on its last line in the first tick at or after `stop`
  let seen := (stop + 4) / 5 * 5
  check "goals: a held key never has two requests in flight" ((← st.maxInFlight.get) == 1)
    s!"{← st.maxInFlight.get}"
  check "goals: a held key asks for its first position, then the one it rests at"
    (hl.sent.toList == [(3000, 20), (seen + goalsRestMs, 49)]) s!"{repr hl}"
  check "goals: a held key's passed positions are never shown"
    (hl.shown.all (·.2 == 49) && hl.shown.size == 1) s!"{repr hl}"
  -- 5. a burst while a request is in flight (200 ms): the newest position replaces the others
  let st ← Stub.new
  let br ← bridge st
  let log ← ticks br st {} 0 20 5 fun _ => 10
  st.auto.set false
  let line (t : Nat) :=
    if t < 5000 then 10 else if t < 5010 then 60 else if t < 5020 then 61 else 62
  let log ← ticks br st { log with sent := #[], shown := #[] } 5000 5400 5 line
    (releaseAt := fun t => t == 5200 || t == 5300)
  check "goals: a burst while a request is in flight asks for the resting position once it ends"
    (log.sent.toList == [(5000, 60), (5200, 62)] && (← st.maxInFlight.get) == 1) s!"{repr log}"
  check "goals: and shows only that position's goals" (log.shown.toList == [(5300, 62)])
    s!"{repr log}"

/-- 6. The shared loop's tick runs the goals step without an engine poll. -/
def loopChecks (check : Check) : IO Unit := do
  let st ← Stub.new
  let br ← bridge st
  let now ← IO.monoMsNow
  let s := stateAt 33
  -- the engine poll is not due (polled just now), the disk was compared just now
  let sh : Shell := { st := s, lastPoll := now, diskCheckFor := (s.active, s.doc.path.toString),
                      diskCheckAt := now }
  let _ ← afterTick (EngineBridge.hooks br) {} sh (pollMs := 100)
  settle br
  check "goals: the shared loop asks for the goals on a tick without an engine poll"
    ((← st.asked.get).toList == [33]) s!"{← st.asked.get}"
  -- the answer: shown on the next tick, the frame an answer's; the same goals again: not
  let sh1 ← afterTick (EngineBridge.hooks br) {} sh (pollMs := 100)
  check "goals: an answer that changes the infoview's goals marks the frame as an answer's"
    (sh1.answerFrame && sh1.st.cur.info.goals.goals.size == 1) s!"{sh1.answerFrame}"
  let sh2 ← afterTick (EngineBridge.hooks br) {} { sh1 with answerFrame := false } (pollMs := 100)
  check "goals: a tick that shows nothing new leaves the frame unmarked" (!sh2.answerFrame) ""

/-- An engine whose goals are `⊢ True` at every position. -/
def sameEngine (st : Stub) : Ideil.Engine.Engine :=
  { stubEngine st with goalsAt := fun p => do
      st.asked.modify (·.push p.line)
      return some { goals := #["⊢ True"] } }

/-- 7. The frame loop's wake on an answer that changes the goals. -/
def wakeChecks (check : Check) : IO Unit := do
  let wakes ← IO.mkRef 0
  let saved ← answerWake.get
  answerWake.set (wakes.modify (· + 1))
  answerWoke.set none
  let st ← Stub.new
  let br ← bridge st
  let log ← ticks br st {} 0 20 5 fun _ => 10
  let log ← ticks br st log 1000 1040 5 fun _ => 11
  let log ← ticks br st log 2000 2040 5 fun _ => 10
  check "goals: each answer with other goals than the last wakes the frame loop once"
    ((← wakes.get) == 3 && log.shown.size == 3) s!"{← wakes.get} {repr log}"
  wakes.set 0
  answerWoke.set none
  let br ← EngineBridge.new { kind := .supervised } path
  br.sh.engine.set (some (sameEngine st))
  br.loc.modify fun l =>
    { l with noEngine := false, wasBusy := false, elaborating := false, autoShow? := some false }
  let log ← ticks br st {} 0 20 5 fun _ => 10
  let _ ← ticks br st log 1000 1040 5 fun _ => 11
  check "goals: an answer with the same goals as the last does not wake it"
    ((← wakes.get) == 1) s!"{← wakes.get}"
  answerWake.set saved
  answerWoke.set none

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  paceChecks check
  moveChecks check
  loopChecks check
  wakeChecks check

end LeanTests.GoalTiming
