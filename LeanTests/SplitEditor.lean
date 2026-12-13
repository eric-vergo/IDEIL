/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.Script
import IdeilGui.Menu
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Flow
import Ideil.UI.Panel
import LeanTests.Support.TempDir

/-!
# Split editor tests

Checks for the split editor, run from `LeanTests/Gui.lean`'s `main`: split / focus / join / move,
the layout invariants, the terminal's `│` border, one file never open twice, the last tab of a
group closing it, F6 over both groups, the 80-column rule and the resize, the dirty and problem
sets over both groups (quit, Save All), the config's `splitWidth`, the mouse (other group focus
with re-dispatch, border drag and reset, tab drag-and-drop), Markdown's preview to the side, the
stub (`deco vline`, the two tab boxes, `thick`, `cursor-shape resize-ew`) and the cells
`tests/gui/split_mouse.txt` uses (the whole script replayed through `update`).

## References

* `docs/design/split-view-layout.md`
-/

namespace SplitEditor

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def rowsOf (scr : Screen) : List String := (List.range scr.rows).map scr.rowText

/-- An open document `p.lean` with the text `def p := 1`, `dirty` as given. -/
def tab (p : String) (dirty : Bool := false) : EditorDoc :=
  { buf := Buffer.ofString s!"def {p} := 1\n", doc := { path := s!"/d/{p}.lean", dirty } }

