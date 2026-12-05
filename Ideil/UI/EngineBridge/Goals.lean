/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Ops
import Ideil.UI.EngineBridge.Requests
import Ideil.UI.State.Engine

/-!
# Goals at the cursor

The goals request of the infoview. `goalsStep` takes a new answer, and asks again after the key
(position, op epoch, width) moved, on the schedule of `GoalsPace`. `pollGoals` runs it on each tick
of the UI thread (`Hooks.pollGoals`). Thus a cursor move is asked for in its own frame. An answer
shows in the first frame after it lands, not at the next engine poll. `poll` runs the same step with
the status that it read immediately before.

## Implementation notes

`pollGoals` reads no engine. Only `poll` reads the status of the engine, because the read takes the
one-shot note of the supervised engine. `pollGoals` decides from what the last `poll` saw
(`Local.elaborating`, `Local.progressAt`, `Local.shownError`). It also uses the refs that change
between polls (an op in flight, an unsent edit, a tab switch). Thus it asks only when `poll` also
asks.

When the engine elaborates, these rules apply:

* The goals of a position that it passed are asked for and shown immediately, as the infoview of
  Lean shows them in VS Code. Such a position is above the progress line (`goalsReached`).
* At a position not reached yet, the infoview shows `waitingGoalsNote` instead of the goals that it
  had. These goals belong to text that the check did not reach again. The position is asked for when
  the progress passes it.
* When the engine does not hold the current text yet (an op in flight, an unsent edit, a switch),
  its progress is not known. The goals stay, marked `(updating…)`.
* A request made during elaboration is made one more time when the engine is idle.

With `IDEIL_GUI_TRACE=1`, each step of a request logs one line on stderr,
`fgo v=1 k=req|ans|shown id=<request> t=<ns> l=<line> c=<column>`. The times are of the clock that
the frame trace reads (`IO.monoNanosNow`). The parity runner splits the latency of a cursor move
with them.

## References

* `docs/design/lean-features.md`: why every tick, and the rest time.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- `IDEIL_GUI_TRACE=1`: the goals requests are traced (`goalsTrace`). -/
builtin_initialize goalsTraceOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"

/-- One `fgo` line on stderr for request `id` at `p` (`k=what`), when traced. -/
def goalsTrace (what : String) (id : Nat) (p : Pos) : IO Unit := do
  if goalsTraceOn then
    IO.eprintln s!"fgo v=1 k={what} id={id} t={← IO.monoNanosNow} l={p.line} c={p.col}"

/-- Goals at `p` (`startGoals`), the request and its answer traced. -/
def askGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) (width : Nat) :
    IO Unit := do
  goalsTrace "req" id p
  startGoals br eng id p width (onAnswer := goalsTrace "ans" id p)

/-- The text of the infoview instead of the goals, when the check did not reach the position. -/
def waitingGoalsNote : String := "Waiting for Lean…"

/-- True if the engine elaborated line `line`. That is, it does not elaborate now (`elaborating`
false), or its progress (`progress?`, the 0-based line that it elaborates) is past that line. A
position not reached yet waits, as the infoview of Lean waits for the snapshot of the position. -/
def goalsReached (elaborating : Bool) (progress? : Option Nat) (line : Nat) : Bool :=
  !elaborating || progress?.any (line < ·)

/-- The goals step of a tick. A new answer for the current key is shown. Then the goals are asked
for when all of these are true:

* the key moved;
* the pace says that the request is due;
* no request is in flight;
* the engine holds the current text (`stale` false: no op in flight, no unsent edit, no switch);
* there is no error `err`;
* the engine elaborated the position (`goalsReached`). When it elaborates the rest of the file, the
  goals of the lines that it passed are asked for, as VS Code shows them.

The position is the pinned position when the infoview is pinned. The width is the text width of the
infoview (the engine prints each part at that width, less the lead of its row). When the pane is
hidden, the goals are still asked for until the automatic show of the document occurred.

