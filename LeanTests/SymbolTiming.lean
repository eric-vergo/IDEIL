/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge
import LeanTests.WorkspaceSymbols

/-!
# When Go to Symbol in Workspace asks and shows

The workspace symbol search's steps on the shared loop's tick (`Hooks.pollSymbols`,
`EngineBridge.pollWsTick`), with an engine whose own index answers at once:

1. A typed query starts its search in the first tick 200 ms after its key (not before), on a
   tick without an engine poll (`afterTick` with the poll not due).
2. The finished search wakes the frame loop (`answerWake`) once, after it is marked finished, so
   the tick that the wake starts can start a newer query.
3. The answer is applied in the first tick after it came, again without an engine poll, and the
   frame is an answer's (`Shell.answerFrame`: drawn at once, never held as background work).
4. A newer query typed while a search runs starts in the first tick after that search finished.
-/

namespace LeanTests.SymbolTiming

open Ideil.Core Ideil.UI Ideil.UI.EngineBridge
open LeanTests.Support (Check)

/-- A shell whose engine poll is not due (polled just now) and whose disk check is not due. -/
def quietShell (s : State) (now : Nat) : Shell :=
  { st := s, lastPoll := now, diskCheckFor := (s.active, s.doc.path.toString), diskCheckAt := now }

/-- Waits (real time, 20 s at most: a loaded machine) until no workspace symbol search runs. -/
def settle (br : Bridge) : IO Unit := do
  for _ in [0:20000] do
    if !(← br.sh.wsBusy.get) then return
    IO.sleep 1

/-- The picker's rows (name only). -/
def names (s : State) : Array String := (WorkspaceSymbols.rows s).map (·.1)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let path : System.FilePath := "/w/sym/B.lean"
  let asked ← IO.mkRef (#[] : Array String)
  let gate ← IO.mkRef true
  let br ← EngineBridge.new {} path
  br.sh.engine.set (some (WorkspaceSymbols.fakeEngine fun q => do
    asked.modify (·.push q)
    for _ in [0:5000] do
      if ← gate.get then break
      IO.sleep 1
    return some #[{ name := s!"W.{q}", path := "/w/sym/A.lean", line := 1, character := 4 }]))
  br.loc.modify fun l => { l with noEngine := false }
  let wakes ← IO.mkRef (#[] : Array Bool)
  let saved ← answerWake.get
  -- each wake records whether the search was already marked finished
  answerWake.set do
    let busy ← br.sh.wsBusy.get
    wakes.modify (·.push !busy)
  try
    let s0 := WorkspaceSymbols.stateAt "/w/sym" path "theorem t : True := trivial\n"
    let now ← IO.monoMsNow
    let (s, _) := Command.workspaceSymbols.run { s0 with nowMs := now }
    let (s, _) := s.update (.key (.char 'f'))
    -- 0. a tick 100 ms after the key: the query is not asked for yet (it waits 200 ms)
    let (sw, _) := s.update (.tick (now + 100))
    let shW ← afterTick (EngineBridge.hooks br) {} (quietShell sw now) (pollMs := 100000)
    settle br
    -- the opening's own request (the empty query) answered and woke the loop; start counting anew
    for _ in [0:200] do
      if !(← wakes.get).isEmpty then break
      IO.sleep 1
    wakes.set #[]
    check "workspace symbols: a typed query waits 200 ms after its key before it is searched"
      (!(← asked.get).contains "f") s!"{← asked.get}"
    -- 1. the tick 200 ms after the key: the search starts, with the engine poll not due
    let (s, _) := shW.st.update (.tick (now + 200))
    let sh1 ← afterTick (EngineBridge.hooks br) {} { shW with st := s } (pollMs := 100000)
    settle br
    check "workspace symbols: a typed query starts in the tick 200 ms after its key (no poll)"
      ((← asked.get).filter (· != "") == #["f"]) s!"{← asked.get}"
    -- 2. the wake, once, with the search already marked finished (it follows the `finally`)
    for _ in [0:5000] do
      if !(← wakes.get).isEmpty then break
      IO.sleep 1
    check "workspace symbols: the finished search wakes the frame loop once, when free again"
      ((← wakes.get) == #[true]) s!"{← wakes.get}"
    -- 3. the next tick applies the answer, again without an engine poll; the frame is an answer's
    let sh2 ← afterTick (EngineBridge.hooks br) {} { sh1 with answerFrame := false }
      (pollMs := 100000)
    check "workspace symbols: the answer is shown in the first tick after it came"
      (names sh2.st == #["W.f"] && sh2.answerFrame && sh2.needFrame) s!"{names sh2.st}"
    -- 4. a newer query typed while a search runs: started in the first tick after it finished
    gate.set false
    let (sa, _) := sh2.st.update (.key (.char 'o'))
    let (sa, _) := sa.update (.tick (now + 400))
    let sh3 ← afterTick (EngineBridge.hooks br) {} { sh2 with st := sa } (pollMs := 100000)
    -- the task has reached the engine with "fo" (it waits there for the gate); `asked` already
    -- holds the opening's empty query and "f", so the wait is for "fo" itself, not a count
    for _ in [0:20000] do
      if (← asked.get).contains "fo" then break
      IO.sleep 1
    let (sb, _) := sh3.st.update (.key (.char 'x'))
    let (sb, _) := sb.update (.tick (now + 600))
    let sh4 ← afterTick (EngineBridge.hooks br) {} { sh3 with st := sb } (pollMs := 100000)
    let during := (← asked.get)
    gate.set true
    settle br
    let sh5 ← afterTick (EngineBridge.hooks br) {} sh4 (pollMs := 100000)
    settle br
    let sh6 ← afterTick (EngineBridge.hooks br) {} sh5 (pollMs := 100000)
    check "workspace symbols: a query typed during a search starts in the tick after it finished"
      (during.filter (· != "") == #["f", "fo"] &&
        (← asked.get).filter (· != "") == #["f", "fo", "fox"] &&
        names sh6.st == #["W.fox"]) s!"{during} {← asked.get} {names sh6.st}"
  finally
    answerWake.set saved

end LeanTests.SymbolTiming
