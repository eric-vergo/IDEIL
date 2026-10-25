import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Loop
import IdeilGui.Demo

/-! WP2-P8 GUI layer checks on the recording backend, run from `LeanTests/Gui.lean`'s `main`:
title, close + confirm, clipboard, zoom and HiDPI cells, recovery file, pointer shape, the
Ctrl-symbol keys, and the scripted demo of `scripts/gui-smoke.sh`. -/

namespace GuiFeatures

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

abbrev Check := String → Bool → String → IO Unit

private def stateOf (text : String) (cols rows : Nat) : State :=
  (State.ofDoc { buf := Buffer.ofString text } cols rows).ensureVisible

private def stepN (b : Backend) (sh : Shell) (n : Nat) : IO (Option Shell) := do
  let mut sh := sh
  for _ in [0:n] do
    match ← step b {} sh with
    | some sh' => sh := sh'
    | none => return none
  return some sh

private def ctrlKey (k : Key) : Event := .key k { ctrl := true }

def run (check : Check) : IO Unit := do
  let tmp ← IO.FS.createTempDir
  let file := tmp / "a.lean"
  IO.FS.writeFile file "def a := 1\n"
  let st0 ← initialState #[file] "" 60 12
  -- 1. title: `name — IDEIL`, `•` while dirty, back after a save
  let tr ← Stub.new 60 12
  let tb := Stub.backend tr
  let some sh ← step tb {} { st := st0 } | check "title step" false ""; return
  check "title: clean" ((← Stub.take tr).contains "title a.lean — IDEIL") ""
  tr.keys.set #[.char 'x']
  let some sh ← step tb {} sh | check "title dirty step" false ""; return
  let log ← Stub.take tr
  check "title: dirty shows •" (log.contains "title a.lean • — IDEIL") s!"{log}"
  -- 2. recovery copy: written `recoveryMs` after the dirty edit, removed on save
  let rp := recoveryPath file
  let some sh ← step tb {} { sh with recoveryMs := 0, changed := true } | check "recovery step" false ""; return
  let written ← rp.pathExists
  let text ← if written then IO.FS.readFile rp else pure ""
  check "recovery: written after the dirty edit" (written && text == "xdef a := 1\n") s!"{written} {repr text}"
  tr.keys.set #[.ctrl 's']
  let some sh ← step tb {} sh | check "save step" false ""; return
  check "recovery: removed on save" (!(← rp.pathExists) && sh.recoverWritten.isEmpty) ""
  check "title: clean again after save" ((← Stub.take tr).contains "title a.lean — IDEIL") ""
  -- recovery on quit: written, then a clean quit removes it
  tr.keys.set #[.char 'y']
  let some sh ← step tb {} { sh with recoveryMs := 0 } | check "recovery 2" false ""; return
  check "recovery: written again" (← rp.pathExists) ""
  -- 3. close button on a dirty buffer asks; Ctrl-Q confirms (and removes the copy)
  tr.closeRef.set true
  let some sh ← step tb {} sh | check "close asks" false ""; return
  check "close: dirty asks" (sh.st.mode == .confirmQuit && sh.st.message == quitPrompt) sh.st.message
  tr.keys.set #[.ctrl 'q']
  let quit ← step tb {} sh
  check "close: Ctrl-Q confirms" quit.isNone ""
  check "recovery: removed on quit" (!(← rp.pathExists)) ""
  -- 4. clipboard through the stub: Ctrl-A Ctrl-C sets it, Ctrl-V reads it
  let cr ← Stub.new 60 12
  let cb := Stub.backend cr
  cr.keys.set #[.ctrl 'a', .ctrl 'c']
  let some sh ← step cb {} { st := stateOf "hello" 60 12 } | check "clip step" false ""; return
  check "clipboard: set" ((← Stub.take cr).contains "clip set \"hello\"" && (← cr.clipRef.get) == some "hello") ""
  cr.clipRef.set (some "from os")
  cr.keys.set #[.ctrl 'v']
  let some sh ← step cb {} sh | check "clip get step" false ""; return
  check "clipboard: get" (sh.st.buf.lines == #["from os"]) s!"{sh.st.buf.lines}"
  -- 5. Ctrl-symbol keys decode to their bindings (Ctrl-= is zoom in, Cmd-+ too)
  let dec := Keys.decodeEvents #[61 ||| Keys.ctrlBit, 61 ||| Keys.ctrlBit ||| Keys.shiftBit,
    45 ||| Keys.ctrlBit, 48 ||| Keys.ctrlBit, 47 ||| Keys.ctrlBit, 93 ||| Keys.ctrlBit, 32 ||| Keys.ctrlBit,
    48, Keys.charBit ||| 61 ||| Keys.ctrlBit]
  let cmds := dec.map (KeyMap.lookup .editor ·)
  check "keys: Ctrl-symbols" (cmds == #[some .zoomIn, some .zoomIn, some .zoomOut, some .zoomReset,
    some .toggleComment, some .gotoDefinition, some .completion]) s!"{repr dec}"
  -- 6. zoom changes the font and the grid; capped at 40 px; Ctrl-0 resets
  let zr ← Stub.new 60 12
  let zb := Stub.backend zr
  zr.events.set #[ctrlKey (.char '=')]
  let some sh ← step zb {} { st := stateOf "z" 60 12 } | check "zoom step" false ""; return
  let log ← Stub.take zr
  -- 18 px: cells 11 x 23 (0.6 x 1.25 em, rounded up) in the 600 x 240 px window
  check "zoom in: font and size" (log.contains "font 18" && sh.fontPx == 18 && sh.st.cols == 54 &&
    sh.st.rows == 10 && log.contains "begin lost") s!"{sh.st.cols}x{sh.st.rows} {log.toList.take 3}"
  zr.events.set (Array.replicate 20 (ctrlKey (.char '=')))
  let some sh ← step zb {} sh | check "zoom cap step" false ""; return
  check "zoom: capped at 40" (sh.fontPx == maxFontPx && (← zr.fontRef.get) == 40) s!"{sh.fontPx}"
  zr.events.set #[ctrlKey (.char '0')]
  let some sh ← step zb {} sh | check "zoom reset step" false ""; return
  check "zoom reset: 16 px, 60x12" (sh.fontPx == 16 && sh.st.cols == 60 && sh.st.rows == 12) s!"{sh.st.cols}x{sh.st.rows}"
  -- the palette entry path: `Cmd.io (.setFontSize px)` through the shell
  let sh ← runCmds {} (platformOf zb) sh #[.io (.setFontSize 20)]
  check "Cmd.io setFontSize" (sh.fontPx == 20 && (← zr.fontRef.get) == 20 && sh.jobs.size == 1) ""
  -- HiDPI: the stub at 200 % reports twice the cell pixels
  zr.dpiRef.set 200
  check "hidpi metrics" (cellOf (← zb.fontMetrics) == (24, 50)) s!"{cellOf (← zb.fontMetrics)}"
  -- 7. pointer shape: I-beam over text, resize over the infoview border
  let pr ← Stub.new 100 20
  let pb := Stub.backend pr
  let ps := stateOf "def p := 1" 100 20
  pr.pointerRef.set (some (State.textLeft + 2, 0))
  let some sh ← step pb {} { st := ps } | check "pointer step" false ""; return
  check "pointer: ibeam over text" ((← Stub.take pr).contains "cursor-shape ibeam") ""
  pr.keys.set #[.fn 9]
  let some sh ← step pb {} sh | check "pointer infoview step" false ""; return
  let bx := (layout sh.st).infoview.x
  pr.pointerRef.set (some (bx, 2))
  let some _ ← step pb {} sh | check "pointer border step" false ""; return
  let log ← Stub.take pr
  check "pointer: resize-ew over the infoview border" (bx > 0 && log.contains "cursor-shape resize-ew") s!"{bx} {log.filter (·.startsWith "cursor-shape")}"
  -- 8. the smoke demo on the stub: keys, title with •, α, close + Ctrl-Q confirm
  let dfile := tmp / "ok.lean"
  IO.FS.writeFile dfile "theorem t : True := by\n  trivial\n"
  let dr ← Stub.new 120 30
  let db ← Demo.scripted (Stub.backend dr) Demo.keys (fun _ => pure ()) none 0 1 (keyFrame := 0)
  IO.sleep 5
  let st ← initialState #[dfile] "" 120 30
  let mut dsh : Shell := { st := { st with prefs := { st.prefs with sidebar := true } } }
  let mut frames := 0
  let mut asked := false
  let mut seen : Array String := #[]
  for _ in [0:30] do
    match ← step db {} dsh with
    | some s' =>
      dsh := s'
      frames := frames + 1
      asked := asked || s'.st.mode == .confirmQuit
      seen := seen ++ (← Stub.take dr)
    | none => break
  check "demo: quits through close + confirm" (asked && frames < 30) s!"{frames} {asked}"
  check "demo: zoom in and out reload the font" (seen.contains "font 18" && seen.contains "font 16" &&
    dsh.fontPx == 16) s!"{seen.filter (·.startsWith "font")}"
  check "demo: title shows dirty" (seen.contains "title ok.lean • — IDEIL") s!"{seen.filter (·.startsWith "title")}"
  check "demo: α typed, infoview and sidebar shown, palette closed" (
    (dsh.st.buf.lines.any fun l => (l.splitOn "GUI: α").length > 1) && dsh.st.showGoals &&
    dsh.st.prefs.sidebar && dsh.st.overlay.isNone) s!"{dsh.st.buf.lines}"
  IO.FS.removeDirAll tmp

end GuiFeatures
