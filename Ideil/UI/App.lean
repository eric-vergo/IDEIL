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

/-- Extension points for the engine integration (WP-03). -/
structure Hooks where
  /-- Called once per tick (about every 100 ms). Return engine updates to merge
  into the state; must not block. -/
  poll : IO (Array EngineUpdate) := pure #[]
  /-- Called after a tick's keys were processed if the buffer text changed. -/
  onDocChanged : State → IO Unit := fun _ => pure ()
  /-- Called after a successful save. -/
  onSaved : State → IO Unit := fun _ => pure ()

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
          hooks.onSaved sh.st
        catch e =>
          sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
      | .quit => quit := true
      | .redraw => sh := { sh with prev := none }
      | .docChanged => changed := true
    if quit then break
  if quit then return none
  if changed then hooks.onDocChanged sh.st
  for u in ← hooks.poll do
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
  Raw.enableRaw
  try
    Ansi.write out ((if noAlt then "" else Ansi.altScreenOn) ++ Ansi.pasteOn)
    loop hooks stdin out { st }
  finally
    let (_, r) ← termSize
    let tail := if noAlt then Ansi.cup (r - 1) 0 ++ "\r\n" else Ansi.altScreenOff
    Ansi.write out (Ansi.sgr0 ++ Ansi.pasteOff ++ Ansi.cursorShow ++ tail)
    Raw.disableRaw
  return 0

end Ideil.UI
