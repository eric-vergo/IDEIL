import IdeilGui.Render
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import IdeilGui.Mouse
import LeanTests.GuiFeatures
import LeanTests.FAFixes
import LeanTests.U3Menus
import LeanTests.F1Fixes
import LeanTests.F2Fixes
import LeanTests.F3Fixes
import LeanTests.F4Fixes
import LeanTests.F5Fixes
import LeanTests.FVFixes
import LeanTests.U9Bounds
import LeanTests.P1PickMouse
import LeanTests.W1Welcome
import LeanTests.C3Image
import LeanTests.C1Lang
import LeanTests.W3Mru
import LeanTests.C2Markdown
import LeanTests.C4Split
import LeanTests.W2Session
import LeanTests.W5ThemeMouse
import LeanTests.F1Round4
import LeanTests.F2Round4
import LeanTests.B3Web
import LeanTests.B8Web  -- round 5 B8
import LeanTests.V1Pixel  -- round 5 V1
import LeanTests.V3Chrome  -- round 5 V3
import LeanTests.V4Polish  -- round 5 V4
import LeanTests.V5Polish  -- round 5 V5
import LeanTests.V6Pages  -- round 5 V6
import LeanTests.V7Polish  -- round 5 V7
import LeanTests.V2Theme  -- round 5 V2
import LeanTests.B1Blueprint
import LeanTests.B4Docs
import LeanTests.B6Scratch
import LeanTests.M1Dialogs
import LeanTests.M2Mouse
import LeanTests.M3Menus
import LeanTests.F3Round4
import LeanTests.FRound4
import LeanTests.FVRound4
import LeanTests.B5Sorries
import LeanTests.B7Ready
import LeanTests.B9Fresh  -- round 5 B9
import LeanTests.F12Round5  -- round 5 F-12
import LeanTests.F3Round5  -- round 5 F-3
import LeanTests.R6M1Math
import LeanTests.R6M2Math
import LeanTests.R6F1Fixes
import LeanTests.R6S5Resident
import LeanTests.O1Outline
import LeanTests.T1Coverage  -- WP5-T1
import LeanTests.T1bHarness  -- WP5-T1b
import LeanTests.R6A3Regex  -- round 6 A3
import LeanTests.R6A3Find  -- round 6 A3
import LeanTests.R6A4Resize  -- round 6 A4
import LeanTests.R6A1bLogo  -- round 6 A1b
import LeanTests.R6D1Help  -- round 6 D1

/-! GUI slice tests on the recording backend (no window). Run: `lake exe ideil-gui-test`. -/

open Ideil.Core Ideil.Term Ideil.UI IdeilGui

structure Result where
  passed : Nat := 0
  failed : Nat := 0

