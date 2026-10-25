import Ideil.UI.Update
import Ideil.UI.View
import Ideil.Term.Raw
import Ideil.Term.Ansi
import Ideil.Rt.IO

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

/-- Where a dirty buffer is written if IDEIL dies from a signal (QA1-01/03). -/
def recoveryPath (p : System.FilePath) : System.FilePath := p.toString ++ ".ideil-recover"

/-- The bytes a save would write. -/
def diskText (s : State) : String :=
  Document.fromLf s.doc.crlf (Document.serialize s.buf s.doc.finalNewline)

/-- Message shown on open: load error, leftover recovery copy, then `extra`. -/
def openMessage (doc : Document) (extra : String) : IO String := do
  let mut parts : Array String := #[]
  if let some e := doc.loadError then
    parts := parts.push s!"Cannot open {doc.displayName}: {e}. Empty buffer; saving is disabled"
  let rp := recoveryPath doc.path
  if ← rp.pathExists then
    parts := parts.push s!"Recovery copy from a crash: {rp.fileName.getD rp.toString} (compare, then delete it)"
  unless extra.isEmpty do parts := parts.push extra
  return "; ".intercalate parts.toList

/-- One tick: read, update, render. Returns `none` when the user quits. -/
private def step (hooks : Hooks) (_stdin out : IO.FS.Stream) (sh : Shell) : IO (Option Shell) := do
  let mut sh := sh
  let (cols, rows) ← termSize
  let mut needFrame := sh.prev.isNone
  -- any SIGWINCH forces a full repaint, even when the size ended up unchanged (QA1-12)
  if ← Raw.winched then
    sh := { sh with prev := none }
    needFrame := true
  if cols != sh.st.cols || rows != sh.st.rows then
    sh := { sh with st := sh.st.resize cols rows, prev := none }
    needFrame := true
  -- one read(2) on fd 0, not the stream's fread: fread keeps reading until its buffer is
  -- full or the 100 ms VTIME timeout hits, so every keystroke waited a whole tick (QA2-04)
  let chunk ← Ideil.Rt.IO.Fd.readSome ⟨0⟩ 4096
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
          match ← sh.st.doc.save sh.st.buf (force := sh.st.overwriteArmed) with
          | .saved doc =>
            sh := { sh with st := sh.st.markSaved doc }
            Raw.setRecovery "" ""
            for u in ← hooks.onSaved sh.st do
              sh := { sh with st := sh.st.applyEngineUpdate u }
          | .changedOnDisk =>
            sh := { sh with st := { sh.st with message := State.changedOnDiskMessage,
                                               overwriteArmed := true } }
        catch e =>
          sh := { sh with st := { sh.st with message := s!"Save failed: {e}" } }
      | .quit => quit := true
      | .redraw => sh := { sh with prev := none }
      | .docChanged => changed := true
      | .restartEngine => hooks.onRestart sh.st
      | .build => hooks.onBuild sh.st
    if quit then break
  if quit then return none
  if changed then
    hooks.onDocChanged sh.st
    -- what the crash handler writes if the process dies before the next save
    -- (`IDEIL_RECOVERY=off`: the test harness, which kills apps on repo fixtures)
    if sh.st.dirty && (← IO.getEnv "IDEIL_RECOVERY") != some "off" then
      Raw.setRecovery (recoveryPath sh.st.doc.path).toString (diskText sh.st)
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
def run (path : System.FilePath) (hooks : Hooks := {}) (startMsg : String := "") : IO UInt32 := do
  let (doc, buf) ← Document.load path
  let message ← openMessage doc startMsg
  let noAlt := (← IO.getEnv "IDEIL_NO_ALT_SCREEN") == some "1"
  let stdin ← IO.getStdin
  let out ← IO.getStdout
  let (cols, rows) ← termSize
  let st : State := ({ buf, doc, cols, rows, message } : State).ensureVisible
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
