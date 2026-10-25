import Ideil.UI.App
import IdeilGui.Render

/-!
# GUI main loop

A thin adapter over the terminal's shared loop (`Ideil.UI.App`: `applyEvents`,
`runCmds`, `afterTick`, `tickOnce`): events come from a `Backend` instead of stdin,
frames go through `IdeilGui.Render` instead of ANSI, and the `Platform` is the
backend's clipboard and title.

One iteration is one GUI frame (the backend paces it, 60 fps for raylib); the
engine hooks are polled every `pollMs` (100 ms, the terminal's tick) so the
bridge sees the same cadence as in the terminal. The close button becomes
`Event.closeRequest`, which the reducer treats like Ctrl-Q: a dirty buffer asks
first, and the loop ends only on `Cmd.quit`. Not shared: the crash-recovery file
(`Raw.setRecovery`) is terminal-only, because the GUI never calls `enableRaw`,
which is what installs the signal handlers.
-/

namespace IdeilGui

open Ideil.Core Ideil.Term Ideil.UI

/-- The backend's side of the shared loop. -/
def platformOf (b : Backend) : Platform where
  setClipboard := b.setClipboard
  getClipboard := b.getClipboard
  setTitle := b.setTitle

/-- One frame's events: a resize when the cell grid changed, keys, mouse, close button. -/
def readInput (b : Backend) (sh : Shell) : IO (Array Event) := do
  let (cols, rows) ← b.size
  let mut evs : Array Event := #[]
  if cols != sh.st.cols || rows != sh.st.rows then evs := evs.push (.resize cols rows)
  evs := evs ++ (← b.pollInput) ++ (← b.pollMouse).map Event.mouse
  if ← b.shouldClose then evs := evs.push .closeRequest
  return evs

/-- Every frame is presented (raylib gathers input in `endFrame`); unchanged cells are not
redrawn. -/
def present (b : Backend) (sh : Shell) : IO Shell := do
  let scr := render sh.st sh.st.cols sh.st.rows
  frame b sh.prev scr
  return { sh with prev := some scr, needFrame := false }

/-- One frame: size, events, update, hooks, draw. `none` when the user quits. -/
def step (b : Backend) (hooks : Hooks) (sh : Shell) (pollMs : Nat := 100) : IO (Option Shell) :=
  tickOnce hooks (platformOf b) (readInput b) (present b) pollMs sh

/-- Frames until quit. -/
def loop (b : Backend) (hooks : Hooks) (sh : Shell) : IO Unit := do
  let mut sh := sh
  repeat
    match ← step b hooks sh with
    | some sh' => sh := sh'
    | none => break

/-- Run the editor on `paths` (one tab each, the first active) in a window of `b`. -/
def run (b : Backend) (paths : Array System.FilePath) (hooks : Hooks := {}) (startMsg : String := "")
    (cols rows cellW cellH : Nat := 0) : IO UInt32 := do
  let st ← initialState paths startMsg 0 0
  let cols := if cols == 0 then 100 else cols
  let rows := if rows == 0 then 32 else rows
  b.init cols rows (if cellW == 0 then 10 else cellW) (if cellH == 0 then 20 else cellH) st.title
  let (cols, rows) ← b.size
  -- P6: the GUI starts with the file tree shown (the terminal with it hidden)
  let st := { st with cols, rows, prefs := { st.prefs with sidebar := true } }.ensureVisible
  hooks.onOpen st
  try
    loop b hooks { st, recentOn := true }
  finally
    b.shutdown
    try hooks.onQuit catch _ => pure ()
  return 0

end IdeilGui