/-- A `cols` × `rows` state with the three tabs `a`, `b` and `c`. -/
def three (cols rows : Nat) : State := { docs := #[tab "a", tab "b", tab "c"], cols, rows }

private def ev (s : State) (e : Event) : State := (update s e).1
private def mouse (s : State) (kind : MouseKind) (col row : Nat) (button : MouseButton := .left) :
  State :=
  ev s (.mouse { kind, button, col, row })
private def click (s : State) (col row : Nat) (button : MouseButton := .left) : State :=
  mouse (mouse s .press col row button) .release col row button
/-- The state after running the command `c`. -/
def cmd (s : State) (c : Command) : State := (Command.run c s).1

/-- The state `IdeilGui.run` builds for `gui-drive.sh` with `IDEIL_CHROME=on` (command bar,
chrome, sidebar shown). -/
def guiState (st : State) (cols rows : Nat) : State :=
  let st :=
    { st with cols, rows, isGui := true, theme := Theme.gui,
              prefs := { st.prefs with sidebar := true } }
  ((st.withBar none).withChrome (some "on")).ensureVisible

/-- `tests/gui/split_mouse.txt` (140 × 36, chrome on, a.lean b.lean c.lean): the cells it uses. -/
def sTabB : Nat × Nat := (40, 1)      -- b.lean in the left group's tab bar (right press)
private def sSide : Nat × Nat := (44, 5)      -- the tab menu's `Open to the Side`
private def sLeft : Nat × Nat := (60, 10)     -- inside the left group's text
private def sBorder : Nat × Nat := (84, 10)   -- the split border (half of 112 editor columns)
private def sBorderTo : Nat × Nat := (74, 10) -- 10 cells left
private def sTabA : Nat × Nat := (30, 1)      -- a.lean in the left group's tab bar
private def sDrop : Nat × Nat := (100, 12)    -- inside the right group's text
private def sCloseA : Nat × Nat := (93, 1)    -- `×` of a.lean in the right group
private def sCloseB : Nat × Nat := (83, 1)    -- `×` of b.lean in the right group (its last tab)

/-- The split editor checks. -/
def run (check : Check) : IO Unit := do
  -- 1. split / focus
  let s0 := three 120 30
  let s1 := cmd s0 .splitEditor
  check "split: isSplit, the right group focused with a blank untitled tab"
    (s1.isSplit && s1.activeGroup == 1 && s1.docs.size == 1 && s1.cur.isBlank &&
     s1.message.startsWith "Open a file in this group") s!"{s1.message}"
  let s2 := (s1.focusGroup 0).1
  check "focusGroup 0: the original group and tab"
    (s2.activeGroup == 0 && s2.cur.doc.path == s0.cur.doc.path && s2.docs.size == 3 && s2.focus ==
      .editor &&
     (s1.focusGroup 0).2 == #[.docSwitched]) ""
  -- 2. layout
  let l := layout s1
  let ew := s1.cols - l.sidebar.w - l.infoview.w
  check "layout: text and text2 disjoint, widths sum to the editor width"
    ((l.text.x + l.text.w ≤ l.text2.x || l.text2.x + l.text2.w ≤ l.text.x) &&
     l.gutter.w + l.text.w + l.splitBorder.w + l.gutter2.w + l.text2.w == ew && !l.text2.isEmpty)
    s!"{repr l.text} {repr l.text2} {repr l.splitBorder}"
  check "layout: tab bars on row 0 of each side, the focused one on the right"
    (l.tabBar.y == 0 && l.tabBar2.y == 0 && l.tabBar.h == 1 && l.tabBar2.h == 1 && l.tabBar.x >
      l.tabBar2.x &&
     l.splitBorder.x == 60 && l.hit 60 5 == some .splitBorder && l.hit 10 5 == some .text2 &&
       l.hit 70 5 == some .text) s!"{repr l.tabBar}"
  let scr := render s1 120 30
  check "TUI render: │ in the border column, the other group's tab and text, G2"
    ((scr.get 5 60).ch == '│' && (scr.get 0 60).ch == '│' && (scr.rowText 0).contains "a.lean" &&
     (scr.rowText 1).contains "def a := 1" && (scr.rowText 29).contains "G2") s!"{rowsOf scr}"
  check "no split: today's layout" ((layout s0).text == ⟨6, 1, 114, 27⟩ &&
    (layout s0).text2.isEmpty) ""
  check "Layout.compute: no split argument = no split rects"
    ((Layout.compute {} 120 30 2 {}).splitBorder.isEmpty &&
      (Layout.compute {} 120 30 1 {} 0 0 (some (0, false))).tabBar.h == 1) ""
  -- 3. never open twice
  let s3 := s2.openDoc (tab "x")  -- left group: a b c x
  let s3 := (s3.moveTabToOther 3).1  -- x to the right group (blank dropped), focus there
  check "moveTabToOther: x replaces the blank tab, focus follows"
    (s3.activeGroup == 1 && s3.docs.size == 1 && s3.cur.doc.path == "/d/x.lean" &&
      (s3.other?.map (·.docs.size)) == some 3) ""
  let s4 := ((s3.focusGroup 0).1.openPath "/d/x.lean").1
  check "openPath of a file open in the other group focuses that group"
    (s4.activeGroup == 1 && s4.cur.doc.path == "/d/x.lean" && s4.allDocs.size == 4)
      s!"{s4.activeGroup}"
  let s4b := (s3.focusGroup 0).1.openDoc (tab "x")
  check "openDoc of a file open in the other group: no duplicate"
    (s4b.activeGroup == 1 && s4b.allDocs.size == 4) ""
  -- 4. last tab closes the group; join
  let s5 := (s3.closeTabNow 0).1
  check "closeTabNow of the group's last tab joins"
    (!s5.isSplit && s5.docs.size == 3 && s5.activeGroup == 0 && (s3.closeTabNow 0).2 ==
      #[.docSwitched]) ""
  let s6 := cmd s3 .joinEditors
  check "joinEditors: the other group's tabs after the focused group's"
    (!s6.isSplit && (s6.docs.map (·.tabName)) == #["x.lean", "a.lean", "b.lean", "c.lean"] &&
      s6.cur.tabName == "x.lean") s!"{s6.docs.map (·.tabName)}"
  check "joinEditors without a split: message"
    ((cmd s0 .joinEditors).message == "Join Editors: the editor is not split") ""
  -- 5. F6
  let f1 := { s1 with prefs := { s1.prefs with infoview := true } }
  let seq := (List.range 4).foldl (init := [f1]) fun acc _ => acc ++ [cmd acc.getLast! .focusNext]
  check "F6 visits both groups: G2 → infoview → G1 → G2"
    ((seq.map fun s => (s.focus, s.activeGroup)) ==
      [(.editor, 1), (.infoview, 1), (.editor, 0), (.editor, 1), (.infoview, 1)])
    s!"{(seq.map fun s => (repr s.focus, s.activeGroup))}"
  -- 6. size rule
  let n := cmd (three 70 24) .splitEditor
  check "below 80 editor columns: splitEditor says so"
    (!n.isSplit && n.message == "Split needs at least 80 editor columns (now 70)") n.message
  let r1 := s1.resize 60 24
  let r2 := r1.resize 120 30
  check "resize 60 24 hides text2, resize 120 30 shows it again"
    ((layout r1).text2.isEmpty && r1.isSplit && !(layout r2).text2.isEmpty) ""
  -- 7. both groups count
  let d :=
    { s1 with other? := s1.other?.map fun (g : EditorGroup) =>
      { g with docs := g.docs.modify 1 fun (x : EditorDoc) =>
        { x with doc := { x.doc with dirty := true } } } }
  check "anyDirty sees the inactive group" (d.anyDirty && !s1.anyDirty) ""
  let q := ev d (.key (.ctrl 'q'))
  check "a dirty doc in the inactive group blocks quit"
    (q.mode == .confirmQuit && q.message.contains "b.lean") q.message
  let pd :=
    { s1 with other? := s1.other?.map fun (g : EditorGroup) =>
      { g with docs := g.docs.modify 0 fun (x : EditorDoc) =>
    { x with diagnostics := #[{ start := ⟨0, 0⟩, stop := ⟨0, 1⟩, severity := .error,
                                message := "boom" }] } } }
  check "problems sees the inactive group" (pd.problems.any (·.message == "boom")) ""
  -- Save All over both groups (real files)
  -- a directory of this run only (two test processes at once shared the fixed one)
  let dir : System.FilePath := s!"/tmp/ideil-saveall-{← LeanTests.Support.uniqueTag}"
  try
    IO.FS.createDirAll dir
    IO.FS.writeFile (dir / "p.lean") "old\n"
    IO.FS.writeFile (dir / "q.lean") "old\n"
    let (dp, _) ← Document.load (dir / "p.lean")
    let (dq, _) ← Document.load (dir / "q.lean")
    let ep : EditorDoc := { doc := { dp with dirty := true }, buf := Buffer.ofString "new p" }
    let eq : EditorDoc := { doc := { dq with dirty := true }, buf := Buffer.ofString "new q" }
    let ss : State := { docs := #[ep], other? := some { docs := #[eq] }, cols := 120, rows := 30 }
    let rec_ ← Stub.new 120 30
    let sh ← runCmds {} (platformOf (Stub.backend rec_)) { st := ss } #[.saveAll]
    let pT ← IO.FS.readFile (dir / "p.lean")
    let qT ← IO.FS.readFile (dir / "q.lean")
    check "Save All writes both groups' tabs"
      (pT == "new p\n" && qT == "new q\n" && !sh.st.anyDirty) s!"{pT} {qT} {sh.st.message}"
    -- the quit question's Save All: one save fails (a read-only file), so the editor stays open
    -- and names that file; with every save done, it quits
    let ep2 : EditorDoc := { doc := { sh.st.docs[0]!.doc with dirty := true },
                             buf := Buffer.ofString "newer p" }
    let oq := ((sh.st.other?.map (·.docs)).getD #[])[0]!
    let eq2 : EditorDoc :=
      { oq with doc := { oq.doc with dirty := true }, buf := Buffer.ofString "newer q" }
    let ss2 : State :=
      { docs := #[ep2], other? := some { docs := #[eq2] }, cols := 120, rows := 30 }
    let ro : IO.AccessRight := { read := true }
    IO.setAccessRights (dir / "q.lean") { user := ro, group := ro, other := ro }
    let sh2 ← runCmds {} (platformOf (Stub.backend rec_)) { st := ss2 } #[.saveAll, .quitIfSaved]
    let pT2 ← IO.FS.readFile (dir / "p.lean")
    let qT2 ← IO.FS.readFile (dir / "q.lean")
    check "quit Save All: one save fails: the other file is written, the editor stays open"
      (pT2 == "newer p\n" && qT2 == "new q\n" && !sh2.quit &&
        sh2.st.message == "Not saved, IDEiL stays open: q.lean (is read-only)")
      s!"{pT2.quote} {qT2.quote} {sh2.quit} {sh2.st.message}"
    let rw : IO.AccessRight := { read := true, write := true }
    IO.setAccessRights (dir / "q.lean") { user := rw, group := ro, other := ro }
    let sh3 ← runCmds {} (platformOf (Stub.backend rec_)) sh2 #[.saveAll, .quitIfSaved]
    check "quit Save All: every save done: the editor quits"
      (sh3.quit && (← IO.FS.readFile (dir / "q.lean")) == "newer q\n")
      s!"{sh3.quit} {sh3.st.message}"
  finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()
  -- 8. config
  let c : UIConfig := { splitWidth := 50 }
  check "split: the split width round trips through the UI config"
    (UIConfig.ofLines c.toLines == c && !(UIConfig.toLines {}).any (·.startsWith "splitWidth") &&
     ({ s1 with prefs := { s1.prefs with splitWidth := 50 } }.uiConfig.splitWidth == 50) &&
     (s1.withConfig (some (some c))).prefs.splitWidth == 50) ""
  -- 9. mouse (terminal geometry)
  let m0 := (s1.focusGroup 0).1
  let lm := layout m0
  let m1 := click m0 (lm.text2.x + 3) (lm.text2.y + 1)
  check "a press in the other group focuses it and places the cursor there"
    (m1.activeGroup == 1 && m1.cur.isBlank && (layout m1).text.x == lm.text2.x) s!"{m1.activeGroup}"
  let b1 := mouse m0 .press 60 5
  let b2 := mouse b1 .drag 50 5
  let b3 := mouse b2 .release 50 5
  check "border drag: splitWidth follows, release ends"
    (b1.drag == some .splitBorder && b3.prefs.splitWidth == 70 && b3.drag.isNone &&
      (layout b3).splitBorder.x == 50) s!"{b3.prefs.splitWidth}"
  let b4 := mouse b3 .drag 2 5
  check "border drag stops at 30 columns a side" (b4.prefs.splitWidth == 70) ""
  let dbl := ev b3 (.mouse { kind := .press, button := .left, col := 50, row := 5, clicks := 2 })
  check "double click on the border: half again"
    (dbl.prefs.splitWidth == 0 && (layout dbl).splitBorder.x == 60) ""
  -- tab drag-and-drop: the focused (left) group's tab 0 into the right group's text
  let t0 := m0
  let (_, _, items) := t0.tabBarItems (layout t0).tabBar.w
  let ax := (layout t0).tabBar.x + ((items.find? (·.1 == 0)).map (·.2.1)).getD 0 + 2
  let t1 := mouse t0 .press ax 0
  let t2 := mouse t1 .drag 90 10
  check "tab drag: press sets Drag.tab, over the other group the message"
    (t1.drag == some (.tab 0) && t2.splitDropHover && t2.message ==
      "Move a.lean to the other group (release)") t2.message
  let t3 := mouse t2 .release 90 10
  check "tab drag: release over the other group moves it"
    (t3.activeGroup == 1 && t3.cur.tabName == "a.lean" && t3.docs.size == 1 &&
      (t3.other?.map (·.docs.size)) == some 2 &&
     !t3.splitDropHover && t3.drag.isNone) s!"{t3.docs.map (·.tabName)}"
  let t4 := mouse (mouse (mouse t0 .press ax 0) .drag ax 10) .release ax 10
  check "tab drag: release elsewhere does nothing" (t4.activeGroup == 0 && t4.docs.size == 3 &&
    t4.drag.isNone) ""
  let u0 := three 120 30
  let (_, _, ui) := u0.tabBarItems (layout u0).tabBar.w
  let bx := (layout u0).tabBar.x + ((ui.find? (·.1 == 1)).map (·.2.1)).getD 0 + 2
  let u1 := mouse (mouse (mouse u0 .press bx 0) .drag 100 10) .release 100 10
  check "tab drag without a split: the right half of the text splits and moves"
    (u1.isSplit && u1.activeGroup == 1 && u1.cur.tabName == "b.lean" &&
      (u1.other?.map (·.docs.size)) == some 2) ""
  -- m1: the right group focused; a.lean is in the left one
  let v1 := mouse (mouse m1 .press ax 0) .drag 90 10
  let v2 := mouse v1 .release 90 10
  check "tab drag from the unfocused group: focus, then drag and move"
    (v1.activeGroup == 0 && v1.drag == some (.tab 0) && v2.activeGroup == 1 &&
      (v2.docs.map (·.tabName)) == #["a.lean"]) s!"{v2.docs.map (·.tabName)}"
  check "a text press still starts a selection" ((mouse m0 .press 70 5).drag == some .select)
    ""
  -- 10. Markdown to the side, keys, commands
  let md : State :=
    { docs := #[{ buf := Buffer.ofString "# T\n", doc := { path := "/d/a.md" },
                  lang := .markdown }], cols := 120, rows := 30 }
  let mp := cmd md .mdPreviewSide
  check "split: mdPreviewSide puts the preview in the other group"
    (mp.isSplit && mp.activeGroup == 1 && mp.cur.kind.isMarkdown && (mp.other?.map (·.docs.size)) ==
      some 1) ""
  let ms := (cmd mp .mdPreview)
  check "mdPreview from the preview's source group finds the preview over there"
    (((mp.focusGroup 0).1 |> fun x => cmd x .mdPreview).activeGroup == 1 && ms.isSplit) ""
  check "keys: Ctrl-\\ splits, Ctrl-K 1/2/J/O, GUI Ctrl-1/2"
    (KeyMap.keysFor .splitEditor == #["Ctrl-\\"] && (KeyMap.keysFor .focusGroup1).contains
      "Ctrl-K 1" &&
     (KeyMap.keysFor .joinEditors).contains "Ctrl-K J" && (KeyMap.keysFor .focusOtherGroup).contains
       "Ctrl-K O" &&
     (ev s0 (.key (.ctrl '\\'))).isSplit) s!"{KeyMap.keysFor .splitEditor}"
  let k1 := ev (ev s1 (.key (.ctrl 'k'))) (.key (.char '1'))
  -- Cmd-1 (Control-1 is tab 1)
  let k2 := ev { s1 with isGui := true } (.key (.char '1') { ctrl := true, cmd := true })
  check "Ctrl-K 1 (TUI) and Ctrl-1 (GUI) focus the first group"
    (k1.activeGroup == 0 && k2.activeGroup == 0) ""
  check "commands: titles, palette, View menu"
    (Command.splitEditor.title == "View: Split Editor Right" && Command.all.contains
      .moveTabToOther &&
     (Menu.flat.any fun e => e.title == "Split Editor Right") &&
       (Menu.flat.any fun e => e.title == "Join Editors") &&
     (Menu.flat.any fun e => e.title == "Focus Other Editor Group")) ""
  let tm := ContextMenu.forTab 0 true
  check "tab menu: Open to the Side, Move to Other Group"
    (tm.any (·.action == .openToSide 0) && tm.any (·.action == .moveTabToOther 0)) ""
  check "status: G1 / G2 only when split"
    (!(statusPlain s0).contains " G" && (statusPlain m0).contains "[1/3] G1") (statusPlain m0)
  -- 11. stub: the GUI split
  let g0 := guiState (three 140 36) 140 36
  let g1 := cmd g0 .splitEditor
  let gl := layout g1
  let r ← Stub.new 140 36
  let b := Stub.backend r
  let some sh1 ← step b {} { st := g1 } | check "split step" false ""; return
  let log ← Stub.take r
  let want := s!"deco vline {gl.splitBorder.x} {gl.splitBorder.y} {gl.splitBorder.h} left"
  let boxes := log.filter fun x => x.startsWith "deco box" && x.endsWith " top"
  check "stub: deco vline on the border, two tab boxes"
    (log.any (·.startsWith want) && boxes.size == 2)
    s!"{want} {log.filter (·.startsWith "deco")}"
  r.mouseRef.set
    #[{ kind := .press, button := .left, col := gl.splitBorder.x, row := gl.splitBorder.y + 8 }]
  let some sh2 ← step b {} sh1 | check "split step 2" false ""; return
  let log2 ← Stub.take r
  check "stub: dragging the border draws it thick"
    (log2.any fun x => x.startsWith s!"deco vline {gl.splitBorder.x}" && x.endsWith "thick")
    s!"{log2.filter (·.startsWith "deco vline")}"
  r.mouseRef.set
    #[{ kind := .release, button := .left, col := gl.splitBorder.x, row := gl.splitBorder.y + 8 }]
  r.pointerRef.set (some (gl.splitBorder.x, gl.splitBorder.y + 8))
  let some _ ← step b {} sh2 | check "split step 3" false ""; return
  let log3 ← Stub.take r
  check "stub: cursor-shape resize-ew over the border" (log3.contains "cursor-shape resize-ew")
    s!"{log3.filter (·.startsWith "cursor-shape")}"
  check "pointer: ibeam over text2, hand over tabBar2"
    (shapeAt g1 (gl.text2.x + 2) (gl.text2.y + 2) == .ibeam && shapeAt g1 (gl.tabBar2.x + 2)
      gl.tabBar2.y == .pointingHand) ""
  -- 12. the GUI script, replayed through `update` (its cells pinned here)
  let x0 := g0
  let x1 := ev x0 (.app (.command .splitEditor))
  let lx := layout x1
  check "script: the split at 140 × 36 (border at col 84, tab bars on row 1)"
    (lx.splitBorder.x == sBorder.1 && lx.tabBar2.y == sTabB.2 && x1.activeGroup == 1)
      s!"{repr lx.splitBorder} {repr lx.tabBar2}"
  let x2 := click x1 sTabB.1 sTabB.2 .right
  let menuRow? := match x2.overlay with
    | some (.contextMenu m) => (m.rowAt sSide.1 sSide.2).bind (m.items[·]?) |>.map (·.title)
    | _ => none
  check "script: right press on b.lean in the other group: G1 and the tab menu"
    (x2.activeGroup == 0 && menuRow? == some "Open to the Side")
    s!"{menuRow?} {repr (match x2.overlay with | some (.contextMenu m) => some m.rect | _ => none)}"
  let x3 := click x2 sSide.1 sSide.2
  check "script: Open to the Side moves b.lean to the right group"
    (x3.activeGroup == 1 && (x3.docs.map (·.tabName)) == #["b.lean"] &&
     (x3.other?.map fun g => g.docs.map (·.tabName)) == some #["a.lean", "c.lean"])
       s!"{x3.docs.map (·.tabName)}"
  let x4 := click x3 sLeft.1 sLeft.2
  check "script: a click in the left group focuses it (G1)"
    (x4.activeGroup == 0 && (statusText x4).contains "G1") (statusText x4)
  let x5 := mouse (mouse (mouse x4 .press sBorder.1 sBorder.2) .drag sBorderTo.1 sBorderTo.2)
    .release sBorderTo.1 sBorderTo.2
  check "script: the border dragged 10 cells" ((layout x5).splitBorder.x == sBorderTo.1 &&
    x5.prefs.splitWidth == 66) s!"{repr (layout x5).splitBorder}"
  let x6 := mouse (mouse (mouse x5 .press sTabA.1 sTabA.2) .drag sDrop.1 sDrop.2) .release
    sDrop.1 sDrop.2
  check "script: a.lean dragged into the right group"
    (x6.activeGroup == 1 && (x6.docs.map (·.tabName)) == #["b.lean", "a.lean"] &&
     (x6.other?.map fun g => g.docs.map (·.tabName)) == some #["c.lean"])
       s!"{x6.docs.map (·.tabName)}"
  let x7 := click x6 sCloseA.1 sCloseA.2
  check "script: × on a.lean closes it" (x7.isSplit && (x7.docs.map (·.tabName)) ==
    #["b.lean"]) s!"{x7.docs.map (·.tabName)}"
  let x8 := click x7 sCloseB.1 sCloseB.2
  check "script: × on the right group's last tab joins"
    (!x8.isSplit && (x8.docs.map (·.tabName)) == #["c.lean"]) s!"{x8.docs.map (·.tabName)}"
  let script ← IO.FS.readFile "tests/gui/split_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: the split editor flow parses into mouse-only steps"
    (steps.size > 5 && LeanTests.Support.Flow.mouseOnly script) ""
  check "script: presses the tabs, the menu row, the group, the sash and the × by name"
    (LeanTests.Support.Flow.presses script ["tab:2:b.lean", "menu.item:Open_to_the_Side",
      "tile:editor2", "split.sash", "tab:a.lean", "tab.close:a.lean", "tab.close:b.lean"] &&
      LeanTests.Support.Flow.hasStep script "mouse drag @split.sash by -70 0" &&
      LeanTests.Support.Flow.hasStep script "mouse drag @tile:editor2" &&
      LeanTests.Support.Flow.expects script ≥ 12) ""

end SplitEditor
