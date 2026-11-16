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

/-!
# Markdown preview tests

Checks for the Markdown preview and the hover markdown, run from `LeanTests/Gui.lean`'s `main`:
the `renderPlain` dumps of `tests/fixtures/md/*.md` (width 60, and 30 for `basic`), the styles of
`render`, folding, `headingToggles`, the preview tab (open, live refresh after 300 ms, Enter on
headings and links, Esc, the commands' messages), the context menus, the hover box (rows and the
`mdCode` cell), the stub (`deco hline` under the H1 row, `[Edit source]` switches tabs) and the
cells `tests/gui/markdown_mouse.txt` clicks.

## References

* `docs/decisions/WP4-C2-markdown.md`
-/

namespace MarkdownPreview

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LeanTests.Support (Flow.mouseOnly Flow.presses Flow.hasStep Flow.expects)

private def fix : System.FilePath := "tests/fixtures/md"

private def linesOf (txt : String) : Array String :=
  let ls := (txt.splitOn "\n").toArray
  if ls.back? == some "" then ls.pop else ls

private def rowsOf (scr : Screen) : List String := (List.range scr.rows).map scr.rowText

/-- The style of the first character of `needle` in the logical lines `ls` (segment walk). -/
def styleOf (ls : Array Infoview.Line) (needle : String) : Option Style :=
  ls.findSome? fun l => l.segs.findSome? fun (t, st) => if (t.splitOn needle).length > 1 then
    some st else none

/-- The state `IdeilGui.run` builds for `gui-drive.sh` (command bar on, chrome off, tree shown). -/
def guiState (st : State) (cols rows : Nat) : State :=
  let st :=
    { st with cols, rows, isGui := true, theme := Theme.gui,
              prefs := { st.prefs with sidebar := true } }
  ((st.withBar none).withChrome (some "off")).ensureVisible

