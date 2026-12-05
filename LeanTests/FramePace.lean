/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The frame loop's pace and its event poll

Run from `LeanTests/Gui.lean`'s `main`. The display-rate pace itself is the backend's
(`c/ideil_gui_pace.c`, measured by the frame trace); here the parts the loop decides
(`docs/design/frame-pacing.md`):

1. `tickPlan`, pure: when a tick draws, when it waits for input and how long, when a frame only
   background work wants is held back (never one that shows an engine answer's new goals);
2. the step's event poll (`Backend.gatherInput`) comes before the step reads any input, so input
   the poll delivers is drawn in that step's frame, not the next one;
3. an idle wait that an event ended does not by itself draw a frame: an event that changes
   nothing (a web page's scroll, a wake-up) draws nothing; a job that has not answered draws
   nothing, and the step after its answer takes it; after a wait that timed out the next step
   skips the poll (the queue was empty);
4. a window resize inside the poll draws a live frame of the state last drawn, and the same step's
   frame is drawn at the new size.
-/

namespace FramePace

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A stub backend for the loop as the native backend behaves: no frame wanted by itself, `idle`
answering `woke` (counted in `idles`), and an event poll that logs `gather` and runs `onGather`.
Reads are logged as `read`. -/
def paced (b : Backend) (log : IO.Ref (Array String)) (woke : Bool) (idles : IO.Ref Nat)
    (onGather : IO Unit) : Backend :=
  { b with
    frameWanted := pure false
    idle := fun _ => do idles.modify (· + 1); return woke
    gatherInput := do log.modify (·.push "gather"); onGather
    pollInput := do log.modify (·.push "read"); b.pollInput }

/-- The index of the first entry of `log` that starts with `p` (the log's size when none). -/
def firstAt (log : Array String) (p : String) : Nat :=
  (log.findIdx? (·.startsWith p)).getD log.size

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. the pure decision
  let quiet : TickIn :=
    { needFrame := false, now := 10000, activeUntil := 10200, inputAt := 9900, frameAt := 9800 }
  check "pace: nothing changed, input recent: wait 16 ms for input" (tickPlan quiet == .idle 16)
    s!"{repr (tickPlan quiet)}"
  check "pace: nothing changed, input long ago: wait bgIdleMs"
    (tickPlan { quiet with inputAt := 1000 } == .idle bgIdleMs) ""
  check "pace: nothing changed, no frame for 500 ms: wait bgIdleMs"
    (tickPlan { quiet with activeUntil := 9000 } == .idle bgIdleMs) ""
  check "pace: a change after input: draw now"
    (tickPlan { quiet with needFrame := true } == .draw) ""
  check "pace: the first frame is drawn" (tickPlan { quiet with drawn := false } == .draw) ""
  check "pace: the backend wants a frame (a script, pending glyphs): draw"
    (tickPlan { quiet with wanted := true } == .draw) ""
  check "pace: a toast expired or the tooltip is due: draw"
    (tickPlan { quiet with due := true, inputAt := 1000 } == .draw) ""
  let bg : TickIn := { quiet with needFrame := true, inputAt := 9000, frameAt := 9900 }
  check "pace: background work alone, 100 ms after the last frame: held 400 ms"
    (tickPlan bg == .hold 400) s!"{repr (tickPlan bg)}"
  check "pace: background work alone, the last frame 500 ms ago: draw"
    (tickPlan { bg with frameAt := 9500 } == .draw) ""
  check "pace: background work while a slider fades: draw (the fade runs at the display's rate)"
    (tickPlan { bg with fading := true } == .draw) ""
  check "pace: a change within bgQuietMs of input is never held"
    (tickPlan { bg with inputAt := 9800 } == .draw) ""
  check "pace: an engine answer that changed the goals, long after input: drawn now, not held"
    (tickPlan { bg with answer := true } == .draw) s!"{repr (tickPlan { bg with answer := true })}"
  -- 2. the poll first; what it delivers is drawn in the same step
  let (r, b) ← PixelChrome.pxShell 1440 900
  let log ← IO.mkRef #[]
  let idles ← IO.mkRef 0
  let st := { (PixelChrome.guiDocs 1440 900 #["/w/a.lean"]) with pxGeom := none }
  let some sh ← IdeilGui.step (paced b log false idles (pure ())) {} { st }
    | check "pace shell" false ""; return
  discard <| Stub.take r
  log.set #[]
  -- The first step starts jobs (the Explorer's listing of the folder, the project's TeX macros)
  -- that answer on their own threads, and the step that takes an answer draws a frame for it
  -- (part 3). The steps below begin when every one has answered: an answer that comes late
  -- under load is then not taken for a frame of the idle wake.
  for t in sh.jobs do discard <| IO.wait t
  -- the key reaches the backend's queue only inside the poll, as the native view's events do
  let typed := paced b log false idles (r.keys.modify (·.push (.char 'q')))
  let some sh ← IdeilGui.step typed {} sh | check "pace step" false ""; return
  let l ← log.get
  let drawn ← Stub.take r
  check "pace: the step polls before it reads its input"
    (firstAt l "gather" < firstAt l "read") s!"{l}"
  check "pace: the key the poll delivered is in this step's frame"
    (sh.st.buf.lines.any (·.contains 'q') && drawn.contains "end" &&
      drawn.any fun e => e.startsWith "run" && (e.splitOn "q").length > 1)
    s!"{drawn.size} entries"
  -- 3. an idle wake with nothing to read draws nothing
  let still := paced b log true idles (pure ())
  let some sh ← IdeilGui.step still {} sh | check "pace still" false ""; return
  idles.set 0
  discard <| Stub.take r
  let some sh ← IdeilGui.step still {} sh | check "pace woke" false ""; return
  let some sh ← IdeilGui.step still {} sh | check "pace after wake" false ""; return
  let after ← Stub.take r
  check "pace: an idle wait that an event ended draws no frame by itself"
    ((← idles.get) == 2 && !after.contains "end" && !after.any (·.startsWith "begin"))
    s!"{after}"
  -- a job that answers while the loop idles: its wake draws nothing before the answer has come,
  -- and the step after the answer takes it (the answer is what asks for a frame then)
  let gate ← IO.Promise.new (α := Unit)
  let job : Task (Except IO.Error Event) :=
    gate.result?.map fun _ => .ok (.app (.texMacrosRead "/w" 0 (some #[])))
  let some sh ← IdeilGui.step still {} { sh with jobs := sh.jobs.push job }
    | check "pace held job" false ""; return
  let held ← Stub.take r
  let waiting := sh.jobs.size
  gate.resolve ()
  discard <| IO.wait job
  let some sh ← IdeilGui.step still {} sh | check "pace job answer" false ""; return
  discard <| Stub.take r
  check "pace: a job not answered yet draws nothing in an idle wake; the next step takes its answer"
    (!held.any (·.startsWith "begin") && waiting == 1 && sh.jobs.isEmpty)
    s!"{held}, {waiting} waiting, {sh.jobs.size} after"
  -- an idle wait that timed out saw an empty queue: the next step makes no trip to poll
  let quietB := paced b log false idles (pure ())
  let some sh ← IdeilGui.step quietB {} sh | check "pace quiet" false ""; return
  log.set #[]
  let some sh ← IdeilGui.step quietB {} sh | check "pace quiet 2" false ""; return
  check "pace: after an idle wait that timed out the step skips the poll"
    (!(← log.get).contains "gather") s!"{← log.get}"
  discard <| Stub.take r
  -- 4. a resize inside the poll: a live frame of the shown state, then this step's at the new size
  IdeilGui.pollDue.set true  -- (an event ended the last wait: the resize's)
  let shownAt ← IO.mkRef (none : Option Nat)
  let resizing := paced b log false idles do
    r.pixRef.set (1100 * 2, 700 * 2)
    if let some s ← IdeilGui.liveShown.get then
      shownAt.set (s.st.pxGeom.map (·.winW))
      discard <| IdeilGui.liveResize b s
  let some sh ← IdeilGui.step resizing {} { sh with needFrame := true }
    | check "pace resize" false ""; return
  let rl ← Stub.take r
  check "pace: a resize inside the poll draws a live frame of the state last drawn"
    ((← shownAt.get) == some 1440 && rl.contains "live frame 1100 700") s!"{rl}"
  let mainPart := rl.extract (firstAt rl "live frame" + 1) rl.size
  check "pace: the same step's frame is drawn at the new size, repainting everything"
    (sh.st.pxGeom.map (·.winW) == some 1100 && mainPart.contains "ui clear" &&
      mainPart.back? == some "end") s!"{mainPart.filter fun e => !e.startsWith "run"}"
  check "pace: nothing holds the shown state after the poll" (← IdeilGui.liveShown.get).isNone ""

end FramePace
