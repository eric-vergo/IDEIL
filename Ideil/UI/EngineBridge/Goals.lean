/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge.Ops
import Ideil.UI.EngineBridge.Requests
import Ideil.UI.State.Engine

/-!
# Goals at the cursor

The infoview's goals request: `goalsStep` takes a fresh answer and asks again once the key
(position, op epoch, width) moved, on the schedule of `GoalsPace`; `pollGoals` runs it on every
tick of the UI thread (`Hooks.pollGoals`), so a cursor move is asked for in its own frame and an
answer is shown in the first frame after it lands, not at the next engine poll. `poll` runs the
same step with the status it has just read.

## Implementation notes

`pollGoals` reads no engine: the engine's status is `poll`'s to read (reading it takes the
supervised engine's one-shot note). It decides from what the last `poll` saw (`Local.wasBusy`,
`Local.shownError`) and the refs that change between polls (an op in flight, an unsent edit, a
tab switch), so it never asks while `poll` would not.

With `IDEIL_GUI_TRACE=1` each step of a request logs one line on stderr,
`fgo v=1 k=req|ans|shown id=<request> t=<ns> l=<line> c=<column>` (times of the clock the frame
trace reads, `IO.monoNanosNow`): the parity runner splits a cursor move's latency with them.

## References

* `docs/decisions/WP7-FX3-goal-request.md`: why every tick, and the rest time.
-/

namespace Ideil.UI

open Ideil.Core

namespace EngineBridge

/-- `IDEIL_GUI_TRACE=1`: the goals requests are traced (`goalsTrace`). -/
initialize goalsTraceOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"

/-- One `fgo` line on stderr for request `id` at `p` (`k=what`), when traced. -/
def goalsTrace (what : String) (id : Nat) (p : Pos) : IO Unit := do
  if goalsTraceOn then
    IO.eprintln s!"fgo v=1 k={what} id={id} t={← IO.monoNanosNow} l={p.line} c={p.col}"

/-- Goals at `p` (`startGoals`), the request and its answer traced. -/
def askGoals (br : Bridge) (eng : Engine.Engine) (id : Nat) (p : Pos) (width : Nat) :
    IO Unit := do
  goalsTrace "req" id p
  startGoals br eng id p width (onAnswer := goalsTrace "ans" id p)

/-- The goals step of a tick: a fresh answer for the current key is shown, then the goals are
asked for when the key moved, the pace says the request is due, no request is in flight and the
engine holds the current text (`busy` false, no error `err`). The position is the pinned one when
the infoview is pinned; the width is the infoview's text width (the engine prints each part at
that width less its row's lead). While the pane is hidden the goals are still asked for until the
document's auto-show fired. -/
def goalsStep (br : Bridge) (s : State) (loc : Local) (busy : Bool) (err : Option String)
    (eng? : Option Engine.Engine) (now : Nat) : IO (Local × Option (UIGoals × Pos)) := do
  let gpos := s.cur.info.pinned.getD s.buf.cur
  let gwidth := max 28 s.infoWidth
  let key := (gpos, ← br.sh.opEpoch.get, gwidth)
  let mut loc := { loc with goalsPace := loc.goalsPace.observe key now }
  let mut shown := none
  if let some (id, g) ← br.sh.goalsAnswer.swap none then
    if id == loc.goalsReq && loc.goalsKey == some key && !busy then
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
  if let some eng := eng? then
    if wanted && !busy && err.isNone && loc.goalsKey != some key && loc.goalsPace.due now
        && !(← br.sh.goalsBusy.get) then
      let id := loc.goalsReq + 1
      loc := { loc with goalsReq := id, goalsKey := some key }
      askGoals br eng id gpos gwidth
  return (loc, shown)

/-- What the goals step reads as an error while the document's worker is stopped
(`Local.stopped`): no goals are asked then. -/
def stoppedErr (loc : Local) : Option String :=
  if loc.stopped then some "stopped" else none

/-- `Hooks.pollGoals`: the goals step (`goalsStep`) on every tick, between the engine polls;
`busy` and the error are those the last `poll` saw, joined by an op in flight, an unsent edit or
a tab switch since. `now?` stands for the clock (tests); without it the monotonic clock is read. -/
def pollGoals (br : Bridge) (s : State) (now? : Option Nat := none) : IO (Array EngineUpdate) := do
  let loc ← br.loc.get
  if loc.noEngine then return #[]
  let switching := loc.switchWanted || (← br.sh.opEpoch.get) < loc.switchEpoch
  let busy := loc.wasBusy || switching || loc.pending || (← br.sh.opBusy.get)
  let err := loc.shownError <|> (← br.sh.opError.get) <|> stoppedErr loc
  let now ← match now? with
    | some t => pure t
    | none => IO.monoMsNow
  let (loc', shown) ← goalsStep br s loc busy err (← br.sh.engine.get) now
  br.loc.set loc'
  return match shown with
    | some g => #[{ goals := some g, path := some loc.path }]
    | none => #[]

end EngineBridge

end Ideil.UI
