import Ideil.UI.App
import IdeilGui.Render

/-!
# GUI main loop

The same reducer path as the terminal loop in `Ideil.UI.App` (`update`, `render`,
`Hooks`, `Document.save`, `markSaved`, `applyEngineUpdate`), with keys from a
`Backend` instead of stdin and frames through `IdeilGui.Render` instead of ANSI.

One iteration is one GUI frame (the backend paces it, 60 fps for raylib); the
engine hooks are polled every `pollMs` (100 ms, the terminal's tick) so the
bridge sees the same cadence as in the terminal. Not shared: the crash-recovery
file (`Raw.setRecovery`) is terminal-only, because the GUI never calls
`enableRaw`, which is what installs the signal handlers.
-/

namespace IdeilGui

open Ideil.Core Ideil.Term Ideil.UI

structure Shell where
  st : State
  /-- Last frame drawn; `none` forces a full repaint. -/
  prev : Option Screen := none
  lastPoll : Nat := 0

/-- Apply one key's commands. Returns the new shell, whether the text changed, and quit. -/
def runCmds (hooks : Hooks) (sh : Shell) (cmds : Array Cmd) : IO (Shell × Bool × Bool) := do
  let mut sh := sh
  let mut changed := false
  for cmd in cmds do
    match cmd with
    | .save =>
      try
        match ← sh.st.doc.save sh.st.buf (force := sh.st.overwriteArmed) with
        | .saved doc =>
          sh := { sh with st := sh.st.markSaved doc }
          for u in ← hooks.onSaved sh.st do
            sh := { sh with st := sh.st.applyEngineUpdate u }
        | .changedOnDisk =>
          sh := { sh with st := { sh.st with message := State.changedOnDiskMessage,
                                             overwriteArmed := true } }
      catch e =>
        sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
    | .quit => return (sh, changed, true)
    | .redraw => sh := { sh with prev := none }
    | .docChanged => changed := true
    | .restartEngine => hooks.onRestart sh.st
    | .build => hooks.onBuild sh.st
  return (sh, changed, false)

/-- One frame: size, keys, update, hooks, draw. `none` when the user quits. -/
def step (b : Backend) (hooks : Hooks) (sh : Shell) (pollMs : Nat := 100) : IO (Option Shell) := do
  let mut sh := sh
  let (cols, rows) ← b.size
  if cols != sh.st.cols || rows != sh.st.rows then
    sh := { sh with st := sh.st.resize cols rows, prev := none }
  let mut changed := false
  for k in ← b.pollEvents do
    let (st, cmds) := update sh.st k
    let (sh', ch, quit) ← runCmds hooks { sh with st } cmds
    if quit then return none
    sh := sh'
    changed := changed || ch
  if changed then hooks.onDocChanged sh.st
  let now ← IO.monoMsNow
  if now ≥ sh.lastPoll + pollMs then
    sh := { sh with lastPoll := now }
    for u in ← hooks.poll sh.st do
      sh := { sh with st := sh.st.applyEngineUpdate u }
  -- every frame is presented (raylib gathers input in `endFrame`); unchanged cells are not redrawn
  let scr := render sh.st cols rows
  frame b sh.prev scr
  return some { sh with prev := some scr }

/-- Frames until quit or the window is closed. -/
def loop (b : Backend) (hooks : Hooks) (sh : Shell) : IO Unit := do
  let mut sh := sh
  repeat
    if ← b.shouldClose then break
    match ← step b hooks sh with
    | some sh' => sh := sh'
    | none => break

/-- Run the editor on `path` in a window of `b`. -/
def run (b : Backend) (path : System.FilePath) (hooks : Hooks := {}) (startMsg : String := "")
    (cols rows cellW cellH : Nat := 0) : IO UInt32 := do
  let (doc, buf) ← Document.load path
  let message ← openMessage doc startMsg
  let cols := if cols == 0 then 100 else cols
  let rows := if rows == 0 then 32 else rows
  b.init cols rows (if cellW == 0 then 10 else cellW) (if cellH == 0 then 20 else cellH)
    s!"IDEIL - {doc.displayName}"
  let (cols, rows) ← b.size
  let st : State := ({ buf, doc, cols, rows, message } : State).ensureVisible
  hooks.onOpen st
  try
    loop b hooks { st }
  finally
    b.shutdown
    try hooks.onQuit catch _ => pure ()
  return 0

end IdeilGui
