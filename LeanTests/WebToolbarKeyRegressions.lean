/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Regression tests for the findings of a QA pass of the manual, the Help menu and the bundle

Run from `LeanTests/Gui.lean`'s `main` (`docs/qa/BUGS.md`, `docs/status/WP6-F5.md`). One section
per finding:

1. Two web tabs side by side: each group's toolbar is drawn over its own page, and both groups'
   toolbars are named targets (`web:*` in the focused group, `web:2:*` in the other).
2. A regular expression's step budget that stops a long line's search is visible: `findAll`'s
   flag, the find bar's count (`n+ (stopped early)`), Find in Files' truncated flag (and the next
   files are still searched).
3. The macOS app's keys are VS Code for Mac's defaults (`docs/decisions/WP6-F5-keys.md`): each
   key typed as the app receives it reaches its command, VS Code's keys for commands IDEiL lacks
   reach nothing, the terminal keeps its keys; the menus show the new keys; Copy Line Up, Indent
   Line and Outdent Line on buffers; Cmd-[ decodes.
-/

namespace WebToolbarKeyRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-! ### two web tabs side by side -/

/-- The x of every text op of the web toolbars, with its text. -/
def toolbarTexts (s : State) : Array (Nat × String) :=
  (PxWeb.ops s).filterMap fun | .text x _ t _ _ _ => some (x, t) | _ => none

private def webSplitChecks (check : Check) : IO Unit := do
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let (g2, _) := g1.prepareFrame.openWebTab "http://127.0.0.1:9000/index.html" "Docs"
  let (sp, _) := Command.moveTabToOther.run g2.prepareFrame
  let sp := sp.prepareFrame
  -- the focused group's toolbar: no later op of the frame paints over its ⟳
  let all := PxChrome.ops sp
  let ts := PxTargets.targets sp
  let covered (n : String) : Bool := match ts.find? (·.1 == n) with
    | none => true
    | some (_, r) =>
      let i0 := (all.toList.zipIdx.find? fun (o, _) => match o with
        | .icon _ x y _ _ => x ≥ r.x && x < r.x + r.w && y ≥ r.y && y < r.y + r.h
        | _ => false).map (·.2)
      match i0 with
      | none => true
      | some i => all.toList.zipIdx.any fun (o, j) => j > i && match o with
        | .rect x y w h _ _ => x ≤ r.x && r.x < x + w && y ≤ r.y + 2 && r.y + 2 < y + h
        | _ => false
  check "F-5 split, a web tab in each group: the focused group's ⟳ is drawn and stays visible"
    (sp.isSplit && !covered "web:reload") s!"{ts.filter (·.1.startsWith "web") |>.map (·.1)}"
  check "F-5 split, a web tab in each group: the other group's ⟳ too"
    (!covered "web:2:reload") ""
  check "F-5 split: each group's toolbar is a set of named targets, the other's with 2:"
    (["back", "forward", "reload", "url", "lean", "browser", "detach"].all fun a =>
      ts.any (·.1 == s!"web:{a}") && ts.any (·.1 == s!"web:2:{a}")) ""
  let rOf (n : String) := (ts.find? (·.1 == n)).map (·.2.x) |>.getD 0
  check "F-5 split: the focused (right) group's toolbar right of the other's"
    (rOf "web:back" > rOf "web:2:detach") s!"{rOf "web:back"} {rOf "web:2:detach"}"
  check "F-5 split: the other group's ◀ has the same tooltip"
    (PxTargets.tooltipText "web:2:back" == some "Back") ""
  -- a lone web tab in the other group, the focus on a text tab: its toolbar has names too
  let (f, _) := Command.focusOtherGroup.run sp
  let (f, _) := Command.moveTabToOther.run f.prepareFrame
  -- the text tab's group in front
  let (f, _) := if f.prepareFrame.cur.kind.isWeb then
    Command.focusOtherGroup.run f.prepareFrame else (f, #[])
  let f := f.prepareFrame
  let tf := PxTargets.targets f
  check "F-5 split, the web tab only in the other group: web:2:* names, no web:*"
    (f.isSplit && tf.any (·.1 == "web:2:reload") && !tf.any (·.1 == "web:reload"))
    s!"{f.cur.tabName} {f.otherCur?.map (·.tabName)} \
      {tf.filter (·.1.startsWith "web") |>.map (·.1)}"

/-! ### the step budget is visible -/

private def budgetChecks (check : Check) : IO Unit := do
  let line := String.ofList (List.replicate 20000 'a')
  let some r := (Regex.compile "a*x|a" true).toOption | check "F-5 compile" false ""; return
  let (ms, cut) := r.findAll line
  check "F-5 findAll keeps the budget's flag: a*x|a on 20,000 a, cut, fewer matches"
    (cut && ms.size < 20000) s!"{ms.size} {cut}"
  let some r2 := (Regex.compile "a+" true).toOption | check "F-5 compile" false ""; return
  check "F-5 findAll: a search that ends is not flagged" (!(r2.findAll line).2) ""
  let f : FindState := { query := "a*x|a", regex := true }
  let f := f.recompute "/w/x.txt" #[line, "a"] ⟨0, 0⟩
  check "F-5 find bar: the count says the search stopped early"
    (f.cutLines == 1 && (f.countText.splitOn "+ (stopped early)").length > 1) f.countText
  let g : FindState := { query := "a+", regex := true }
  let g := g.recompute "/w/x.txt" #[line, "a"] ⟨0, 0⟩
  check "F-5 find bar: a complete search has a plain count"
    (g.cutLines == 0 && g.countText == "1/2")
    g.countText
  let root : System.FilePath := s!"/tmp/ideil-f5-budget-{← IO.monoNanosNow}"
  try
    IO.FS.createDirAll root
    IO.FS.writeFile (root / "a-long.txt") (line ++ "\n")
    IO.FS.writeFile (root / "b.txt") "xa\n"
    let (hs, trunc) ← Ideil.Project.Search.searchFiles root { text := "a*x|a", regex := true }
    check "F-5 Find in Files: truncated by the budget, the next file still searched"
      (trunc && hs.any (·.path == root / "b.txt")) s!"{hs.size} {trunc}"
  finally
    try IO.FS.removeDirAll root catch _ => pure ()

/-! ### the macOS app's keys (VS Code for Mac) -/

/-- Cmd plus a key as the macOS app receives it (Cmd sets Ctrl and Cmd). -/
private def cmdK (k : Key) (shift alt : Bool := false) : Event :=
  .key k { ctrl := true, cmd := true, shift, alt }

/-- The Control key itself plus a key. -/
private def ctlK (k : Key) (shift : Bool := false) : Event := .key k { ctrl := true, shift }

private def keyChecks (check : Check) : IO Unit := do
  let app (f : Focus) (e : Event) : Option Command := KeyMap.lookup f e true
  let ch (e : Event) : Option Command := KeyMap.lookupChord .editor e true
  let want : List (String × Option Command × Option Command) := [
    ("Cmd-O Open File…", app .editor (cmdK (.ctrl 'o')), some .openFileDialog),
    ("Control-minus Go Back", app .editor (ctlK (.char '-')), some .back),
    ("Cmd-G Find Next", app .editor (cmdK (.ctrl 'g')), some .findNext),
    ("Cmd-Shift-G Find Previous", app .editor (cmdK (.ctrl 'g') (shift := true)), some .findPrev),
    ("Control-G Go to Line", app .editor (ctlK (.ctrl 'g')), some .gotoLine),
    ("F12 Go to Definition", app .editor (.key (.fn 12)), some .gotoDefinition),
    ("Cmd-] Indent Line", app .editor (cmdK (.ctrl ']')), some .indentLines),
    ("Cmd-[ Outdent Line", app .editor (cmdK (.char '[')), some .outdentLines),
    ("Option-Shift-Down Copy Line Down", app .editor (.key .down { shift := true, alt := true }),
      some .duplicateLine),
    ("Option-Shift-Up Copy Line Up", app .editor (.key .up { shift := true, alt := true }),
      some .copyLineUp),
    ("Option-Cmd-F Replace", app .editor (cmdK (.ctrl 'f') (alt := true)), some .findReplace),
    ("F8 Next Problem", app .editor (.key (.fn 8)), some .nextDiag),
    ("Shift-F8 Previous Problem", app .editor (.key (.fn 8) { shift := true }), some .prevDiag),
    ("Cmd-P Go to File", app .editor (cmdK (.ctrl 'p')), some .quickOpen),
    ("Cmd-Shift-P palette", app .editor (cmdK (.ctrl 'p') (shift := true)), some .palette),
    ("Cmd-B side bar", app .editor (cmdK (.ctrl 'b')), some .toggleSidebar),
    ("Cmd-J panel", app .editor (cmdK (.ctrl 'j')), some .togglePanel),
    ("Control-` terminal", app .editor (ctlK (.char '`')), some .toggleTerminal),
    ("Control-Shift-` new terminal", app .editor (ctlK (.char '`') (shift := true)),
      some .newTerminal),
    ("Cmd-\\ split", app .editor (cmdK (.ctrl '\\')), some .splitEditor),
    ("Cmd-W close", app .editor (cmdK (.ctrl 'w')), some .closeTab),
    ("Cmd-/ comment", app .editor (cmdK (.ctrl '/')), some .toggleComment),
    ("Cmd-F find", app .editor (cmdK (.ctrl 'f')), some .find),
    ("Cmd-Shift-F find in files", app .editor (cmdK (.ctrl 'f') (shift := true)),
      some .findInFiles),
    ("Cmd-S save", app .editor (cmdK (.ctrl 's')), some .save),
    ("Option-Cmd-S save all", app .editor (cmdK (.ctrl 's') (alt := true)), some .saveAll),
    ("Cmd-Z undo", app .editor (cmdK (.ctrl 'z')), some .undo),
    ("Cmd-Shift-Z redo", app .editor (cmdK (.ctrl 'z') (shift := true)), some .redo),
    ("Cmd-N new file", app .editor (cmdK (.ctrl 'n')), some .newFile),
    ("Option-Cmd-T close others", app .editor (cmdK (.ctrl 't') (alt := true)),
      some .closeOtherTabs),
    ("Option-Cmd-Right next editor", app .editor (cmdK .right (alt := true)), some .nextTab),
    ("Option-Cmd-Left previous editor", app .editor (cmdK .left (alt := true)), some .prevTab),
    ("Control-R open recent", app .editor (ctlK (.ctrl 'r')), some .openRecent),
    ("Cmd-R restart (IDEiL's, no VS Code default)", app .editor (cmdK (.ctrl 'r')),
      some .restartEngine),
    ("Cmd-Shift-Enter infoview (the Lean extension's)", app .editor
      (cmdK .enter (shift := true)), some .toggleInfoview),
    -- VS Code's keys for commands IDEiL has not: nothing
    ("Cmd-L (expand line selection): none", app .editor (cmdK (.ctrl 'l')), none),
    ("Cmd-E (selection to find): none", app .editor (cmdK (.ctrl 'e')), none),
    ("Cmd-D (add next match): none", app .editor (cmdK (.ctrl 'd')), none),
    ("Cmd-T Go to Symbol in Workspace", app .editor (cmdK (.ctrl 't')), some .workspaceSymbols),
    ("Cmd-0 (focus side bar): none", app .editor (cmdK (.char '0')), none),
    ("Cmd-Shift-D (Run and Debug): none", app .editor (cmdK (.ctrl 'd') (shift := true)), none),
    ("Control-H (delete left): none", app .editor (ctlK (.ctrl 'h')), none),
    ("F4: none", app .editor (.key (.fn 4)), none), ("F5: none", app .editor (.key (.fn 5)), none),
    ("F7: none", app .editor (.key (.fn 7)), none), ("F9: none", app .editor (.key (.fn 9)), none),
    ("F10: none", app .editor (.key (.fn 10)), none),
    -- chords
    ("Cmd-K Cmd-I hover", ch (cmdK (.ctrl 'i')), some .hover),
    ("Cmd-K M language", ch (.key (.char 'm')), some .changeLanguage),
    ("Cmd-K Cmd-T theme", ch (cmdK (.ctrl 't')), some .colorTheme),
    ("Cmd-K Cmd-S key reference", ch (cmdK (.ctrl 's')), some .help),
    ("Cmd-K P copy path", ch (.key (.char 'p')), some .copyPath),
    ("Cmd-K F close folder", ch (.key (.char 'f')), some .closeWorkspace),
    ("Cmd-K Cmd-P: none", ch (cmdK (.ctrl 'p')), none),
    ("Cmd-K Cmd-C: none", ch (cmdK (.ctrl 'c')), none),
    ("Cmd-K Cmd-F: none", ch (cmdK (.ctrl 'f')), none),
    ("Cmd-K O: none", ch (.key (.char 'o')), none)]
  let bad := want.filter fun (_, got, w) => got != w
  check "F-5 keys: the macOS app's keys are VS Code for Mac's"
    bad.isEmpty s!"{want.length} keys; {bad.map fun (n, g, _) => s!"{n}: {repr g}"}"
  -- the terminal keeps its keys
  let tui (e : Event) : Option Command := KeyMap.lookup .editor e false
  check "F-5 keys: the terminal keeps Ctrl-G, Ctrl-O, Ctrl-D, Ctrl-E, F9, F7, Ctrl-T, Ctrl-L"
    (tui (.key (.ctrl 'g')) == some .gotoLine && tui (.key (.ctrl 'o')) == some .back &&
      tui (.key (.ctrl 'd')) == some .duplicateLine && tui (.key (.ctrl 'e')) == some .nextDiag &&
      tui (.key (.fn 9)) == some .toggleInfoview && tui (.key (.fn 7)) == some .build &&
      tui (.key (.ctrl 't')) == some .outline && tui (.key (.ctrl 'l')) == some .redraw &&
      KeyMap.lookupChord .editor (.key (.ctrl 'p')) false == some .pinInfoview) ""
  -- the labels the app shows (menus, palette, key reference)
  if KeyMap.macGui true then
    check "F-5 keys: the app shows Cmd-O / Ctrl-G / Cmd-G / Cmd-] / Option-Shift-Down"
      (KeyMap.guiKeysFor .openFileDialog == #["Cmd-O"] && KeyMap.guiKeysFor .gotoLine == #["Ctrl-G"]
        && KeyMap.guiKeysFor .findNext == #["Cmd-G", "F3"] &&
        KeyMap.guiKeysFor .indentLines == #["Cmd-]"] &&
        KeyMap.guiKeysFor .duplicateLine == #["Alt-Shift-Down"] &&
        KeyMap.guiKeysFor .back == #["Ctrl--"]) s!"{KeyMap.guiKeysFor .findNext}"
    check "F-5 menus: Open File… ⌘O, Go to Line ⌃G, Find Next ⌘G, Open Recent ⌃R"
      (IdeilGui.Menu.keySpec (IdeilGui.Menu.keyEquiv .openFileDialog) == "1o" &&
        IdeilGui.Menu.keySpec (IdeilGui.Menu.keyEquiv .gotoLine) == "8g" &&
        IdeilGui.Menu.keySpec (IdeilGui.Menu.keyEquiv .findNext) == "1g" &&
        IdeilGui.Menu.keySpec (IdeilGui.Menu.keyEquiv .openRecent) == "8r")
      s!"{IdeilGui.Menu.keySpec (IdeilGui.Menu.keyEquiv .gotoLine)}"
  -- the editing commands
  let b := (Buffer.ofString "a\n  b\n\nc").setCursor ⟨1, 3⟩
  let (u, _) := Ideil.Edit.LineOps.copyLinesUp b 1 1
  check "F-5 Copy Line Up: the line above itself, the cursor on the upper copy"
    (u.lines == #["a", "  b", "  b", "", "c"] && u.cur == ⟨1, 3⟩) s!"{u.lines} {repr u.cur}"
  let (i1, _) := Ideil.Edit.LineOps.indentLines b 1 3
  check "F-5 Indent Line: two spaces on each line, a blank line of a block left, cursor moves"
    (i1.lines == #["a", "    b", "", "  c"] && i1.cur == ⟨1, 5⟩) s!"{i1.lines} {repr i1.cur}"
  let (i2, _) := Ideil.Edit.LineOps.indentLines (b.setCursor ⟨2, 0⟩) 2 2
  check "F-5 Indent Line: a blank cursor line alone is indented" (i2.lines[2]! == "  ") ""
  let (o1, _) := Ideil.Edit.LineOps.outdentLines (b.setCursor ⟨1, 1⟩) 0 3
  check "F-5 Outdent Line: up to two spaces off each line, the cursor not before column 0"
    (o1.lines == #["a", "b", "", "c"] && o1.cur == ⟨1, 0⟩) s!"{o1.lines} {repr o1.cur}"
  -- the reducer: Option-Shift-Down in the macOS app is not taken by the text keys first
  if KeyMap.macGui true then
    let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
    let g := g.modifyDoc fun d => { d with buf := Buffer.ofString "x\ny" }
    let (g1, _) := update g (.key .down { shift := true, alt := true })
    let (g2, _) := update g (cmdK (.ctrl ']'))
    check "F-5 reducer: Option-Shift-Down copies the line, Cmd-] indents it"
      (g1.buf.lines == #["x", "x", "y"] && g2.buf.lines == #["  x", "y"])
      s!"{g1.buf.lines} {g2.buf.lines}"
  -- Cmd-[ decodes (KEY_LEFT_BRACKET with Cmd)
  let evs := Keys.decodeEvents #[91 ||| Keys.ctrlBit ||| Keys.cmdBit]
  check "F-5 decode: Cmd-[ is [ with Ctrl and Cmd"
    (evs == #[.key (.char '[') { ctrl := true, cmd := true }]) s!"{repr evs}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  webSplitChecks check
  budgetChecks check
  keyChecks check

end WebToolbarKeyRegressions
