import Ideil.UI.Update
import Ideil.UI.View
import Ideil.Term.Raw
import Ideil.Term.Ansi

/-!
# Main loop

The IO shell around the pure reducer: raw mode + alt screen, read keys,
`update`, render, diff, write. Each stdin read returns within 100 ms
(`VTIME=1`), which is the tick: the window size and `Hooks.poll` are checked
once per tick. The terminal is restored in a `finally`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- Extension points for the engine integration (see `Ideil.UI.EngineBridge`).
None of them may block: long work goes to background tasks. -/
structure Hooks where
  /-- Called once with the freshly loaded state, before the first frame. -/
  onOpen : State → IO Unit := fun _ => pure ()
  /-- Called once per tick (about every 100 ms) with the current state (so the
  bridge can see cursor moves). Return engine updates to merge into the state. -/
  poll : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Called after a tick's keys were processed if the buffer text changed. -/
  onDocChanged : State → IO Unit := fun _ => pure ()
  /-- Called after a successful save. Returns updates to merge (e.g. a pending
  check label). -/
  onSaved : State → IO (Array EngineUpdate) := fun _ => pure #[]
  /-- Ctrl-R. -/
  onRestart : State → IO Unit := fun _ => pure ()
  /-- Ctrl-B: start `lake build` (WP-05). Output arrives through `poll`. -/
  onBuild : State → IO Unit := fun _ => pure ()
  /-- Called once on quit, in the `finally` after the terminal was restored.
  May block briefly (engine shutdown). -/
  onQuit : IO Unit := pure ()

private structure Shell where
  st : State
  /-- Last frame written; `none` forces a full repaint. -/
  prev : Option Screen := none
  dec : Input.Decoder := {}

private def termSize : IO (Nat × Nat) := do
  let (c, r) ← Raw.winSize
  let c := if c == 0 then 80 else c.toNat
  let r := if r == 0 then 24 else r.toNat
  return (c, r)

/-- One tick: read, update, render. Returns `none` when the user quits. -/
private def step (hooks : Hooks) (stdin out : IO.FS.Stream) (sh : Shell) : IO (Option Shell) := do
  let mut sh := sh
  let (cols, rows) ← termSize
  let mut needFrame := sh.prev.isNone
  if cols != sh.st.cols || rows != sh.st.rows then
    sh := { sh with st := sh.st.resize cols rows, prev := none }
    needFrame := true
  let chunk ← stdin.read 1024
  let (dec, keys) := sh.dec.feed chunk
  sh := { sh with dec }
  let mut changed := false
  let mut quit := false
  for k in keys do
    let (st, cmds) := update sh.st k
    sh := { sh with st }
    needFrame := true
    for cmd in cmds do
      match cmd with
      | .save =>
        try
          let doc ← sh.st.doc.save sh.st.buf
          sh := { sh with st := sh.st.markSaved doc }
          for u in ← hooks.onSaved sh.st do
            sh := { sh with st := sh.st.applyEngineUpdate u }
        catch e =>
          sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
      | .quit => quit := true
      | .redraw => sh := { sh with prev := none }
      | .docChanged => changed := true
      | .restartEngine => hooks.onRestart sh.st
      | .build => hooks.onBuild sh.st
    if quit then break
  if quit then return none
  if changed then hooks.onDocChanged sh.st
  for u in ← hooks.poll sh.st do
    sh := { sh with st := sh.st.applyEngineUpdate u }
    needFrame := true
  if needFrame then
    let scr := render sh.st cols rows
    Ansi.write out (Ansi.frame sh.prev scr)
    sh := { sh with prev := some scr }
  return some sh

/-- Tick until quit. A `repeat` loop, so a long session does not grow the stack. -/
private def loop (hooks : Hooks) (stdin out : IO.FS.Stream) (sh : Shell) : IO Unit := do
  let mut sh := sh
  repeat
    match ← step hooks stdin out sh with
    | some sh' => sh := sh'
    | none => break

/-- Run the editor on `path` until the user quits. -/
def run (path : System.FilePath) (hooks : Hooks := {}) : IO UInt32 := do
  let (doc, buf) ← Document.load path
  let noAlt := (← IO.getEnv "IDEIL_NO_ALT_SCREEN") == some "1"
  let stdin ← IO.getStdin
  let out ← IO.getStdout
  let (cols, rows) ← termSize
  let st : State := ({ buf, doc, cols, rows } : State).ensureVisible
  hooks.onOpen st
  Raw.enableRaw
  try
    Ansi.write out ((if noAlt then "" else Ansi.altScreenOn) ++ Ansi.pasteOn)
    loop hooks stdin out { st }
  finally
    let (_, r) ← termSize
    let tail := if noAlt then Ansi.cup (r - 1) 0 ++ "\r\n" else Ansi.altScreenOff
    Ansi.write out (Ansi.sgr0 ++ Ansi.pasteOff ++ Ansi.cursorShow ++ tail)
    Raw.disableRaw
    -- after the terminal is restored: engine shutdown may take a moment
    try hooks.onQuit catch _ => pure ()
  return 0

end Ideil.UI