A key whose position the check did not reach is answered one time with `waitingGoalsNote` instead of
goals (the second result). The third result is `true` one time for a key that waits for the text to
be held. The infoview then shows `(updating…)` over the goals that it has. -/
def goalsStep (br : Bridge) (s : State) (loc : Local) (stale elaborating : Bool)
    (progress? : Option Nat) (err : Option String) (eng? : Option Engine.Engine) (now : Nat) :
    IO (Local × Option (UIGoals × Pos) × Bool) := do
  let gpos := s.cur.info.pinned.getD s.buf.cur
  let gwidth := max 28 s.infoWidth
  let key := (gpos, ← br.sh.opEpoch.get, gwidth)
  let mut loc := { loc with goalsPace := loc.goalsPace.observe key now }
  let mut shown := none
  if let some (id, g) ← br.sh.goalsAnswer.swap none then
    if id == loc.goalsReq && loc.goalsKey == some key && !stale then
      shown := some (g, gpos)
      goalsTrace "shown" id gpos
  let autoShow ← match loc.autoShow? with
    | some b => pure b
    | none => do
      let b := (← IO.getEnv "IDEIL_INFOVIEW_AUTO") != some "off"
      loc := { loc with autoShow? := some b }
      pure b
  let wanted := (s.showGoals ||
    -- not while the infoview is paused (‖)
    (autoShow && !s.cur.info.autoShown && Layout.infoFits s.prefs s.cols)) && s.goalsAllowed
  let reached := goalsReached elaborating progress? gpos.line
  let mut waiting := false
  if let some eng := eng? then
    if wanted && !stale && reached && err.isNone && loc.goalsKey != some key &&
        loc.goalsPace.due now && !(← br.sh.goalsBusy.get) then
      let id := loc.goalsReq + 1
      loc := { loc with goalsReq := id, goalsKey := some key, goalsWhileBusy := elaborating }
      askGoals br eng id gpos gwidth
    else if wanted && err.isNone && !stale && !reached && loc.goalsKey != some key &&
        loc.goalsNoteKey != some key && shown.isNone then
      loc := { loc with goalsNoteKey := some key, goalsWaitKey := some key }
      shown := some ({ note? := some waitingGoalsNote }, gpos)
    else if wanted && err.isNone && stale && loc.goalsKey != some key &&
        loc.goalsWaitKey != some key then
      loc := { loc with goalsWaitKey := some key }
      waiting := true
  return (loc, shown, waiting)

/-- What the goals step reads as an error when the worker of the document is stopped
(`Local.stopped`). No goals are asked then. -/
def stoppedErr (loc : Local) : Option String :=
  if loc.stopped then some "stopped" else none

/-- `Hooks.pollGoals`: the goals step (`goalsStep`) on each tick, between the engine polls. The text
held is read from the refs that change between polls (an op in flight, an unsent edit, a tab
switch). The progress of the elaboration and the error come from what the last `poll` saw. `now?`
stands for the clock (tests). Without it, the monotonic clock is read. -/
def pollGoals (br : Bridge) (s : State) (now? : Option Nat := none) : IO (Array EngineUpdate) := do
  let loc ← br.loc.get
  if loc.noEngine then return #[]
  let switching := loc.switchWanted || (← br.sh.opEpoch.get) < loc.switchEpoch
  let stale := switching || loc.pending || (← br.sh.opBusy.get)
  let err := loc.shownError <|> (← br.sh.opError.get) <|> stoppedErr loc
  let now ← match now? with
    | some t => pure t
    | none => IO.monoMsNow
  let (loc', shown, waiting) ←
    goalsStep br s loc stale loc.elaborating loc.progressAt err (← br.sh.engine.get) now
  br.loc.set loc'
  let mut out : Array EngineUpdate := #[]
  if waiting then out := out.push { infoStale := some true, path := some loc.path }
  if let some g := shown then out := out.push { goals := some g, path := some loc.path }
  return out

end EngineBridge

end Ideil.UI
