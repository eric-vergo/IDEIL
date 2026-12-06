/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Loop
import IdeilGui.Script
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import Ideil.UI.Panel
import LeanTests.Support.Said

/-!
# GUI layer tests

GUI layer checks on the recording backend, run from `LeanTests/Gui.lean`'s `main`:
title, close + confirm, clipboard, zoom and HiDPI cells, recovery file, pointer shape, the
Ctrl-symbol keys, and the scripted demo of `scripts/gui-smoke.sh`.
-/

namespace GuiFeatures

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check withTempDir)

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

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  withTempDir fun tmp => do
    let file := tmp / "a.lean"
    IO.FS.writeFile file "def a := 1\n"
    let st0 ← initialState #[file] "" 60 12
    -- 1. title: `name — IDEiL`, `•` while dirty, back after a save
    let tr ← Stub.new 60 12
    let tb := Stub.backend tr
    let some sh ← step tb {} { st := st0 } | check "title step" false ""; return
    check "gui: a clean document has a plain window title"
        ((← Stub.take tr).contains "title a.lean — IDEiL") ""
    tr.keys.set #[.char 'x']
    let some sh ← step tb {} sh | check "title dirty step" false ""; return
    let log ← Stub.take tr
    check "title: dirty shows •" (log.contains "title a.lean • — IDEiL") s!"{log}"
    -- 2. recovery copy: written `recoveryMs` after the dirty edit, removed on save
    let rp := (← Ideil.Project.Recovery.path? file).getD (file.toString ++ ".none")
    let some sh ← step tb {} { sh with recoveryMs := 0, changed := true }
      | check "recovery step" false ""; return
    waitRecoveryWrites  -- (written by a task)
    let written ← rp.pathExists
    let text ← if written then
        pure (((Backup.decode (← Ideil.Rt.IO.readBytes rp)).toOption.map (·.text)).getD "")
      else pure ""
    check "recovery: written after the dirty edit" (written && text == "xdef a := 1\n")
        s!"{written} {repr text}"
    tr.keys.set #[.ctrl 's']
    let some sh ← step tb {} sh | check "save step" false ""; return
    check "recovery: removed on save" (!(← rp.pathExists) && sh.recoverWritten.isEmpty) ""
    check "title: clean again after save" ((← Stub.take tr).contains "title a.lean — IDEiL") ""
    -- recovery on quit: written, then a clean quit removes it
    tr.keys.set #[.char 'y']
    let some sh ← step tb {} { sh with recoveryMs := 0 } | check "recovery 2" false ""; return
    waitRecoveryWrites
    check "gui: the recovery copy is written again after another edit" (← rp.pathExists) ""
    -- 3. close button on a dirty buffer asks when no copies are kept (with copies it quits at
    -- once: LeanTests/HotExit.lean); Ctrl-Q there is ignored, Discard (Tab, Enter) confirms (and
    -- removes the copy)
    tr.closeRef.set true
    let some sh ← step tb {} { sh with st := { sh.st with backupsOn := false } }
      | check "close asks" false ""; return
    check "gui: closing an unsaved document asks first"
        (sh.st.mode == .confirmQuit && sh.st.message == sh.st.quitPromptFor)
        sh.st.message
    tr.keys.set #[.ctrl 'q']
    let some sh ← step tb {} sh | check "gui: Ctrl-Q at the prompt is ignored" false ""; return
    check "gui: Ctrl-Q at the prompt is ignored (the question stays)"
      (sh.st.mode == .confirmQuit && sh.st.dialog?.isSome) ""
    tr.keys.set #[.tab, .enter]
    let quit ← step tb {} sh
    check "gui: Discard at the prompt confirms the quit" quit.isNone ""
    check "recovery: removed on quit" (!(← rp.pathExists)) ""
    -- 4. clipboard through the stub: Ctrl-A Ctrl-C sets it, Ctrl-V reads it
    let cr ← Stub.new 60 12
    let cb := Stub.backend cr
    cr.keys.set #[.ctrl 'a', .ctrl 'c']
    let some sh ← step cb {} { st := stateOf "hello" 60 12 } | check "clip step" false ""; return
    check "gui: a copy sets the host clipboard"
        ((← Stub.take cr).contains "clip set \"hello\"" && (← cr.clipRef.get) == some "hello") ""
    cr.clipRef.set (some "from os")
    cr.keys.set #[.ctrl 'v']
    let some sh ← step cb {} sh | check "clip get step" false ""; return
    check "gui: a paste reads the host clipboard"
        (sh.st.buf.lines == #["from os"]) s!"{sh.st.buf.lines}"
    -- 5. Ctrl-symbol keys decode to their bindings (Ctrl-= is zoom in, Cmd-+ too)
    let dec := Keys.decodeEvents #[61 ||| Keys.ctrlBit, 61 ||| Keys.ctrlBit ||| Keys.shiftBit,
      45 ||| Keys.ctrlBit, 48 ||| Keys.ctrlBit, 47 ||| Keys.ctrlBit, 93 ||| Keys.ctrlBit, 32 |||
      Keys.ctrlBit,
      48, Keys.charBit ||| 61 ||| Keys.ctrlBit]
    let cmds := dec.map (KeyMap.lookup .editor ·)
    check "gui: Ctrl-symbol keys decode to their commands"
        (cmds == #[some .zoomIn, some .zoomIn, some .zoomOut, some .zoomReset,
      some .toggleComment, some .gotoDefinition, some .completion]) s!"{repr dec}"
    -- Bit 27 (Cmd held) sets `Mods.cmd`; `ctrl` stays set so the key map is unchanged
    let cmdDec := Keys.decodeEvents #[67 ||| Keys.ctrlBit ||| Keys.cmdBit, 67 ||| Keys.ctrlBit]
    check "gui: the Cmd modifier is kept on decoded keys"
        (cmdDec == #[.key (.ctrl 'c') { ctrl := true, cmd := true },
      .key (.ctrl 'c') { ctrl := true, cmd := false }]) s!"{repr cmdDec}"
    -- 6. zoom changes the font and the grid; capped at 40 px; Ctrl-0 resets
    let zr ← Stub.new 60 12
    let zb := Stub.backend zr
    zr.events.set #[ctrlKey (.char '=')]
    let some sh ← step zb {} { st := stateOf "z" 60 12 } | check "zoom step" false ""; return
    let log ← Stub.take zr
    -- 12 → 13 points: cells 8 x 17 (0.6 x 1.25 em, rounded up) in the 480 x 180 px window
    check "zoom in: font and size" (log.contains "font 13" && sh.fontPx == 13 && sh.st.cols == 60 &&
      sh.st.rows == 10 && log.contains "begin lost")
      s!"{sh.st.cols}x{sh.st.rows} {log.toList.take 3}"
    zr.events.set (Array.replicate 30 (ctrlKey (.char '=')))  -- steps of 1
    let some sh ← step zb {} sh | check "zoom cap step" false ""; return
    check "zoom: capped at 40" (sh.fontPx == maxFontPx && (← zr.fontRef.get) == 40) s!"{sh.fontPx}"
    zr.events.set #[.app (.command .zoomReset)]  -- View ▸ Reset Zoom (no key on macOS)
    let some sh ← step zb {} sh | check "zoom reset step" false ""; return
    check "zoom reset: 12 px, 60x12" (sh.fontPx == 12 && sh.st.cols == 60 && sh.st.rows == 12)
        s!"{sh.st.cols}x{sh.st.rows}"
    -- the palette entry path: `Cmd.io (.setFontSize px)` through the shell
    let sh ← runCmds {} (platformOf zb) sh #[.io (.setFontSize 20)]
    check "gui: the font size command sets the font and a job"
        (sh.fontPx == 20 && (← zr.fontRef.get) == 20 && sh.jobs.size == 1) ""
    -- HiDPI: the stub at 200 % reports twice the cell pixels
    zr.dpiRef.set 200
    check "gui: a HiDPI display reports doubled cell pixels"
        (cellOf (← zb.fontMetrics) == (24, 50)) s!"{cellOf (← zb.fontMetrics)}"
    -- the native backend's cell width from CoreText's numbers of the editor font (Menlo, SF Mono):
    -- the grid of the goldens and of every zoom step; a zero number gives 0.6 em
    let menlo := [(12, 700), (13, 750), (17, 1000), (24, 1400), (26, 1500), (52, 3100), (80, 4800)]
    let sfMono := [(12, 700), (13, 750), (17, 1000), (24, 1400), (26, 1600), (52, 3200), (80, 4900)]
    check "gui: the cell width from the editor font's numbers, at every em"
      (menlo.all (fun (em, w) => cellAdvance em 2048 2384 1233 == w) &&
        sfMono.all (fun (em, w) => cellAdvance em 2048 2412 1266 == w) &&
        cellAdvance 24 0 2384 1233 == 1440 && cellAdvance 0 2048 2384 1233 == 0)
      s!"{menlo.map fun (em, _) => cellAdvance em 2048 2384 1233}"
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
    check "pointer: resize-ew over the infoview border"
        (bx > 0 && log.contains "cursor-shape resize-ew")
        s!"{bx} {log.filter (·.startsWith "cursor-shape")}"
    -- A hand over the infoview's toggle rows, the arrow over a hypothesis row
    let g1 : UIGoals :=
        { goals := #[{ type := "p", hyps := #[{ names := #["hp"], type := "p" }] }] }
    let sh := { sh with st := sh.st.applyEngineUpdate { goals := some (g1, ⟨0, 0⟩) } }
    let iy := (layout sh.st).infoview.y
    pr.pointerRef.set (some (bx + 3, iy + 1))
    let some sh ← step pb {} sh | check "pointer header step" false ""; return
    let log ← Stub.take pr
    check "pointer: pointing-hand over the Tactic state row"
        (log.contains "cursor-shape pointing-hand")
      s!"{log.filter (·.startsWith "cursor-shape")}"
    pr.pointerRef.set (some (bx + 3, iy + 3))
    let some sh ← step pb {} sh | check "pointer hyp step" false ""; return
    let log ← Stub.take pr
    let hypRow := (render sh.st 100 20).rowText (iy + 3)
    check "pointer: arrow over a hypothesis row" (log.contains "cursor-shape default" &&
      (hypRow.splitOn "hp : p").length == 2) s!"{log.filter (·.startsWith "cursor-shape")} {hypRow}"
    -- 9. a motion word (kind 5) decodes to `.drag`/`.none`; dropped beside a button
    -- drag; one event per new cell; a motion then a tick 600 ms later asks for the hover
    let cw := 10
    let ch := 20
    let mv := Mouse.decode cw ch #[(29 : UInt32), 85, 25]
    check "mouse: motion decodes to drag/none" (mv.size == 1 && mv[0]!.kind == .drag &&
      mv[0]!.button == .none && mv[0]!.col == 8 && mv[0]!.row == 1) s!"{mv.size}"
    let dg := Mouse.decode cw ch #[(2 : UInt32), 85, 25, 29, 85, 25]
    check "mouse: motion dropped during a button drag" (dg.size == 1 && dg[0]!.button == .left)
        s!"{dg.size}"
    let m1 := mv[0]!
    let (k1, l1) := Mouse.dedupMotion none #[m1, m1, { m1 with col := 9 }]
    let (k2, _) := Mouse.dedupMotion l1 #[{ m1 with col := 9 }]
    check "mouse: motion once per cell" (k1.size == 2 && k2.size == 0) s!"{k1.size} {k2.size}"
    let hr ← Stub.new 100 20
    let hb := Stub.backend hr
    let hs := stateOf "def double (n : Nat) := n + n" 100 20
    hr.mouseRef.set #[{ m1 with col := State.textLeft + 5, row := 0 }]
    let some sh ← step hb {} { st := hs } | check "hover step" false ""; return
    let (st, _) := State.updateCore sh.st (.tick (sh.st.nowMs + 600))
    check "mouse: resting pointer asks for the hover"
      (sh.st.mouseRest?.isSome && st.navReq?.any (·.kind == .hover)) s!"{sh.st.mouseRest?.isSome}"
    -- 10. zoom keeps the side panes' pixel width (fewer columns), back on reset
    let zr ← Stub.new 120 30
    let zb := Stub.backend zr
    let zs := { stateOf "z" 120 30 with prefs := { sidebar := true, infoview := true } }
    let l0 := layout zs
    zr.events.set #[ctrlKey (.char '='), ctrlKey (.char '=')]
    let some sh ← step zb {} { st := zs } | check "zoom panes step" false ""; return
    let l1 := layout sh.st
    check "zoom: side panes shrink in columns with the editor"
      (sh.fontPx == 14 && l1.sidebar.w < l0.sidebar.w && l1.infoview.w < l0.infoview.w &&
       sh.st.prefs.sidebarWidth == 24 && sh.st.prefs.infoWidth == 34)  -- 12 → 14
      s!"{l0.sidebar.w}/{l0.infoview.w} -> {l1.sidebar.w}/{l1.infoview.w} {sh.st.cols} \
            {repr sh.st.prefs}"
    zr.events.set #[.app (.command .zoomReset)]  -- View ▸ Reset Zoom (no key on macOS)
    let some sh ← step zb {} sh | check "zoom panes reset" false ""; return
    check "zoom: reset restores the pane widths" (sh.st.prefs.sidebarWidth == 28 &&
      sh.st.prefs.infoWidth == 40 && (layout sh.st).sidebar.w == l0.sidebar.w)
      s!"{repr sh.st.prefs}"
    -- 11. definition targets in `.lake/` (Lake packages) or outside the root are
    -- read-only; a dirty read-only tab never gets a recovery copy
    let root : System.FilePath := "/w/proj"
    check "read-only: files under the root's .lake packages are read-only"
      (EngineBridge.readOnlyTarget root "/w/proj/.lake/packages/mathlib/Mathlib/X.lean" &&
       EngineBridge.readOnlyTarget root "/w/proj/sub/.lake/build/Y.lean" &&
       EngineBridge.readOnlyTarget root "/w/other/Z.lean" &&
       EngineBridge.readOnlyTarget root "/w/projX/Z.lean" &&
       !EngineBridge.readOnlyTarget root "/w/proj/Proj/A.lean" &&
       !EngineBridge.readOnlyTarget root "/w/proj/my.lake/A.lean") ""
    let lib := tmp / "Lib.lean"
    IO.FS.writeFile lib "def l := 1\n"
    let ls0 ← initialState #[lib] "" 60 12
    let ld := ls0.cur
    let ld' : EditorDoc := { ld with readOnly := true, doc := { ld.doc with dirty := true } }
    let ls := { ls0 with docs := ls0.docs.set! ls0.active ld' }
    let rr ← Stub.new 60 12
    let some _ ← step (Stub.backend rr) {} { st := ls, recoveryMs := 0, recoverDue := some 0 }
      | check "read-only recovery step" false ""; return
    let libCopy := (← Ideil.Project.Recovery.path? lib).getD (lib.toString ++ ".none")
    check "recovery: never for a read-only tab" (!(← libCopy.pathExists)) ""
    -- 12. F2 with the external engine asks for the name as with the others (the language server
    -- renames)
    let (es, _) :=
      ({ stateOf "def double := 1" 80 20 with engineLabel := "external idle" }.setCursorAt
        ⟨0, 5⟩).renameCmd
    check "rename: the external engine gets the name prompt"
      (es.overlay.isSome && es.message != "Not available with the external engine") es.message
    -- 13. decorations: two tabs (the second active), F9 at 100x30 with the GUI theme
    let fb := tmp / "b.lean"
    IO.FS.writeFile fb "def b := 2\n"
    let ds0 ← initialState #[file, fb] "" 100 30
    let ds := { ds0 with isGui := true, theme := Theme.gui, active := 1 }.ensureVisible
    let dr ← Stub.new 100 30
    let dbk := Stub.backend dr
    -- Toggle Infoview (Cmd-Shift-Enter in the macOS app; F9 is the terminal's)
    dr.events.set #[.key .enter { ctrl := true, shift := true, cmd := true }]
    let some sh ← step dbk {} { st := ds } | check "deco step" false ""; return
    let log ← Stub.take dr
    let decos := log.filter (·.startsWith "deco ")
    let lt := layout sh.st
    let lbl := ((sh.st.tabBarItems lt.tabBar.w).2.2.find? (·.1 == 1)).map fun (_, dx, l) =>
      (lt.tabBar.x + dx, Ideil.Term.listWidth l.toList)
    let pieces := decos.filter (·.startsWith "deco hline 0 ") |>.filter
        (·.endsWith "bottom rgb 71 71 71")
    let gapOk := match lbl, pieces[0]?, pieces[1]? with
      | some (x, w), some p0, some p1 =>
        p0.startsWith s!"deco hline 0 {lt.tabBar.x} {x - lt.tabBar.x} " &&
        p1.startsWith s!"deco hline 0 {x + w} "
      | _, _, _ => false
    check "deco: infoview vline at column 60 on its left edge"
      (sh.st.showGoals &&
          decos.any (fun d => d.startsWith "deco vline 60 0 " && (d.splitOn " left ").length == 2))
      s!"{decos}"
    check "deco: tab bar line in two pieces around the active label"
        (pieces.size == 2 && gapOk)
      s!"{lbl} {pieces}"
    check "deco: the active tab is a box with rounded top corners"
      ((decos.filter fun d => d.startsWith "deco box " && d.endsWith " r6 top").size == 1 &&
       log.contains "deco clear") s!"{decos}"
    check "deco: the border column is a blank cell in the GUI"
      (log.any (·.startsWith "run 60 5 \" \"")) s!"{log.filter (·.startsWith "run 60 ")}"
    let some _ ← step dbk {} sh | check "deco step 2" false ""; return
    let log2 ← Stub.take dr
    check "deco: an identical frame sends no decorations" (!log2.any (·.startsWith "deco"))
        s!"{log2}"
    -- 8. the smoke demo on the stub: keys, title with •, α, close + Ctrl-Q confirm
    let dfile := tmp / "ok.lean"
    IO.FS.writeFile dfile "theorem t : True := by\n  trivial\n"
    let dr ← Stub.new 120 30
    -- The built-in `IDEIL_GUI_DEMO` script on a fake clock (100 ms per `pollInput`), the close
    -- button pressed once its steps are done
    let clock ← IO.mkRef 0
    let demoSteps := (Script.parse Script.demo).toOption.getD #[]
    let db ← Script.wrap (Stub.backend dr) (demoSteps.push .quit)
      { now := clock.modifyGet fun t => (t, t + 100) }
    let st ← initialState #[dfile] "" 120 30
    -- (no recovery copies kept: the close button asks, which the demo's close + confirm needs)
    let mut dsh : Shell :=
      { st := { st with prefs := { st.prefs with sidebar := true }, backupsOn := false } }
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
    check "demo: zoom in and out reload the font"
        (seen.contains "font 13" && seen.contains "font 12" &&
      dsh.fontPx == 12) s!"{seen.filter (·.startsWith "font")}"
    check "demo: title shows dirty" (seen.contains "title ok.lean • — IDEiL")
        s!"{seen.filter (·.startsWith "title")}"
    check "demo: α typed, infoview and sidebar shown, palette closed" (
      (dsh.st.buf.lines.any fun l => (l.splitOn "GUI: α").length > 1) && dsh.st.showGoals &&
      -- the quit dialog may be up
      dsh.st.prefs.sidebar && (dsh.st.overlay.isNone || dsh.st.dialog?.isSome))
      s!"{dsh.st.buf.lines}"
    -- 14. script driver: every step kind parses; on the stub the wrapper injects the events,
    -- honours `wait`, resizes, logs the shot, and the quit becomes the close button
    let src :=
        "# all step kinds\nwait 300\nkey C-s\nkey <F9>\nkey S-F10\nkey A-Grave\nkey Enter\nkey \
              Esc\n\
              key C-=\nkey C-Home\ntype a \\b\nmouse press 3 4 left 2\nmouse release 3 4\nmouse \
              drag 5 4 \
              right\n\
              mouse wheel 1 2 -3\nmove 7 8\nresize 90 20\nshot /tmp/x.png\nquit\n"
    match Script.parse src with
    | .error e => check "script: parses every step kind" false e
    | .ok steps =>
      check "script: parses every step kind" (steps.size == 18 &&
        steps[0]? == some (.wait 300) && steps[1]? ==
        some (.input #[.key (.ctrl 's') { ctrl := true }]) &&
        steps[3]? == some (.input #[.key (.fn 10) { shift := true }]) &&
        steps[4]? == some (.input #[.key (.char '`') { alt := true }]) &&
        steps[7]? == some (.input #[.key (.char '=') { ctrl := true }]) &&
        steps[8]? == some (.input #[.key .ctrlHome { ctrl := true }]) &&
        steps[14]? == some (.move 7 8) && steps[15]? == some (.resize 90 20) &&
        steps[16]? == some (.shot "/tmp/x.png") && steps[17]? == some .quit) s!"{repr steps}"
      let sr ← Stub.new 80 24
      let clk ← IO.mkRef 0
      let sb ← Script.wrap (Stub.backend sr) steps
        { now := clk.get, shot := fun p => sr.log.modify (·.push s!"shot {p}"),
          resize := fun c r => sr.sizeRef.set (c, r) }
      let e0 ← sb.pollInput
      sb.endFrame
      clk.set 299
      let e1 ← sb.pollInput
      sb.endFrame
      clk.set 300
      let e2 ← sb.pollInput   -- keys, text, mouse, move; then the resize ends the frame
      sb.endFrame
      let e3 ← sb.pollInput   -- the shot (no event injected this frame), taken in this endFrame
      sb.endFrame
      let c3 ← sb.shouldClose
      let e4 ← sb.pollInput   -- quit
      let c4 ← sb.shouldClose
      let ms := e2.filterMap fun | .mouse m => some (m.kind, m.button, m.col, m.row) | _ => none
      check "script: wait holds the steps until the clock reaches it"
          (e0.isEmpty && e1.isEmpty) ""
      check "script: key/type/mouse/move events in one frame" (
        e2.contains (.key (.fn 9) {}) && e2.contains (.key .esc {}) &&
        e2.contains (.key .enter {}) &&
        e2.contains (.key (.char '\\') {}) && e2.contains (.key (.char 'b') {}) &&
        ms == #[(.press, .left, 3, 4), (.release, .left, 3, 4), (.press, .left, 3, 4),
          (.release, .left, 3, 4),
          (.drag, .right, 5, 4), (.wheelUp, .none, 1, 2), (.wheelUp, .none, 1, 2),
          (.wheelUp, .none, 1, 2),
          (.drag, .none, 7, 8)]) s!"{repr e2}"
      check "script: resize and pointer"
          ((← sr.sizeRef.get) == (90, 20) && (← sb.pointer) == some (7, 8)) ""
      let log ← Stub.take sr
      check "script: the shot is logged in its own frame, before its end"
        (e3.isEmpty && log.contains "shot /tmp/x.png" &&
         log.idxOf "shot /tmp/x.png" + 2 == log.size) s!"{log}"
      check "script: quit presses the close button once"
          (!c3 && e4.isEmpty && c4 && !(← sb.shouldClose)) ""
    -- 14. context menu on the stub: a right press opens it (deco box around it), the hand
    -- over it, motion moves the selection
    let cmr ← Stub.new 100 30
    let cmb := Stub.backend cmr
    let cms := { stateOf "def foo := 1\nfoo" 100 30 with isGui := true, theme := Theme.gui }
    let cx := (layout cms).text.x + 1
    cmr.events.set #[.mouse { kind := .press, button := .right, col := cx, row := 1 },
      .mouse { kind := .release, button := .right, col := cx, row := 1 }]
    let some csh ← step cmb {} { st := cms } | check "context menu step" false ""; return
    let menu? := match csh.st.overlay with | some (.contextMenu m) => some m | _ => none
    let log ← Stub.take cmr
    match menu? with
    | none => check "context menu: right press opens it" false s!"{repr csh.st.overlay}"
    | some m =>
      let r := m.rect
      check "context menu: right press opens it"
          (r.y == 2 && m.items.any (·.title == "Go to Definition")) s!"{repr r}"
      check "context menu: a rounded deco box around it"
        (log.contains s!"deco box {r.x} {r.y} {r.w} {r.h} rgb 71 71 71 r6 all")
            s!"{log.filter (·.startsWith "deco")}"
      cmr.pointerRef.set (some (r.x + 2, r.y + 1))
      cmr.events.set #[.mouse { kind := .drag, button := .none, col := r.x + 2, row := r.y + 3 }]
      let some csh ← step cmb {} csh | check "context menu motion step" false ""; return
      let log ← Stub.take cmr
      check "context menu: pointing hand over it" (log.contains "cursor-shape pointing-hand")
        s!"{log.filter (·.startsWith "cursor-shape")}"
      let sel := match csh.st.overlay with | some (.contextMenu m) => m.sel | _ => 99
      check "context menu: motion moves the selection" (sel == 3) s!"{sel}"
      cmr.events.set #[.key .esc {}]
      let some csh ← step cmb {} csh | check "context menu esc step" false ""; return
      let log ← Stub.take cmr
      check "context menu: Esc closes it, the box goes" (csh.st.overlay.isNone &&
        !log.any (·.startsWith s!"deco box {r.x} {r.y} ")) s!"{log.filter (·.startsWith "deco")}"
    -- 15. terminal output reaches the panel cells; the cursor sits in the body. The shell
    -- itself is not started here (the pty scenarios 61-63 do): the spawn is answered by hand.
    let tr3 ← Stub.new 100 30
    let tb3 := Stub.backend tr3
    let ts0 := { stateOf "def a := 1" 100 30 with isGui := true, theme := Theme.gui }
    let (ts1, tc1) := update ts0 (.key (.char '`') { ctrl := true })
    let spawned := tc1.any fun | .io (.spawnShell 1 _ _ _) => true | _ => false
    let (ts2, _) := update ts1 (.app (.ptySpawned 1 true ""))
    tr3.events.set #[.app (.ptyOutput 1 ⟨"hello-term\r\n$ ".toUTF8⟩)]
    let some tsh ← step tb3 {} { st := ts2 } | check "terminal step" false ""; return
    let body := Terminal.bodyRect (layout tsh.st)
    let log ← Stub.take tr3
    let hasRun := log.any fun l =>
        l.startsWith s!"run {body.x} {body.y} " && (l.splitOn "hello-term").length > 1
    check "terminal: Ctrl-` spawns, output drawn in the panel body" (spawned && hasRun)
      s!"{body.x} {body.y} {log.filter (·.startsWith "run")}"
    check "terminal: the cursor after the prompt"
        (log.contains s!"cursor {body.x + 2} {body.y + 1}")
      s!"{log.filter (·.startsWith "cursor")}"
    -- 16. the GUI's start theme is `Theme.ofSpec darkPlusGui` (darkPlus + the GUI
    -- overlay); its frame and the stub's draw log are the ones `Theme.gui` gave
    let gs := { stateOf "theorem t : True := trivial -- c\n#check t\n" 100 30 with isGui := true }
    -- The GUI starts in Dark 2026; Dark+ (`darkPlusGui`) still draws as `Theme.gui` did
    let g26 := gs.initTheme {}
    check "theme: GUI start spec is Dark 2026" (g26.themeSpec == .dark2026) ""
    let gNew := gs.setTheme .darkPlusGui
    let gOld := { gs with theme := Theme.gui }
    check "theme: GUI start spec = darkPlus + gui overlay" (gNew.themeSpec == .darkPlusGui &&
      ThemeSpec.darkPlus.overlay ThemeSpec.guiOverlay == .darkPlusGui) ""
    let fr (s : State) := render s.prepareFrame 100 30
    -- the cursor line's outline takes `editor.currentLineBorder` (Dark+'s `#282828`), and the
    -- hand-built `Theme.gui`, which has no slots, the line's own colour, the same `#282828`; its
    -- left edge is on the text's edge in that colour too, so the two frames are the same
    check "theme: GUI frame identical to Theme.gui's, the outline's edges included"
      ((fr gNew).cells == (fr gOld).cells && (fr gNew).decos == (fr gOld).decos)
      s!"{repr ((fr gNew).decos.zip (fr gOld).decos |>.filter fun (x, y) => x != y)}"
    let logOf (s : State) : IO (Array String) := do
      let tr ← Stub.new 100 30
      let some _ ← step (Stub.backend tr) {} { st := s } | return #["step failed"]
      Stub.take tr
    let lNew ← logOf gNew
    let lOld ← logOf gOld
    let logDiff := (lNew.zip lOld).filter fun (x, y) => x != y
    check "theme: GUI draw log identical to Theme.gui's, the outline's edges included"
      (lNew.size == lOld.size && logDiff.isEmpty) s!"{logDiff}"
    -- The outline's edges never carry `default` (a decoration at `default` is painted in the
    -- border line's colour): every built-in preset, the hand-built themes and a theme file that
    -- sets no colour at all (its editor background, line background and border all default)
    let colorOf : Deco → Color
      | .hline _ _ _ _ c _ | .vline _ _ _ _ c _ | .box _ _ _ _ c _ _ | .boxFill _ _ _ _ c _ => c
    let outline (s : State) : Array Deco :=
      let ty := (layout s.prepareFrame).text.y
      (fr s).decos.filter fun
        | .hline r _ _ _ _ _ => r == ty
        | .vline _ r 1 _ _ _ => r == ty
        | _ => false
    let themes : Array (String × Theme) :=
      #[("Theme.gui", Theme.gui), ("Theme.dark", Theme.dark),
        ("a bare theme file", Theme.ofSpec { name := "Bare" } {})] ++
        ThemeSpec.presets.map fun sp => (sp.name, Theme.ofSpec sp {})
    let bad := themes.filterMap fun (n, t) =>
      let o := outline { gs with theme := t }
      if o.size ≥ 4 && o.all (colorOf · != .default) then none else some (n, repr o)
    check "theme: no cursor-line outline edge is left at default (every preset)" bad.isEmpty
      s!"{bad}"
    -- The backend's palette from the theme (stub: `palRef`): Dark 2026's clear colour
    -- #121314, text #BBBEBF, cursor #BBBEBF, line #2A2B2C, ANSI black #000000; Dark+ the former
    -- constants
    let palOf (s : State) : IO (Array (Array UInt32)) := do
      let tr ← Stub.new 100 30
      let some _ ← step (Stub.backend tr) {} { st := s } | return #[]
      tr.palRef.get
    let p26 ← palOf g26
    check "palette: Dark 2026 clear / text / cursor / line / ANSI from the theme"
      (p26.size == 1 && (p26[0]!.map Palette.hexOf).extract 0 5 ==
          #["#BBBEBF", "#121314", "#BBBEBF", "#2A2B2C", "#000000"] &&
        p26[0]!.size == 20) s!"{p26.map (·.map Palette.hexOf)}"
    check "palette: Dark+ keeps the former constants"
      ((← palOf gNew) == #[Palette.legacy] && (← palOf gOld) == #[Palette.legacy]) ""
    let (g26l, _) := Command.run .themeLight g26
    let tpl ← Stub.new 100 30
    let some sh26 ← step (Stub.backend tpl) {} { st := g26 } | check "palette step" false ""; return
    let some _ ← step (Stub.backend tpl) {} { sh26 with st := g26l }
      | check "palette step 2" false ""; return
    check "palette: a theme change sends the new palette once"
      ((← tpl.palRef.get).map (·.getD 1 0 |> Palette.hexOf) == #["#121314", "#FFFFFF"])
          s!"{(← tpl.palRef.get).map (·.map Palette.hexOf)}"
    -- live apply in the GUI: the light theme repaints everything (`Cmd.redraw` = `prev := none`)
    let (gl, gc) := Command.run .themeLight gNew
    check "theme: light in the GUI, full repaint" (gc == #[.redraw] &&
      (fr gl).cells[0]!.all (·.style.bg != .default)) ""
    -- 17. the error lens is in the GUI frame (and the stub's draw log) when on; the
    -- engine label's progress tag
    let ls := ({ stateOf "theorem t : 1 = 2 := by\n  skip\n" 100 30 with isGui := true }.initTheme
        {}).setDiagnostics
      #[{ start := ⟨1, 2⟩, stop := ⟨1, 6⟩, severity := .error, message :=
            "unsolved goals\n⊢ 1 = 2" }]
    let lensIn (s : State) : Bool := (((fr s).rowText 1).splitOn "unsolved goals").length == 2
    let lensLog ← logOf ls
    check "lens: in the GUI frame when on, absent when off"
        (lensIn ls && !lensIn { ls with errorLens := false }) ""
    check "lens: drawn by the GUI stub"
        (lensLog.any fun l => l.startsWith "run" && (l.splitOn "unsolved goals").length > 1)
      s!"{lensLog.filter (·.startsWith "run")}"
    check "label: progress tag L42" (EngineBridge.progressTagOf (some 41) false == " L42" &&
      EngineBridge.progressTagOf (some 41) true == "" && EngineBridge.progressTagOf none false ==
      "") ""
    -- 18. Ctrl-Shift-F (key F with Ctrl and Shift) opens the Find in Files box, drawn
    -- by the stub with its title
    let fevs := Keys.decodeEvents #[70 ||| Keys.ctrlBit ||| Keys.shiftBit]
    let trF := ← Stub.new 100 30
    trF.events.set fevs
    let some fsh ← step (Stub.backend trF) {}
        { st := { stateOf "def a := 1" 100 30 with isGui := true, theme := Theme.gui } }
      | check "find in files step" false ""; return
    let flog ← Stub.take trF
    let isBox := match fsh.st.overlay with
      | some (.quickPick q) => q.title == State.findInFilesPrompt | _ => false
    check "find in files: Ctrl-Shift-F opens the quick pick" (isBox && flog.any fun l =>
      l.startsWith "run" && (l.splitOn "Find in Files").length > 1)
      s!"{repr fevs} {flog.filter (·.startsWith "run")}"
    -- 19. coloured goal spans in the GUI frame and the stub's draw log (a run of its
    -- own for `Nat` in the function colour); a hand over a goal span
    let natSp : UISpan := { start := 0, stop := 3, kind := "const", name? := some "Nat" }
    let eh : UIHyp := { names := #["n", "m"], type := "Nat", typeSpans := #[#[natSp]] }
    let eg : UIGoals := { goals := #[{ type := "n = m", hyps := #[eh] }] }
    let es0 :=
        { stateOf "theorem t (n m : Nat) : n = m := by\n  \
              sorry\n" 100 30 with isGui := true }.initTheme {}
    let es := (es0.applyEngineUpdate { goals := some (eg, ⟨1, 2⟩) }).setShowGoals true
    let el := layout es
    let er := fr es
    let ey := el.infoview.y + 3
    let ex := el.infoview.x + 1 + 11
    let fnFg := (es.theme.token .function).fg
    check "Nat in the infoview frame in the function colour"
      (((er.rowText ey).splitOn "n m : Nat").length == 2 && (er.get ey ex).ch == 'N' &&
        (er.get ey ex).style.fg == fnFg) s!"{er.rowText ey}"
    let elog ← logOf es
    check "the GUI stub draws Nat as its own run"
      (elog.any fun l => l.startsWith s!"run {ex} {ey} \"Nat\"")
      s!"{elog.filter fun l => (l.splitOn "Nat").length > 1} {repr fnFg}"
    check "pointing hand over a goal span" (shapeAt es ex ey == .pointingHand &&
      shapeAt es (el.infoview.x + 3) ey == .default) ""
    -- 20. the lightbulb `✦` in the marker cell of the cursor line (drawn by the stub), and
    -- Ctrl-. (key 46, the period, with Ctrl; Cmd-. arrives the same way) opens the Quick Fix pick
    let tca : UICodeAction := { title := "Try this: exact Nat.add_comm a b", edits :=
      #[{ start := ⟨1, 2⟩, stop := ⟨1, 8⟩, newText := "exact Nat.add_comm a b" }] }
    let cs0 := { stateOf "theorem t : True := by\n  exact?\n" 100 30 with isGui := true }.initTheme
        {}
    let cs := (cs0.setBuf (cs0.buf.setCursor ⟨1, 0⟩)).modifyDoc fun d =>
        { d with codeActions := some (1, 0, #[tca]) }
    let cl := layout cs
    let cmk := cl.gutter.x + cl.gutter.w - 1
    let cfr := fr cs
    let clog ← logOf cs
    check "lightbulb ✦ in the GUI frame and drawn by the stub"
      ((cfr.get (cl.text.y + 1) cmk).ch == '✦' && clog.any fun l =>
          l.startsWith "run" && (l.splitOn "✦").length > 1)
      s!"{cfr.rowText (cl.text.y + 1)}"
    let trC ← Stub.new 100 30
    trC.events.set (Keys.decodeEvents #[46 ||| Keys.ctrlBit])
    let some csh ← step (Stub.backend trC) {} { st := cs } | check "quick fix step" false ""; return
    check "Ctrl-. opens the Quick Fix pick" (match csh.st.overlay with
      | some (.quickPick q) => q.title == CodeActions.pickTitle | _ => false) ""
    -- 21. a 140x40 GUI frame with the chrome on (as `IdeilGui.run` sets it): the
    -- breadcrumbs row, ` × ` tab labels, `⌖ ‖` in the infoview title, ` ⤢ ×` in the panel
    -- header, and `✓` in the gutter's leading cell from a `declStatus` update
    let ctext := "theorem fine : 1 + 1 = 2 := by\n  decide\n"
    let cd : EditorDoc := { buf := Buffer.ofString ctext, doc := { path := "/w/Ex.lean" } }
    let cd2 : EditorDoc := { buf := Buffer.ofString "x\n", doc := { path := "/w/B.lean" } }
    let u8s0 : State :=
        { docs := #[cd, cd2], cols := 140, rows := 40, isGui := true, tree :=
            { root := "/w", cwd := "/w" } }
    let u8s0 := { u8s0 with prefs :=
                              { u8s0.prefs with chrome := ChromePrefs.all true, infoview :=
                                                  true, sidebar := true } }
    let u8s0 := { u8s0 with build := { u8s0.build with visible := true } }
    let u8s0 := u8s0.initTheme {}
    let fine : UIDeclStatus :=
        { name := "fine", kind := "theorem", start := ⟨0, 0⟩, stop := ⟨1, 8⟩, sel :=
            ⟨0, 8⟩, status := .accomplished }
    let u8s := u8s0.applyEngineUpdate
        { path := some "/w/Ex.lean", declStatus :=
            some { decls := #[fine], text := (Buffer.ofString ctext).lines, complete := true,
                   run? := some 0 } }
    -- (an engine holds the file, confirmed this visit in the statuses' run and checks it again:
    -- the dash has one behind it)
    let u8s := LeanTests.Support.saidActive u8s fun d _ =>
      { engine := some (.busy, d.editGen), confirmed := some 0 }
    let ul := layout u8s
    let ufr := render u8s.prepareFrame 140 40
    check "breadcrumbs row in the GUI frame"
        (ul.breadcrumbs.h == 1 &&
          (ufr.rowText ul.breadcrumbs.y).startsWith
          (String.ofList (List.replicate ul.breadcrumbs.x ' ') ++ " Ex.lean"))
          s!"{ufr.rowText ul.breadcrumbs.y}"
    check "tab labels end in ×"
        (((ufr.rowText ul.tabBar.y).splitOn " Ex.lean × ").length == 2 &&
          ((ufr.rowText ul.tabBar.y).splitOn " B.lean × ").length == 2)
          s!"{ufr.rowText ul.tabBar.y}"
    check "⌖ ‖ in the infoview title"
        (((ufr.rowText ul.infoview.y).splitOn "Ex.lean:1:1  ⌖ ‖").length == 2)
        s!"{ufr.rowText ul.infoview.y}"
    check "⤢ × in the panel header"
        ((ufr.rowText ul.panel.y).trimAsciiEnd.toString.endsWith " ⤢ ×")
        s!"{ufr.rowText ul.panel.y}"
    check "– on the first line of a declaration no second checker has checked"
        ((ufr.get ul.text.y ul.gutter.x).ch == '–' && (ufr.get (ul.text.y + 1) ul.gutter.x).ch ==
          ' ') s!"{ufr.rowText ul.text.y}"
    let ulog ← logOf u8s
    check "the stub draws the – mark"
        (ulog.any fun l => l.startsWith "run" && (l.splitOn "–").length > 1) ""
    check "a hand over the breadcrumbs"
        (shapeAt u8s (ul.breadcrumbs.x + 2) ul.breadcrumbs.y == .pointingHand) ""
    -- 22. the theme editor's picker on the stub: a hand over the hue strip, a press on
    -- hue cell 8 (120°) turns #569CD6 green (86 214 86) in the swatch run; the picker has a rounded
    -- deco box
    let tr ← Stub.new 120 40
    let tb := Stub.backend tr
    -- pinned Dark+
    let ts0 := ({ stateOf "theorem t : True := trivial\n" 120 40 with isGui := true }.initTheme
        {}).setTheme .darkPlusGui
    let ts := LeanTests.Support.withRecipe (Command.run .openThemeEditor ts0).1
    let ts := ts.select (.slot .tokKeyword .fg)
    let ts := (updateKey (updateKey ts .enter).1 .enter).1  -- the card, then the picker
    match ThemeEditor.pickerRect ts (layout ts) with
    | none => check "theme editor: picker open" false ""
    | some pr0 =>
      tr.pointerRef.set (some (pr0.x + 1 + 8, pr0.y + 1))
      tr.events.set #[.mouse
          { kind := .press, button := .left, col := pr0.x + 1 + 8, row := pr0.y + 1 },
        .mouse { kind := .release, button := .left, col := pr0.x + 1 + 8, row := pr0.y + 1 }]
      let some tsh ← step tb {} { st := ts } | check "theme editor step" false ""; return
      let some tsh ← step tb {} tsh | check "theme editor step 2" false ""; return
      let log ← Stub.take tr
      check "theme editor: pointing hand over the hue strip"
          (log.contains "cursor-shape pointing-hand")
        s!"{log.filter (·.startsWith "cursor-shape")}"
      check "theme editor: a press on a hue cell sets the colour"
        ((tsh.st.themeSpec.get .tokKeyword).fg == .rgb 86 214 86)
            s!"{repr (tsh.st.themeSpec.get .tokKeyword)}"
      check "theme editor: the swatch run turns green"
        (log.any fun l =>
            l.startsWith "run " && (l.splitOn "■").length > 1 &&
            (l.splitOn "fg=rgb 86 214 86 bg=rgb 86 214 86").length > 1)
        s!"{log.filter fun l => (l.splitOn "■").length > 1}"
      check "theme editor: rounded deco box around the picker"
        (log.any fun l => l.startsWith s!"deco box {pr0.x} {pr0.y} {pr0.w} {pr0.h} ")
            s!"{log.filter (·.startsWith "deco box")}"

end GuiFeatures