def check (r : IO.Ref Result) (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
  if ok then r.modify fun x => { x with passed := x.passed + 1 }
  else
    r.modify fun x => { x with failed := x.failed + 1 }
    IO.eprintln s!"FAIL: {name}{if detail.isEmpty then "" else "\n  " ++ detail}"

def runs (log : Array String) : Array String := log.filter (·.startsWith "run ")

/-- Rows touched by `run` lines. -/
def runRows (log : Array String) : List Nat :=
  ((runs log).toList.filterMap fun l => ((l.splitOn " ").getD 2 "").toNat?).eraseDups

def stateOf (text : String) (cols rows : Nat) : State :=
  (State.ofDoc { buf := Buffer.ofString text } cols rows).ensureVisible

def typeStr (s : State) (t : String) : State :=
  t.toList.foldl (fun s c => (updateKey s (.char c)).1) s

def main : IO UInt32 := do
  let r ← IO.mkRef ({} : Result)
  Ideil.Project.Config.disabled.set true  -- WP3-U9: never the user's ~/.config/ideil/config
  Ideil.Project.Tree.recentDisabled.set true  -- F (QA6-506): nor its recent list
  Ideil.Project.ThemeFile.disabled.set true  -- F (QA6-506): nor its theme.conf
  Ideil.Project.Session.disabled.set true  -- round 4 W2: nor its sessions/
  Ideil.Project.ScratchFile.disabled.set true  -- round 4 B6: nor its scratch history
  Ideil.Project.BlueprintCache.disabled.set true  -- round 5 B9: nor blueprint fingerprint records
  let red : Style := { fg := Color.red }
  -- 1. runs of equal style are merged; eol fills the rest of the row
  let scr := ((Screen.blank 10 2).putStr 0 0 "abc" red).putStr 0 3 "de"
  let rec_ ← Stub.new 10 2
  let b := Stub.backend rec_
  frame b none scr
  let log ← Stub.take rec_
  let want := #["begin", "run 0 0 \"abc\" fg=std 1", "run 3 0 \"de\"", "run 5 0 \"     \"",
    "run 0 1 \"          \"", "deco clear", "image clear", "ui clear", "end"]  -- F-A (QA6-A12): a full repaint clears decorations (C3: and images; V1: the chrome)
  check r "full frame: runs merged per style" (log == want) s!"{log}"
  -- reverse/bold are part of the style key
  let scr2 := (scr.putStr 1 0 "xy" { reverse := true }).putStr 1 2 "z" { reverse := true, bold := true }
  let got := ((plan none scr2).toList.take 6).drop 3
  check r "style split" (got ==
    [.run 0 1 "xy" { reverse := true }, .run 2 1 "z" { reverse := true, bold := true },
     .run 3 1 "       " {}]) s!"{repr got}"
  -- 2. a rendered editor state: gutter, text, status bar, cursor
  let st := stateOf "def x := 1\ntheorem t : True := trivial" 60 12
  let s1 := render st 60 12
  frame b none s1
  let log ← Stub.take rec_
  let col := State.textLeft
  check r "cursor placed at text start" (log.contains s!"cursor {col} 0") s!"{log}"
  check r "all rows painted on first frame" (runRows log == (List.range 12)) s!"{runRows log}"
  check r "text drawn" ((runs log).any (fun l => (l.splitOn "def x := 1").length > 1))
  check r "status bar is reverse" ((runs log).any fun l => l.startsWith "run 0 11 " && l.endsWith "reverse")
  -- P3: after `prepareFrame` the keyword is its own run with the Dark+ keyword colour, bold
  let sHl := (stateOf "theorem t : True := trivial -- c" 60 12).prepareFrame
  frame b none (render sHl 60 12)
  let log ← Stub.take rec_
  check r "highlight: theorem keyword fg + bold"
    (log.contains s!"run {col} 0 \"theorem\" fg=rgb 86 156 214 bold") s!"{log}"
  check r "highlight: comment italic green"
    ((runs log).any fun l => (l.splitOn "\"-- c\" fg=rgb 106 153 85").length > 1 && l.endsWith "italic") s!"{log}"
  -- 3. second frame after typing: only dirty cells
  let (st2, _) := updateKey st (.char 'q')
  let s2 := render st2 60 12
  frame b (some s1) s2
  let log ← Stub.take rec_
  let dirtyRows := (List.range 12).filter fun i => s1.cells[i]! != s2.cells[i]!
  check r "second frame: only changed rows" (runRows log == dirtyRows) s!"{runRows log} vs {dirtyRows}"
  check r "second frame: row 0 redraws from the edit" ((runs log).any fun l => l.startsWith s!"run {col} 0 \"q")
    s!"{log}"
  check r "second frame: cursor moved" (log.contains s!"cursor {col + 1} 0")
  frame b (some s2) s2
  check r "unchanged frame: no runs" ((runs (← Stub.take rec_)).isEmpty)
  -- 4. resize and lost canvas repaint everything
  let s3 := render st2 70 14
  frame b (some s2) s3
  check r "resize: full repaint" (runRows (← Stub.take rec_) == List.range 14)
  rec_.lostRef.set true
  frame b (some s3) s3
  let log ← Stub.take rec_
  check r "lost canvas: full repaint" (log[0]? == some "begin lost" && runRows log == List.range 14)
  -- 5. key decoding
  let ctrl := Keys.ctrlBit
  let ch (c : Char) := Keys.charBit ||| c.toNat.toUInt32
  let keys := Keys.decode #[265, 264, 263, 262, 257, 259, 261, 268, 269, 266, 267, 290, 256, 258,
    ctrl ||| 83, ch 'a', ch 'é', ch '∀', ctrl ||| ch 's', 65, ctrl ||| 268, 340]
  check r "key map" (keys == #[.up, .down, .left, .right, .enter, .backspace, .delete, .home, .endKey,
    .pageUp, .pageDown, .fn 1, .esc, .tab, .ctrl 's', .char 'a', .char 'é', .char '∀', .ctrlHome])
    s!"{repr keys}"
  -- 6. the loop on the stub: keys reach the reducer, resize reaches the state, quit ends it
  let lr ← Stub.new 60 12
  let lb := Stub.backend lr
  lr.keys.set #[.char 'h', .char 'i', .enter]
  let some sh ← step lb {} { st := stateOf "" 60 12 } | check r "loop step" false; return 1
  check r "loop: typed text" (sh.st.buf.lines == #["hi", ""]) s!"{sh.st.buf.lines}"
  -- typing marks the buffer dirty, which retitles the window before the frame (WP2-C; the GUI's
  -- own `name • — IDEiL` format since WP2-P8)
  let log ← Stub.take lr
  check r "loop: title follows dirty" (log.contains "title untitled.lean • — IDEiL") s!"{log}"
  let log := log.filter (!·.startsWith "title ")
  check r "loop: one frame presented" (log[0]? == some "begin" && log.back? == some "end")
  lr.sizeRef.set (80, 20)
  let some sh ← step lb {} sh | check r "loop resize" false; return 1
  check r "loop: resize" (sh.st.cols == 80 && sh.st.rows == 20 && runRows (← Stub.take lr) == List.range 20)
  lr.keys.set #[.fn 9]
  let some sh ← step lb {} sh | check r "loop goals" false; return 1
  check r "loop: F9 toggles goals" sh.st.showGoals
  let log ← Stub.take lr
  check r "loop: F9 shows the infoview's Tactic state" ((runs log).any fun l =>
    (l.splitOn "Tactic state").length > 1) s!"{log}"
  -- WP2-P1: F1 draws the palette box, typing filters, Enter runs the command
  let _ ← Stub.take lr
  lr.keys.set #[.fn 1]
  let some sh ← step lb {} sh | check r "palette step" false; return 1
  let log ← Stub.take lr
  check r "loop: F1 draws the palette" ((runs log).any fun l => (l.splitOn QuickPick.commandsTitle).length > 1)
    s!"{log}"
  lr.keys.set ("toggle infov".toList.map Key.char).toArray
  let some sh ← step lb {} sh | check r "palette filter step" false; return 1
  let log ← Stub.take lr
  check r "loop: typing filters" (((runs log).any fun l => (l.splitOn "Lean: Toggle Infoview").length > 1) &&
    !((runs log).any fun l => (l.splitOn "File: Save").length > 1)) s!"{log}"
  lr.keys.set #[.enter]
  let some sh ← step lb {} sh | check r "palette enter step" false; return 1
  check r "loop: Enter runs the command" (!sh.st.showGoals && sh.st.overlay.isNone)
  -- WP2-P4: Ctrl-F draws the find bar; F10 shows the panel's Problems tab
  let _ ← Stub.take lr
  lr.keys.set #[.ctrl 'f']
  let some sh ← step lb {} sh | check r "find step" false; return 1
  let log ← Stub.take lr
  check r "loop: Ctrl-F draws the find bar" (sh.st.find?.isSome &&
    (runs log).any fun l => (l.splitOn "Find:").length > 1) s!"{log}"
  lr.keys.set #[.esc, .fn 10]
  let some sh ← step lb {} sh | check r "problems step" false; return 1
  let log ← Stub.take lr
  check r "loop: F10 shows the problems panel" (sh.st.find?.isNone && sh.st.build.visible &&
    (runs log).any fun l => (l.splitOn "[Problems (0)]").length > 1) s!"{log}"
  lr.keys.set #[.ctrl 'q', .ctrl 'q']
  let quit ← step lb {} sh
  check r "loop: quit (dirty buffer, confirmed)" quit.isNone
  -- WP2-P5: in the focused infoview, Down then Enter collapses the first goal
  -- F1b (QA5-09): the infoview auto-shows only when the editor keeps 60 columns: 100 wide
  let ir ← Stub.new 100 20
  let ib := Stub.backend ir
  let hp : UIHyp := { names := #["hp"], type := "p" }
  let g : UIGoals := { goals := #[{ userName? := some "left", type := "p", hyps := #[hp] }] }
  let s0 := ((stateOf "theorem t : p := by\n  exact hp\n" 100 20).applyEngineUpdate
    { goals := some (g, ⟨1, 2⟩) })
  ir.keys.set #[.fn 6, .down, .enter]
  let some sh ← step ib {} { st := s0 } | check r "infoview step" false; return 1
  let log ← Stub.take ir
  check r "infoview: auto-shown, Enter collapses the goal" (sh.st.showGoals &&
    sh.st.cur.info.isCollapsed (.goal 0) &&
    (runs log).any fun l => (l.splitOn "▸").length > 1) s!"{log}"
  -- 7. WP2-A: modifiers, mouse, resize/close events, platform calls
  let evs := Keys.decodeEvents #[263 ||| Keys.shiftBit, 262 ||| Keys.altBit, ch 'x' ||| Keys.altBit]
  check r "key mods" (evs == #[.key .left { shift := true }, .key .right { alt := true }, .key (.char 'x')])
    s!"{repr evs}"
  -- press left at (25, 45) px with Shift, drag with Cmd, wheel down; a partial trailing event
  let ms := Mouse.decode 10 20 #[(32 : UInt32), 25, 45, 2 + 8 + 64, 100, 0, 4 + 24, 0, 0, 1]
  check r "mouse decode" (ms == #[
    { kind := .press, button := .left, col := 2, row := 2, mods := { shift := true } },
    { kind := .drag, button := .right, col := 10, row := 0, mods := { ctrl := true } },
    { kind := .wheelDown, button := .none, col := 0, row := 0 }]) s!"{repr ms}"
  let mr ← Stub.new 60 12
  let mb := Stub.backend mr
  mr.mouseRef.set #[{ kind := .press, col := 7, row := 1 }]
  mr.events.set #[.resize 70 15]
  mr.sizeRef.set (70, 15)
  let some sh ← step mb {} { st := typeStr (stateOf "" 60 12) "ab" } | check r "event step" false; return 1
  check r "step: resize event" (sh.st.cols == 70 && sh.st.rows == 15 && runRows (← Stub.take mr) == List.range 15)
  check r "step: click counted" (sh.lastClick.map (·.2.2.2) == some 1)
  mr.mouseRef.set #[{ kind := .press, col := 7, row := 1 }]
  let some sh ← step mb {} sh | check r "double click step" false; return 1
  check r "step: double click" (sh.lastClick.map (·.2.2.2) == some 2)
  mr.closeRef.set true
  let some sh ← step mb {} sh | check r "close asks" false; return 1
  check r "step: close on dirty asks" (sh.st.mode == .confirmQuit && sh.st.message == sh.st.quitPromptFor)
  let some sh ← step mb {} sh | check r "close edge" false; return 1
  check r "step: close is edge-triggered" (sh.st.mode == .confirmQuit)
  mr.closeRef.set true
  let quit ← step mb {} sh
  check r "step: second close quits" quit.isNone
  let _ ← Stub.take mr
  let sh ← runCmds {} (platformOf mb) sh #[.setTitle "a.lean • IDEiL", .setClipboard "x y"]
  let log ← Stub.take mr
  -- WP2-P8: the GUI titles the window itself (`guiTitle`), the terminal-format command is dropped
  check r "title command dropped, clipboard in log" (log == #["clip set \"x y\""]) s!"{log}"
  mr.clipRef.set (some "pasted")
  let sh ← runCmds {} (platformOf mb) { sh with st := { sh.st with mode := .normal, overlay := none } } #[.requestPaste]  -- M1: the quit dialog closed
  check r "requestPaste inserts clipboard" (sh.st.buf.lines == #["abpasted"] && sh.changed)
    s!"{sh.st.buf.lines}"
  -- WP2-C: `.openFile` from the loop opens a tab; the tab bar takes row 0
  let tmp ← IO.FS.createTempDir
  let other := tmp / "other.lean"
  IO.FS.writeFile other "def other := 1\n"
  let or_ ← Stub.new 60 12
  let ob := Stub.backend or_
  let sh0 : Shell := { st := stateOf "def a := 1" 60 12 }
  let some sh1 ← step ob {} sh0 | check r "openFile step" false; return 1
  let _ ← Stub.take or_
  let sh2 ← runCmds {} (platformOf ob) sh1 #[.openFile other]
  let some sh3 ← step ob {} sh2 | check r "openFile frame" false; return 1
  let log ← Stub.take or_
  check r "openFile: second tab active" (sh3.st.docs.size == 2 && sh3.st.active == 1 &&
    sh3.st.buf.lines == #["def other := 1"]) s!"{sh3.st.docs.size} {sh3.st.buf.lines}"
  check r "openFile: title" (log.contains "title other.lean — IDEiL") s!"{log}"
  check r "openFile: tab bar on row 0" ((runs log).any fun l =>
    (l.splitOn " ").getD 2 "" == "0" && (l.splitOn "other.lean").length > 1) s!"{log}"
  check r "openFile: text moves to row 1" ((runs log).any fun l =>
    -- P3: `def` and `1` are coloured runs of their own
    (l.splitOn " ").getD 2 "" == "1" && (l.splitOn " other := ").length > 1) s!"{log}"
  -- Ctrl-V with the stub clipboard pastes; without one the internal clipboard is used
  or_.clipRef.set (some "clip!")
  or_.keys.set #[.ctrl 'v']
  let some sh4 ← step ob {} sh3 | check r "paste step" false; return 1
  check r "ctrl-v pastes the platform clipboard" (sh4.st.buf.lines == #["clip!def other := 1"])
    s!"{sh4.st.buf.lines}"
  or_.clipRef.set none
  let sh5 ← runCmds {} (platformOf ob) { sh4 with st := { sh4.st with clipboard := "int" } } #[.requestPaste]
  check r "requestPaste falls back to the internal clipboard" (sh5.st.buf.lines == #["clip!intdef other := 1"])
    s!"{sh5.st.buf.lines}"
  IO.FS.removeDirAll tmp
  -- WP2-B: truecolour, 256-colour and italic reach the backend
  check r "styleStr rgb idx italic" (Stub.styleStr { fg := .rgb 1 2 3, bg := .idx 236, italic := true } ==
    "fg=rgb 1 2 3 bg=idx 236 italic" && Stub.styleStr { bold := true, italic := true, underline := true } ==
    "bold italic underline")
  let _ ← Stub.take rec_
  frame b none ((Screen.blank 4 1).putStr 0 0 "ab" { fg := .rgb 10 20 30, italic := true })
  let log ← Stub.take rec_
  check r "frame logs rgb italic" (log.contains "run 0 0 \"ab\" fg=rgb 10 20 30 italic") s!"{log}"
  -- WP2-D: a wide glyph's blank continuation run is drawn before the glyph that overhangs it
  let wp := plan none ((Screen.blank 4 1).putStr 0 1 "漢" red)
  check r "wide glyph plan order" (wp.toList.take 4 ==
    [.run 0 0 " " {}, .run 2 0 " " red, .run 1 0 "漢" red, .run 3 0 " " {}]) s!"{repr wp}"
  -- WP2-P2b: `\alpha` typed through the loop: underlined while pending, `α` afterwards
  let ar ← Stub.new 60 12
  let ab := Stub.backend ar
  ar.keys.set ("\\alp".toList.map Key.char).toArray
  let some sa ← step ab {} { st := stateOf "" 60 12 } | check r "abbrev step" false; return 1
  let log ← Stub.take ar
  check r "loop: pending abbreviation underlined" ((runs log).any fun l =>
    (l.splitOn "alp\" fg=").length > 1 && (l.splitOn "underline").length > 1) s!"{runs log}"
  ar.keys.set ("ha".toList.map Key.char).toArray
  let some sa ← step ab {} sa | check r "abbrev step 2" false; return 1
  let log ← Stub.take ar
  check r "loop: \\alpha becomes α, no underline" (sa.st.buf.lines == #["α"] &&
    ((runs log).any fun l => (l.splitOn "\"α").length > 1) &&
    !((runs log).any fun l => (l.splitOn "underline").length > 1)) s!"{runs log}"
  -- WP2-P6: Ctrl-B shows the file tree (listed by a shell job), a click on a row opens the file
  let ttmp ← IO.FS.createTempDir
  IO.FS.createDirAll (ttmp / "sub")
  IO.FS.createDirAll (ttmp / ".git")
  IO.FS.writeFile (ttmp / "a.lean") "def a := 1\n"
  IO.FS.writeFile (ttmp / "zz.lean") "def zz := 2\n"
  let tr ← Stub.new 120 30
  let tb := Stub.backend tr
  let tst := { stateOf "def a := 1" 120 30 with tree := FileTree.ofRoot ttmp ttmp }
  tr.keys.set #[.ctrl 'b']
  let some ts0 ← step tb {} { st := tst } | check r "tree step" false; return 1
  -- the listing comes back as `Event.app (.dirLoaded …)` on a later frame
  let mut ts := ts0
  for _ in [0:200] do
    if ts.st.tree.rootNode.children.isSome then break
    IO.sleep 5
    let some ts' ← step tb {} ts | break
    ts := ts'
  let some ts1 ← step tb {} ts | check r "tree frame" false; return 1
  let _ ← Stub.take tr
  let some ts2 ← step tb {} { ts1 with prev := none } | check r "tree full frame" false; return 1
  let log ← Stub.take tr
  let rootName := (FileTree.normPath ttmp).fileName.getD ""
  check r "Ctrl-B shows the tree" (ts2.st.prefs.sidebar &&
    ((runs log).any fun l => (l.splitOn s!"▾ {rootName}").length > 1) &&
    ((runs log).any fun l => (l.splitOn "▸ sub").length > 1) &&
    !((runs log).any fun l => (l.splitOn ".git").length > 1)) s!"{runs log}"
  -- rows: 0 root, 1 sub, 2 a.lean, 3 zz.lean
  let click : Mouse := { kind := .press, button := .left, col := 4, row := 3 }
  let (_, cc) := update ts2.st (.mouse click)
  check r "click on a row emits openFile" (cc == #[.openFile (FileTree.normPath ttmp / "zz.lean")]) s!"{repr cc}"
  tr.mouseRef.set #[click]
  let some ts3 ← step tb {} ts2 | check r "tree click step" false; return 1
  check r "click opens the file in a tab" (ts3.st.docs.size == 2 && ts3.st.buf.lines == #["def zz := 2"])
    s!"{ts3.st.docs.size} {ts3.st.buf.lines}"
  IO.FS.removeDirAll ttmp
  -- P7 begin: Ctrl-click asks for the definition (the answer opens the target through
  -- `Cmd.openFile`); the completion popup is drawn by the backend
  let ns := stateOf "def a := 1\ndef b := a" 60 12
  let ctrlClick : Mouse := { kind := .press, button := .left, col := State.textLeft + 9, row := 1, mods := { ctrl := true } }
  let (n1, _) := update ns (.mouse ctrlClick)
  check r "P7: Ctrl-click emits the definition request" (n1.buf.cur == ⟨1, 9⟩ &&
    (n1.navReq?.map (·.kind)) == some .definition) s!"{repr n1.navReq?}"
  let n2 := n1.applyEngineUpdate { definitions := some (n1.navReqId,
    #[{ path := "/tc/Init/Prelude.lean", selection := (⟨3, 4⟩, ⟨3, 8⟩), readOnly := true }]) }
  let (_, nc) := update n2 (.tick 100)
  check r "P7: the definition answer emits openFile" (nc.contains (.openFile "/tc/Init/Prelude.lean" true (some ⟨3, 4⟩))) s!"{repr nc}"
  let cs := { (stateOf "#check Nat." 60 12).setBuf ((Buffer.ofString "#check Nat.").setCursor ⟨0, 11⟩) with
    completion? := CompletionState.make #[{ label := "succ", detail? := some "Nat → Nat" }, { label := "pred" }]
      ⟨0, 11⟩ ((Buffer.ofString "#check Nat.").setCursor ⟨0, 11⟩) }
  frame b none (render cs 60 12)
  let log ← Stub.take rec_
  check r "P7: completion popup drawn" ((runs log).any (fun l => (l.splitOn "succ").length > 1) &&
    (runs log).any (fun l => (l.splitOn "pred").length > 1)) s!"{runs log}"
  -- P7 end
  -- WP2-P8: GUI layer checks (LeanTests/GuiFeatures.lean)
  GuiFeatures.run (fun n ok d => check r n ok d)
  -- F-A: QA6-A fix pass (LeanTests/FAFixes.lean)
  FAFixes.run (fun n ok d => check r n ok d)
  -- WP3-U3: macOS menu bar (LeanTests/U3Menus.lean)
  U3Menus.run (fun n ok d => check r n ok d)
  -- F-1: QA-1 fix pass (LeanTests/F1Fixes.lean)
  F1Fixes.run (fun n ok d => check r n ok d)
  -- WP3-U9: boundaries, command bar, UI config (LeanTests/U9Bounds.lean)
  U9Bounds.run (fun n ok d => check r n ok d)
  -- F-2: QA-2 fix pass (LeanTests/F2Fixes.lean)
  F2Fixes.run (fun n ok d => check r n ok d)
  -- F-3: QA-3 fix pass (LeanTests/F3Fixes.lean)
  F3Fixes.run (fun n ok d => check r n ok d)
  -- F-4: QA-4 fix pass (LeanTests/F4Fixes.lean)
  F4Fixes.run (fun n ok d => check r n ok d)
  -- F: round-3 final fix round (LeanTests/F5Fixes.lean)
  F5Fixes.run (fun n ok d => check r n ok d)
  -- F-V: fix pass for the end-of-round verification (LeanTests/FVFixes.lean)
  FVFixes.run (fun n ok d => check r n ok d)
  -- WP4-P1: the quick pick and the mouse (LeanTests/P1PickMouse.lean)
  P1PickMouse.run (fun n ok d => check r n ok d)
  -- WP4-W1: the Welcome tab, Open Folder / File / Recent, the workspace switch
  W1Welcome.run (fun n ok d => check r n ok d)
  -- round 4 C3: the image viewer (LeanTests/C3Image.lean)
  C3Image.run (fun n ok d => check r n ok d)
  -- round 4 C1: per-type languages (LeanTests/C1Lang.lean)
  C1Lang.run (fun n ok d => check r n ok d)
  -- round 4 W3: recently used commands in the palette (LeanTests/W3Mru.lean)
  W3Mru.run (fun n ok d => check r n ok d)
  -- round 4 C2: the Markdown preview and hover markdown (LeanTests/C2Markdown.lean)
  C2Markdown.run (fun n ok d => check r n ok d)
  -- round 4 C4: the split editor (LeanTests/C4Split.lean)
  C4Split.run (fun n ok d => check r n ok d)
  -- round 4 W2: session restore per project (LeanTests/W2Session.lean)
  W2Session.run (fun n ok d => check r n ok d)
  -- round 4 W5: mouse control on the colour theme page (LeanTests/W5ThemeMouse.lean)
  W5ThemeMouse.run (fun n ok d => check r n ok d)
  -- round 4 F-1: the QA-1 fixes (LeanTests/F1Round4.lean)
  F1Round4.run (fun n ok d => check r n ok d)
  -- round 4 F-2: the QA-2 fixes (LeanTests/F2Round4.lean)
  F2Round4.run (fun n ok d => check r n ok d)
  -- round 4 F-3: the QA-3 fixes (LeanTests/F3Round4.lean)
  F3Round4.run (fun n ok d => check r n ok d)
  -- round 4 final fix round (pass F): the Q fixes (LeanTests/FRound4.lean)
  FRound4.run (fun n ok d => check r n ok d)
  -- round 4 F-V: the V fixes (LeanTests/FVRound4.lean)
  FVRound4.run (fun n ok d => check r n ok d)
  -- round 4 B3: the web window (LeanTests/B3Web.lean)
  B3Web.run (fun n ok d => check r n ok d)
  -- round 5 B8: web tabs, jumps, Reveal, the site server (LeanTests/B8Web.lean)
  B8Web.run (fun n ok d => check r n ok d)
  -- round 5 V1: pixel chrome foundation (LeanTests/V1Pixel.lean)
  V1Pixel.run (fun n ok d => check r n ok d)
  V1Pixel.timing (fun n ok d => check r n ok d)
  -- round 5 V3: the chrome rebuild (LeanTests/V3Chrome.lean)
  V3Chrome.run (fun n ok d => check r n ok d)
  V4Polish.run (fun n ok d => check r n ok d)  -- round 5 V4 (LeanTests/V4Polish.lean)
  V3Chrome.tabs (fun n ok d => check r n ok d)
  V3Chrome.side (fun n ok d => check r n ok d)
  V3Chrome.crumbs (fun n ok d => check r n ok d)
  V3Chrome.panel (fun n ok d => check r n ok d)
  V3Chrome.scroll (fun n ok d => check r n ok d)
  V3Chrome.pick (fun n ok d => check r n ok d)
  V3Chrome.menus (fun n ok d => check r n ok d)
  V3Chrome.find (fun n ok d => check r n ok d)
  V3Chrome.overlays (fun n ok d => check r n ok d)
  V5Polish.run (fun n ok d => check r n ok d)  -- round 5 V5 (LeanTests/V5Polish.lean)
  V6Pages.run (fun n ok d => check r n ok d)  -- round 5 V6 (LeanTests/V6Pages.lean)
  V7Polish.run (fun n ok d => check r n ok d)  -- round 5 V7 (LeanTests/V7Polish.lean)
  R6A1bLogo.run (fun n ok d => check r n ok d)  -- round 6 A1b (LeanTests/R6A1bLogo.lean)
  -- round 5 V2: Dark 2026 (LeanTests/V2Theme.lean)
  V2Theme.run (fun n ok d => check r n ok d)
  -- round 4 B1: blueprint build / serve / cancel, the panel button row (LeanTests/B1Blueprint.lean)
  B1Blueprint.run (fun n ok d => check r n ok d)
  -- round 4 B4: Mathlib docs lookup (LeanTests/B4Docs.lean)
  B4Docs.run (fun n ok d => check r n ok d)
  -- round 4 B6: the scratchpad (LeanTests/B6Scratch.lean)
  B6Scratch.run (fun n ok d => check r n ok d)
  -- round 4 M1: dialogs, popups, find bar (LeanTests/M1Dialogs.lean)
  M1Dialogs.run (fun n ok d => check r n ok d)
  -- round 4 M2: scrollbars, gutter, status, tabs, panel, tree (LeanTests/M2Mouse.lean)
  M2Mouse.run (fun n ok d => check r n ok d)
  -- round 4 M3: menus everywhere (LeanTests/M3Menus.lean)
  M3Menus.run (fun n ok d => check r n ok d)
  -- round 4 B5: the sorry tracker (LeanTests/B5Sorries.lean; the work queue went with B7)
  B5Sorries.run (fun n ok d => check r n ok d)
  -- round 5 B7: Ready to Prove, the manifest fallback, nothing left of the reader (LeanTests/B7Ready.lean)
  B7Ready.run (fun n ok d => check r n ok d)
  -- round 5 B9: blueprint freshness (LeanTests/B9Fresh.lean)
  B9Fresh.run (fun n ok d => check r n ok d)
  -- WP5-O1: the Lean outline everywhere (LeanTests/O1Outline.lean)
  O1Outline.run (fun n ok d => check r n ok d)
  -- WP5-T1: the feature matrix's gap tests (LeanTests/T1Coverage.lean)
  T1Coverage.run (fun n ok d => check r n ok d)
  -- round 5 F-12: the QA-1 + QA-2 fixes (LeanTests/F12Round5.lean)
  F12Round5.run (fun n ok d => check r n ok d)
  -- round 5 F-3: the QA-3 fixes (LeanTests/F3Round5.lean)
  F3Round5.run (fun n ok d => check r n ok d)
  -- the inline math preview's model (LeanTests/R6M1Math.lean)
  R6M1Math.run (fun n ok d => check r n ok d)
  -- round 6 M2: rendered math (LeanTests/R6M2Math.lean)
  R6M2Math.run (fun n ok d => check r n ok d)
  -- round 6 S5: resident blueprint builds (LeanTests/R6S5Resident.lean)
  R6S5Resident.run (fun n ok d => check r n ok d)
  -- WP5-T1b: the scripted-GUI assertion harness (LeanTests/T1bHarness.lean)
  T1bHarness.run (fun n ok d => check r n ok d)
  T1bHarness.statusProblems (fun n ok d => check r n ok d)
  T1bHarness.sessionWeb (fun n ok d => check r n ok d)
  T1bHarness.statusLang (fun n ok d => check r n ok d)
  T1bHarness.statusLang (fun n ok d => check r n ok d) 1280 800
  T1bHarness.statusLang (fun n ok d => check r n ok d) 1280 800 true
  T1bHarness.panelPills (fun n ok d => check r n ok d)
  T1bHarness.panelPills (fun n ok d => check r n ok d) 1440 900
  T1bHarness.findClose (fun n ok d => check r n ok d)
  -- round 6 A3: regex engine, find toggles, web targets, external links (LeanTests/R6A3*.lean)
  R6A3Regex.run (fun n ok d => check r n ok d)
  R6A3Find.run (fun n ok d => check r n ok d)
  R6A4Resize.run (fun n ok d => check r n ok d)  -- round 6 A4: live resize
  R6F1Fixes.run (fun n ok d => check r n ok d)  -- round 6 F-1: the QA-1 fixes
  R6D1Help.run (fun n ok d => check r n ok d)  -- round 6 D1: keyed servers, the Help menu
  let res ← r.get
  IO.println s!"gui stub: {res.passed} passed, {res.failed} failed"
  return if res.failed == 0 then 0 else 1
