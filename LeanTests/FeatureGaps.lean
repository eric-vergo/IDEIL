/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Feature matrix gap tests

Gap-filling checks for the feature matrix `docs/FEATURES.md`, run from
`LeanTests/Gui.lean`'s `main`. Part 1 (registry-wide): every macOS menu-bar entry's id
round-trips to its command (mouse choice and key-equivalent choice), every row of the terminal's
`≡` menu runs its entry's command, every `Ctrl-K` chord dispatches through `lookupChord`. The
later parts pin behaviour the pixel chrome and blueprint code leave alone (state and text,
never chrome cells or colours): see the section comments.
-/

namespace FeatureGaps

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check withTempDir)

private def foci : List Focus := [.editor, .sidebar, .infoview, .panel]

/-- Part 1: the registry (menus, chords). -/
def part1 (check : Check) : IO Unit := do
  -- 1a. the menu bar: a mouse choice is `AppMsg.command c`; a key-equivalent choice is the key that
  -- `KeyMap.lookup` maps back to `c` (or the command again when it has no single key)
  let bad := Menu.flat.zipIdx.filterMap fun (e, i) =>
    match e.cmd with
    | none => if Menu.commandOf i == none then none else some e.title
    | some c =>
      let mouseOk := Menu.commandOf i == some c && Menu.eventOf i == some (.app (.command c))
      let keyOk := match Menu.eventOf (i + Menu.keyFlag) with
        | some (.app (.command c')) => c' == c && (KeyMap.guiBindingFor c).isNone
        | some (.key k m) => foci.any fun f =>
                              KeyMap.lookup f (.key k m) (KeyMap.macGui true) == some c
        | _ => false
      if mouseOk && keyOk then none else some e.title
  check "T1 menus: every menu-bar entry's id round-trips to its command (mouse and key equivalent)"
    bad.isEmpty s!"{bad}"
  check "T1 menus: ids past the bar and separators run nothing"
    (Menu.commandOf Menu.flat.size == none && Menu.eventOf (Menu.flat.size + 3) == none &&
     (Menu.flat.zipIdx.all fun (e, i) => !e.title.isEmpty || Menu.eventOf i == none)) ""
  -- 1b. the terminal's ≡ menu: each row runs its tree entry's command, GUI-only ones left out
  let tuiBad := MenuTree.names.toList.filter fun n =>
    let want := (MenuTree.entries n).filterMap fun d =>
      d.cmd.bind fun c => if c.guiOnly then none else some (MenuAction.command c)
    (MenuTree.items false n).map (·.action) != want
  check "T1 ≡ menu (TUI): every row runs its entry's command, GUI-only ones left out" tuiBad.isEmpty
      s!"{tuiBad}"
  let guiBad := MenuTree.names.toList.filter fun n =>
    let want := (MenuTree.guiEntries n).filterMap fun d => d.cmd.map MenuAction.command
    (MenuTree.items true n).map (·.action) != want
  check "T1 ≡ menu (GUI): every row runs its entry's command, terminal-only ones left out"
      guiBad.isEmpty s!"{guiBad}"
  -- 1c. the chords
  let chordBad := KeyMap.chords.filter fun b =>
    !(foci.all fun f => !b.scope.allows f ||
      KeyMap.lookupChord f (.key b.key b.mods) (b.mac == some true) == some b.cmd)
  check "T1 keys: every Ctrl-K chord dispatches through lookupChord in its scope" chordBad.isEmpty
    s!"{chordBad.map (·.label)}"
  let s0 : State :=
      { docs := #[{ buf := Buffer.ofString "def a := 1\n", doc := { path := "/t1/a.lean" } }],
        cols := 100, rows := 30 }
  let (s1, _) := update s0 (.key (.ctrl 'k') {})
  let (s2, _) := update s1 (.key (.ctrl 'p') {})
  let (s3, _) := update (update s2 (.key (.ctrl 'k') {})).1 (.key (.ctrl 'p') {})
  check "T1 keys: Ctrl-K Ctrl-P through the reducer pins the infoview, again unpins"
    (s0.infoState.pinned.isNone && s2.infoState.pinned.isSome && s3.infoState.pinned.isNone)
        s!"{s2.message}"

private def tdoc (p : String) (text : String := "a\nb\nc\nd") : EditorDoc :=
  { doc := { path := p }, buf := Buffer.ofString text }

private def opens (cs : Array Cmd) : Array String :=
  cs.filterMap fun | .openFile p _ _ => some p.toString | _ => none

private def cmd (s : State) (c : Command) : State × Array Cmd := update s (.app (.command c))

/-- Part 2: session and split restore. A split editor's tabs are saved from both groups (the
focused group first, the blank tab of a fresh group left out), the split width with them, and a
restore opens them all (as one group) with the width; the panel's tab and visibility come back. -/
def part2 (check : Check) : IO Unit := do
  let root := "/w/t1"
  let base : State := { State.ofDoc {} 140 40 with tree := FileTree.ofRoot root root }
  let s0 := { base with docs :=
                          #[tdoc s!"{root}/A.lean", tdoc s!"{root}/B.lean", tdoc s!"{root}/C.lean"],
                        active := 1 }
  -- split: B moves to the right group (focused there), A and C stay left
  let (s1, _) := cmd s0 .splitEditor
  let (s2, _) := cmd s1 .focusGroup1
  let s2 := { s2 with active := 1 }
  let (s3, _) := cmd s2 .moveTabToOther
  check "T1 split: Move Tab to Other Group puts B alone in the right group, focused"
    (s3.isSplit && s3.docs.map (·.doc.path.toString) == #[s!"{root}/B.lean"] &&
     (s3.allDocs.map (·.doc.path.toString)).size == 3) s!"{s3.allDocs.map (·.doc.path.toString)}"
  let s4 := { s3 with prefs := { s3.prefs with splitWidth := 47 } }
  let o := Session.ofState s4
  check
      "T1 session of a split: both groups' tabs, the focused group first, its tab active, the width"
    ((o.map (·.tabs.map (·.path))) ==
        some #[s!"{root}/B.lean", s!"{root}/A.lean", s!"{root}/C.lean"] &&
     (o.map (·.active)) == some 0 &&
       (o.bind (·.splitRatio)).map (·.2) == some (Session.splitPtOfCols 47)) s!"{repr o}"
  -- a fresh split's blank tab is not saved
  let o1 := Session.ofState s1
  check "T1 session of a fresh split: the blank right-group tab is left out"
    ((o1.map (·.tabs.size)) == some 3) s!"{repr (o1.map (·.tabs.map (·.path)))}"
  -- through the file text and back, then restored into a fresh window
  let back := o.bind fun x => Session.ofText x.toText
  check "T1 session text: a split session round-trips (its splitRatio line kept)"
    (back == o && (o.map fun x => (x.toText.splitOn "splitRatio = ").length == 2) == some true) ""
  match back with
  | none => check "T1 session restore" false "no session"
  | some sess =>
    let fresh := { base with docs := #[tdoc s!"{root}/A.lean"] }
    let (r, rc) := fresh.applySession sess (keepActive := false)
    check "T1 session restore: the other tabs open, the saved active one last, the split width back"
      (opens rc == #[s!"{root}/C.lean", s!"{root}/B.lean"] && r.prefs.splitWidth == 47)
          s!"{opens rc}"
  -- the panel: tab and visibility round trip
  let sp := { s0 with build := { s0.build with visible := true }, panel :=
                        { s0.panel with tab := .problems } }
  let op := Session.ofState sp
  let (rp, _) :=
      base.applySession ((op.bind fun x => Session.ofText x.toText).getD { root })
      (keepActive := false)
  check "T1 session: the panel's tab (Problems) and visibility come back"
    (rp.build.visible && rp.panel.tab == .problems && (op.map (·.panelTab)) == some "problems")
        s!"{repr (op.map (·.panelTab))}"

/-- Part 3: theme.conf parsing edge cases (`ThemeSpec.ofTextReport`): every preset round-trips
through the file text; CRLF endings, blanks and tabs around `=`, indented comments, a value
holding `=`, the last of duplicate keys, refused values (3-digit hex, out-of-range numbers, bad
radius, unknown words) reported by line number with the slot kept; a UTF-8 byte-order mark. -/
def part3 (check : Check) : IO Unit := do
  let dp := ThemeSpec.darkPlus
  let presets := #[ThemeSpec.darkPlus, ThemeSpec.darkPlusGui, ThemeSpec.dark16, ThemeSpec.light]
  check "T1 theme.conf: every preset round-trips through its file text (no line reported)"
    (presets.all fun sp => ThemeSpec.ofTextReport sp.toText == (sp.complete, #[])) ""
  let crlf := "name = Win\r\nradius = 4\r\ntoken.keyword = #00FF00 bold\r\n"
  let (w, wb) := ThemeSpec.ofTextReport crlf
  check "T1 theme.conf: CRLF line endings read like LF"
    (w.name == "Win" && w.radiusPx == 4 && w.get .tokKeyword ==
        { fg := .rgb 0 255 0, bold := true } && wb.isEmpty) s!"{wb}"
  let (t, tb) :=
      ThemeSpec.ofTextReport
      "\ttoken.keyword\t=\t#0000ff  italic \n   # indented comment\nname = a=b\n"
  check
      "T1 theme.conf: tabs and blanks around = and in the value, indented comments, a name holding \
            ="
    (t.get .tokKeyword == { fg := .rgb 0 0 255, italic := true } && t.name == "a=b" && tb.isEmpty)
        s!"{tb}"
  let (d, _) := ThemeSpec.ofTextReport "token.keyword = #111111\ntoken.keyword = #222222 bold\n"
  check "T1 theme.conf: the last of duplicate keys wins"
    (d.get .tokKeyword == { fg := .rgb 0x22 0x22 0x22, bold := true }) ""
  let bad :=
      "token.keyword = #abc\n\nradius = 3px\ntoken.comment = idx:256\neditor.selection = \
            bg:#264F78 wobbly\nnot a line\nfoo.bar = #FFFFFF\n"
  let (b, bb) := ThemeSpec.ofTextReport bad
  check
      "T1 theme.conf: refused values are reported by 1-based line (blank lines counted), slots kept"
    (bb == #[1, 3, 4, 5, 6, 7] && b.get .tokKeyword == dp.get .tokKeyword && b.get .tokComment ==
        dp.get .tokComment &&
     b.get .selection == dp.get .selection && b.radiusPx == dp.radiusPx && b.isComplete) s!"{bb}"
  check "T1 theme.conf: the report message names the count and the first line"
    (ThemeSpec.badLinesMessage "theme.conf" bb ==
        some "theme.conf: 6 lines ignored (first: line 1)") ""
  let (e, eb) := ThemeSpec.ofTextReport ""
  check "T1 theme.conf: an empty file is the base theme, complete, nothing reported"
    (e == dp.complete && eb.isEmpty) ""
  let (l, _) := ThemeSpec.ofTextReport "token.keyword = #FF0000\n" ThemeSpec.light
  check "T1 theme.conf: missing slots come from the given base (Light+)"
    (l.get .tokKeyword == { fg := .rgb 255 0 0 } && l.get .tokComment ==
        ThemeSpec.light.get .tokComment) ""
  -- a file saved by an editor that writes a byte-order mark: the BOM is skipped
  let (m, mb) := ThemeSpec.ofTextReport "\uFEFFname = Bom\ntoken.keyword = #FF0000\n"
  check "T1 theme.conf: a UTF-8 BOM is skipped, the first line is read (T5-01)"
    (m.name == "Bom" && mb.isEmpty && (ThemeSpec.ofText "\uFEFFname = Bom\n").name == "Bom")
        s!"{m.name} {mb}"
  check "T1 session / UI config: a UTF-8 BOM is skipped too (T5-01)"
    ((Session.ofText "\uFEFFversion = 1\nroot = /w\n").isSome &&
     Session.ignoreReason "\uFEFFversion = 2\n" == "version 2 (this IDEiL reads version 1)" &&
     (UIConfig.ofText "\uFEFFsidebarWidth = 33\n").sidebarWidth == 33) ""

/-- Part 4: commands with no behaviour check elsewhere. The GUI zoom from the menu (smaller,
then back to the default, clamped at the minimum: directions, not step sizes, which V1 changes);
the 16-colour theme; the sidebar and infoview width keys (and the hidden-infoview refusal); the
split's Focus Other Editor Group and Open to the Side; Scratchpad: Clear keeps the history;
Lean: Restart Engine; Shift-F6 cycles the focus backwards. -/
def part4 (check : Check) : IO Unit := do
  -- GUI zoom through the menu bar (the path MacMenuBar pins for Zoom In)
  let idOf (c : Command) : Nat := (Menu.flat.findIdx? (·.cmd == some c)).getD 0
  -- `false`: a step failed, the rest of `part4` is skipped (as before the temp dir was a wrapper)
  let go ← withTempDir fun tmp => do
    IO.FS.writeFile (tmp / "z.lean") "def z := 1\n"
    let r ← Stub.new 120 30
    let b := Stub.backend r
    let st ← initialState #[tmp / "z.lean"] "" 120 30
    let st := { st with isGui := true }
    r.menuRef.set #[idOf .zoomOut]
    let some sh ← step b {} { st } | check "T1 zoom step" false ""; return false
    let outPx := sh.fontPx
    check "T1 GUI zoom: View > Zoom Out makes the font smaller and reloads it"
      (outPx < defaultFontPx && (← r.fontRef.get) == outPx) s!"{outPx}"
    let mut shm := sh
    for _ in [0:40] do
      r.menuRef.set #[idOf .zoomOut]
      let some sh' ← step b {} shm | break
      shm := sh'
    check "T1 GUI zoom: Zoom Out stops at the smallest size" (shm.fontPx == minFontPx)
        s!"{shm.fontPx}"
    r.menuRef.set #[idOf .zoomReset]
    let some sh2 ← step b {} shm | check "T1 zoom reset step" false ""; return false
    check "T1 GUI zoom: View > Reset Zoom returns to the default size" (sh2.fontPx == defaultFontPx)
        s!"{sh2.fontPx}"
    pure true
  unless go do return
  -- the 16-colour theme
  let t0 : State := { docs := #[tdoc "/t1/a.lean"], cols := 100, rows := 30 }
  let (t1, tc) := Command.run .themeDark16 t0
  check "T1 theme: Preferences: Dark 16-Colour Theme applies the preset and repaints"
    (t1.themeSpec == .dark16 && tc.contains .redraw) s!"{repr tc}"
  -- the width keys
  let w0 := { t0 with prefs := { t0.prefs with sidebar := true, infoview := true } }
  let (w1, _) := update w0 (.key .right { ctrl := true, shift := true })
  let (w2, _) := update w1 (.key .left { ctrl := true, shift := true })
  check "T1 widths: Ctrl-Shift-Right / Left widen and narrow the sidebar by 2"
    (w1.prefs.sidebarWidth == w0.prefs.sidebarWidth + 2 && w2.prefs.sidebarWidth ==
        w0.prefs.sidebarWidth) ""
  let (i1, _) := update w0 (.key .left { ctrl := true, alt := true })
  let (i2, _) := update i1 (.key .right { ctrl := true, alt := true })
  check "T1 widths: Ctrl-Alt-Left / Right widen and narrow the infoview by 2"
    (i1.prefs.infoWidth == w0.prefs.infoWidth + 2 && i2.prefs.infoWidth == w0.prefs.infoWidth) ""
  let (h1, _) :=
      Command.run .infoviewNarrower { w0 with prefs := { w0.prefs with infoview := false } }
  check "T1 widths: the infoview keys refuse while it is hidden"
      (h1.message.startsWith "The infoview is hidden") h1.message
  -- the split: focus the other group, open the active tab to the side
  let sp : State := { docs := #[tdoc "/t1/a.lean", tdoc "/t1/b.lean"], cols := 140, rows := 30 }
  let (sp1, _) := Command.run .splitEditor sp
  let (sp2, _) := Command.run .focusOtherGroup sp1
  let (sp3, _) := Command.run .focusOtherGroup sp2
  check "T1 split: Focus Other Editor Group toggles between the two groups"
    (sp1.activeGroup == 1 && sp2.activeGroup == 0 && sp3.activeGroup == 1) ""
  let (o1, _) := Command.run .focusOtherGroup (Command.run .focusOtherGroup sp1).1
  let o0 := (Command.run .focusOtherGroup o1).1
  let (o2, _) := Command.run .openToSide o0
  check "T1 split: Open to the Side shows the active tab in the other group, focused there"
    (o0.activeGroup == 0 && o2.activeGroup == 1 && o2.cur.doc.path == o0.cur.doc.path)
        s!"{o2.cur.doc.path}"
  let (n1, _) := Command.run .openToSide sp
  check "T1 split: Open to the Side without a split splits first"
      (n1.isSplit && n1.cur.doc.path == sp.cur.doc.path) ""
  -- the scratchpad's Clear: output gone, history kept
  let sc := { t0 with scratch :=
                        { history := #["#eval 1"], rows :=
                            #[{ text := "#eval 1", kind := .cmd }, { text := "1", kind := .ok }] } }
  let (sc1, _) := Command.run .scratchClear sc
  check "T1 scratchpad: Clear empties the output, keeps the history, shows the panel"
    (sc1.scratch.rows.isEmpty && sc1.scratch.history == #["#eval 1"] && sc1.message ==
        RunScratch.clearedMsg) sc1.message
  -- Restart Engine
  let (re1, rec1) := Command.run .restartEngine t0
  check "T1 engine: Lean: Restart Engine asks the shell to restart, says so"
    (rec1.contains .restartEngine && re1.message == "Restarting engine") re1.message
  -- Shift-F6: the focus cycles backwards (the reverse of F6)
  let f0 := { w0 with focus := .editor }
  let fwd := (update f0 (.key (.fn 6) {})).1
  let back := (update fwd (.key (.fn 6) { shift := true })).1
  check "T1 focus: Shift-F6 undoes F6" (fwd.focus != .editor && back.focus == .editor)
      s!"{repr fwd.focus}"

-- the parts, in order (each later part appends one line here)
/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  part1 check
  part2 check
  part3 check
  part4 check

end FeatureGaps