/-- `tests/gui/markdown_mouse.txt`'s cells (window 100 × 32, one tab basic.md): the H1 row of
the preview, `[Edit source]`, the source tab in the tab bar, the tab menu's `Open Preview to the
Side` row. -/
def scriptHeading : Nat × Nat := (40, 3)
private def scriptEdit : Nat × Nat := (55, 2)
private def scriptTab : Nat × Nat := (33, 1)
private def scriptSide : Nat × Nat := (38, 6)

/-- The Markdown preview checks. -/
def run (check : Check) : IO Unit := do
  -- 1. dumps
  for (f, w, exp) in [("basic", 60, "basic.expected.txt"), ("basic", 30, "basic.30.expected.txt"),
      ("lists", 60, "lists.expected.txt"), ("code", 60, "code.expected.txt"),
      ("table", 60, "table.expected.txt"), ("links", 60, "links.expected.txt")] do
    let src ← IO.FS.readFile (fix / s!"{f}.md")
    let want := linesOf (← IO.FS.readFile (fix / exp))
    let got := Markdown.renderPlain src w
    check s!"dump {f}.md at {w} (C2)" (got == want) s!"{got}"
  -- 2. styles
  let th : Theme := {}
  let ls := Markdown.render "# Title\n\nSome `foo` and **bold** and *em* and [x](b.md).\n" 60 th
  check "heading in mdHeading bold (C2)" ((styleOf ls "Title") == some th.mdHeading &&
    th.mdHeading.bold) s!"{repr (styleOf ls "Title")}"
  check "code span in mdCode, no backticks (C2)"
    ((styleOf ls "foo").map (·.fg) == some th.mdCode.fg &&
    !(Markdown.renderPlain "`foo`" 60).any (·.contains '`')) ""
  check "**x** bold (C2)" ((styleOf ls "bold").any (·.bold)) ""
  check "*x* italic + mdEmph.fg (C2)" ((styleOf ls "em").any fun st => st.italic && st.fg ==
    th.mdEmph.fg) ""
  let para := ls.find? (·.spans.size > 0)
  check "link span kind link with url (C2)" ((para.bind (·.spans[0]?)).any fun (_, _, r) =>
    r.kind == "link" && r.name? == some "b.md") ""
  check "link text in mdLink, underlined (C2)" ((styleOf ls "x").any (·.underline)) ""
  let lean := Markdown.render "```lean\ntheorem foo : True := trivial\n```\n" 60 th
  check "fenced lean: theorem in token .keyword (C2)"
    (styleOf lean "theorem" == some (th.token .keyword)) s!"{repr (styleOf lean "theorem")}"
  check "entity &amp; → & (C2)" (Markdown.renderPlain "a &amp; b" 60 == #["a & b"] &&
    Markdown.decodeEntities "&lt;&#65;&#x42;" == "<AB") ""
  check "<br> stripped (C2)" (Markdown.renderPlain "a<br>b" 60 == #["a b"])
    s!"{Markdown.renderPlain "a<br>b" 60}"
  -- 3. folding
  let doc := "# One\n\nbody one\n\n## Sub\n\nsub body\n\n# Two\n\nbody two\n"
  let folded := Markdown.renderPlain doc 60 |>.size
  let f0 := Infoview.rowStrings (Infoview.layoutLines (Markdown.render doc 60 th #[0]) 60).rows
  check "collapsed #[0] hides the H1 body, shows ▸ (C2)"
    (f0 == #["▸ One", "", "▾ Two", "", "body two"]) s!"{f0} {folded}"
  check "headingToggles (C2)" (Markdown.headingToggles (Markdown.render doc 60 th) == #[0, 2, 4])
    s!"{Markdown.headingToggles (Markdown.render doc 60 th)}"
  check "layoutLines: toggle on the heading rows (C2)"
    ((Infoview.layoutLines (Markdown.render doc 60 th) 60).toggles[0]? ==
    some (some (.mdHeading 0))) ""
  -- 4. the preview tab
  let text := "# Title\n\nsome *text* and `code`\n\n[x](b.md) and [web](https://example.com)\n"
  let s0 : State :=
    { docs := #[{ buf := Buffer.ofString text, doc := { path := "/d/a.md" }, lang := .markdown }],
      cols := 80, rows := 24 }
  let (s, cs) := Command.run .mdPreview s0
  check "open: tab Preview: a.md, read-only, active (C2)"
    (s.docs.size == 2 && s.active == 1 && s.cur.readOnly &&
    s.cur.tabName == "Preview: a.md" && s.cur.kind == .markdown "/d/a.md" && s.cur.previewOf ==
      some "/d/a.md" &&
    cs.contains .docSwitched) s!"{s.cur.tabName}"
  check "open: buf lines == renderPlain (C2)"
    (s.buf.lines == Markdown.renderPlain text (layout s).text.w) s!"{s.buf.lines}"
  check "open: no infoview on the preview (C2)" ((layout s).infoview.isEmpty) ""
  let scr := render s 80 24
  check "draw: toolbar and ▾ Title, no cursor (C2)"
    ((rowsOf scr).any
    (fun r => (r.splitOn "Preview: a.md  [Edit source] [Open to the side]").length > 1) &&
    (rowsOf scr).any (fun r => (r.splitOn "▾ Title").length > 1) && scr.cursor.isNone)
      s!"{rowsOf scr}"
  let (sAgain, _) := Command.run .mdPreview (s.switchTab 0).1
  check "open again: focuses the same preview (C2)" (sAgain.docs.size == 2 && sAgain.active == 1) ""
  -- live refresh: type in the source, re-render on the tick 300 ms later
  let (sSrc, _) := s.switchTab 0
  let sT := (update (sSrc.setBuf (sSrc.buf.setCursor ⟨0, 7⟩)) (.key (.char 'X') {})).1
  check "edit: the preview waits (dueAt) (C2)"
    ((sT.docs[1]!.md.dueAt) == some 300 && !(sT.docs[1]!.md.text.contains 'X'))
    s!"{repr sT.docs[1]!.md.dueAt}"
  let sT2 := (update sT (.tick 200)).1
  check "edit: not before 300 ms (C2)" (!(sT2.docs[1]!.md.text.contains 'X')) ""
  let sT3 := (update sT2 (.tick 300)).1
  check "edit: re-rendered on the tick at 300 ms (C2)"
    ((sT3.docs[1]!.buf.lines[0]?) == some "▾ TitleX") s!"{sT3.docs[1]!.buf.lines}"
  -- Enter on the heading row folds
  let sF := (updateKey s .enter).1
  check "Enter on a heading folds it (C2)" (sF.cur.md.collapsed == #[0] && sF.buf.lines ==
    #["▸ Title"]) s!"{sF.buf.lines}"
  let sU := (updateKey sF .enter).1
  check "Enter again unfolds (C2)" (sU.cur.md.collapsed.isEmpty && sU.buf.lines.size ==
    s.buf.lines.size) ""
  -- Enter on the link row
  let linkRow := (s.buf.lines.findIdx? (·.startsWith "x and web")).getD 0
  let sL := s.setBuf (s.buf.setCursor ⟨linkRow, 0⟩)
  let (_, cL) := updateKey sL .enter
  check "Enter on [x](b.md) → .openFile /d/b.md (C2)" (cL.contains (.openFile "/d/b.md"))
    s!"{repr cL}"
  check "followLink http → openUrl (C2)" ((sL.followLink "/d/a.md" "https://example.com").2 == #[.openUrl "https://example.com"]) ""
  check "followLink relative with anchor (C2)" ((sL.followLink "/d/a.md" "sub/c.md#x").2 ==
    #[.openFile "/d/sub/c.md"]) ""
  let sAnc := (sL.followLink "/d/a.md" "#title").1
  check "followLink #anchor scrolls to the heading (C2)" (sAnc.buf.cur.line == 0) ""
  -- mouse: a press on the link cell, on the heading row
  let l := layout s
  let lx := l.text.x
  let (_, cM) :=
    update s (.mouse { kind := .press, button := .left, col := lx, row := l.text.y + 1 + linkRow })
  check "mouse: press on a link opens it (C2)" (cM.contains (.openFile "/d/b.md")) s!"{repr cM}"
  let sMh :=
    (update s (.mouse { kind := .press, button := .left, col := lx + 3, row := l.text.y + 1 })).1
  check "mouse: press on a heading row folds (C2)" (sMh.cur.md.collapsed == #[0]) ""
  let (_, cE) :=
    update s
    (.mouse { kind := .press, button := .left, col := l.text.x + 15 + 2 + 1, row := l.text.y })
  check "mouse: [Edit source] opens the source (C2)" (cE.contains (.openFile "/d/a.md"))
    s!"{repr cE}"
  check "pointer: hand over a link, a button, a heading (C2)"
    (s.mdPointer? lx (l.text.y + 1 + linkRow) == some true &&
    s.mdPointer? (l.text.x + 18) l.text.y == some true && s.mdPointer? (lx + 3) (l.text.y + 1) ==
      some true &&
    s.mdPointer? (l.text.x + 30) (l.text.y + 3) == some false) ""
  -- Esc closes; commands elsewhere
  let sEsc := (updateKey s .esc).1
  check "Esc closes the preview (C2)" (sEsc.docs.size == 1 && !sEsc.cur.kind.isMarkdown) ""
  let sLean : State :=
    { docs := #[{ buf := Buffer.ofString "def x := 1\n", doc := { path := "x.lean" } }] }
  check "mdPreview on a .lean tab → message (C2)" ((Command.run .mdPreview sLean).1.message ==
    "Markdown: Open Preview: the active tab is not a Markdown file" &&
      (Command.run .mdPreview sLean).1.docs.size == 1) ""
  -- to the side = the other editor group (a second tab when too narrow to split)
  check "mdPreviewSide opens the preview in the other group (C2, C4)"
    ((Command.run .mdPreviewSide s0).1.isSplit &&
    (Command.run .mdPreviewSide s0).1.cur.kind.isMarkdown &&
      (Command.run .mdPreviewSide { s0 with cols := 60 }).1.docs.size == 2) ""
  check "commands: titles, palette, keys (C2)"
    (Command.mdPreview.title == "Markdown: Open Preview" &&
    Command.mdPreviewSide.title == "Markdown: Open Preview to the Side" && Command.all.contains
      .mdPreview &&
    KeyMap.lookup .editor (.key (.ctrl 'v') { shift := true }) == some .mdPreview) ""
  -- closing the source keeps the preview
  let sC := (s.closeTabNow 0).1
  check "closing the source keeps the preview (C2)" (sC.docs.size == 1 && sC.cur.kind.isMarkdown &&
    (updateKey sC .enter).1.cur.md.collapsed == #[0]) ""
  -- context menus
  let tm := ContextMenu.forText false false false true (markdown := true)
  check "text menu: Open Preview / to the Side (C2)"
    (tm.any (·.title == "Open Preview") && tm.any (·.title == "Open Preview to the Side")) ""
  let tb := ContextMenu.forTab 0 true false true (markdown := true)
  check "tab menu: Open Preview to the Side (C2)" (tb.any (·.action == .previewTab 0 true)) ""
  check "View menu entries (C2)" ((Menu.menus.find? (·.1 == "View")).any fun (_, its) =>
    (its.any fun it => it.title == "Markdown: Open Preview") && its.any fun it => it.title ==
      "Open Preview to the Side") ""
  -- 5. hover
  let h : UIHover := { signature := "f : Nat", doc := "Use `foo` **now**" }
  let (hl, _) := Hover.layoutLines h
  check "hover: foo without backticks, now without stars (C2)" (hl == #["f : Nat", "Use foo now"])
    s!"{hl}"
  let sh : State := { docs := #[{ buf := Buffer.ofString "abc\n", doc := { path := "h.lean" } }],
                      cols := 80, rows := 24 }
  let sh := { sh with hover? := some (Hover.ofAnswer h ⟨0, 0⟩) }
  let hscr := render sh 80 24
  let hit := (List.range 24).findSome? fun y =>
    let r := hscr.rowText y
    match r.splitOn "Use foo now" with
    | a :: _ :: _ => some (y, a.length + 4)
    | _ => none
  check "drawHover: the cell of foo has mdCode.fg (C2)" (hit.any fun (y, x) =>
    (hscr.get y x).ch == 'f' && (hscr.get y x).style.fg == sh.theme.mdCode.fg &&
    (hscr.get y (x + 4)).style.bold) s!"{hit}"
  -- 6. stub: a GUI preview tab
  let gtext ← IO.FS.readFile (fix / "basic.md")
  let g0 :=
    guiState
    { docs := #[{ buf := Buffer.ofString gtext, doc := { path := fix / "basic.md" },
                  lang := .markdown }] } 100 32
  let (g, _) := Command.run .mdPreview g0
  let gl := layout g
  let r ← Stub.new 100 32
  let b := Stub.backend r
  let some sh1 ← step b {} { st := g } | check "md step" false ""; return
  let log ← Stub.take r
  let want := s!"deco hline {gl.text.y + 1} {gl.text.x} {gl.text.w} bottom"
  check "stub: deco hline under the H1 row (C2)" (log.any (·.startsWith want))
    s!"{want} {log.filter (·.startsWith "deco hline")}"
  r.mouseRef.set #[{ kind := .press, button := .left, col := scriptEdit.1, row := scriptEdit.2 },
    { kind := .release, button := .left, col := scriptEdit.1, row := scriptEdit.2 }]
  let some _ ← step b {} sh1 | check "md step 2" false ""; return
  let log2 ← Stub.take r
  check "stub: [Edit source] switches to the source tab (C2)"
    (log2.contains "title basic.md — IDEiL") s!"{log2.filter (·.startsWith "title")}"
  -- 7. the script's cells (100 × 32, one tab basic.md, then the preview)
  check "script cells: the H1 row and [Edit source] (C2)" (RunMarkdown.rowAt g gl scriptHeading.2 ==
    some 0 &&
    RunMarkdown.headingAt? g.cur 0 == some 0 && RunMarkdown.buttonAt gl (fix / "basic.md")
      scriptEdit.1 scriptEdit.2 == some .editSource)
    s!"{repr gl.text}"
  let gSrc := (g.switchTab 0).1
  check "script cells: the source tab (C2)" ((gSrc.tabAt (layout gSrc).tabBar.x scriptTab.1).map
    (·.1) == some 0 &&
    (layout gSrc).tabBar.contains scriptTab.1 scriptTab.2) s!"{repr (layout gSrc).tabBar}"
  let gMenu := gSrc.openContextMenu scriptTab.1 scriptTab.2
  let side? := match gMenu.overlay with
    | some (.contextMenu m) =>
      (m.rowAt scriptSide.1 scriptSide.2).bind (m.items[·]?) |>.map (·.title)
    | _ => none
  check "script cells: the tab menu's Open Preview to the Side (C2)"
    (side? == some "Open Preview to the Side")
    s!"{side?} {repr (match gMenu.overlay with | some (.contextMenu m) => some m.rect | _ => none)}"
  let script ← IO.FS.readFile "tests/gui/markdown_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: mouse-only steps (C2)" (steps.size > 5 && Flow.mouseOnly script) ""
  check "script: presses the heading, Edit source, the tab and the menu row by name (C2)"
    (Flow.presses script ["text:▾_Rokicki's_Constant", "text:[Edit_source]", "tab:basic.md",
      "menu.item:Open_Preview_to_the_Side"] && Flow.expects script ≥ 6) ""

end MarkdownPreview
