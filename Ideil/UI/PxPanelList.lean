/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.PxPanel
import Ideil.UI.PanelRows
import Ideil.UI.Panel
import Ideil.UI.Search

/-!
# The list tabs of the panel in pixels

`PxPanel.problemOps` draws Problems. This module draws the other list tabs with the same 22 point
row component (`list.*` colors, the selection with the focus outline, the hover):

- Search and References, as the search view and references tree of VS Code. A file row is above its
  match rows. The file row has a chevron, the icon of the file, its name and the folder dim. The
  match count is a badge at the right. The match rows are indented. They show the text of the line
  in the UI font, with the match on `editor.findMatchHighlightBackground`, and the line number dim
  at the right.
- Sorries and Audit, as flat rows. The first glyph (`?` `○` `✓` `✗`) is a codicon (warning,
  circle-large-outline, check, error), then come the text and the place dim.
- The messages for an empty list and a running search, in the UI font (the style of
  `PxPanel.emptyOps`).

The cell list stays the truth (the selection, the scroll, Enter, a press on a row). The 22 point
rows show a window that holds the selection.

* A point on a match row stands for its cell row.
* A point on a file row stands for the cell row of its first match (a press jumps there).
* A point on a row whose cell is not in the window of the cell body stands for no cell.

## References

* `docs/design/chrome.md`: the design of the panel lists.
-/

namespace Ideil.UI.PxPanelList

open Ideil.Term PxPanel

/-- The text size of the list (points). -/
def font : Nat := 13

/-- The window: (first shown row, rows that fit), from `windowStart`. -/
def window (s : State) (p : PxLayout) (ds : Array DRow) : Nat × Nat :=
  let n := (bodyRect p).h / VsM.rowH
  (windowStart s n ds, n)

/-- The cell row that a list item stands for (`none`: outside the window of the cell body). -/
def cellRow? (s : State) (i : Nat) (l : Layout := layout s) : Option Nat :=
  let bRows := Panel.buttonRows s.panel.tab s.build.data.running
  let body := l.panel.h - min l.panel.h (1 + bRows)
  let (_, sc) := s.panel.listPos.getD (0, 0)
  let rows := itemCount s
  let sc := min sc (rows - min body rows)
  if sc ≤ i && i < sc + body then some (l.panel.y + 1 + bRows + (i - sc)) else none

/-- The length of the identifier at `col` of `line` (the match of a reference). -/
def identLen (line : String) (col : Nat) : Nat :=
  ((line.drop col).takeWhile Ideil.Core.isIdentChar).toString.length

/-- The glyph of a sorry or audit row as a codicon and color, and the text without the glyph. -/
def glyphIcon (s : State) (t : String) : Option (Nat × Color) × String :=
  let th := s.theme
  let rest := (t.drop 1).trimAsciiStart.toString
  if t.startsWith "?" then (some (Codicon.cp "warning", (th.diag .warning).fg), rest)
  else if t.startsWith "○" then (some (Codicon.cp "circle-large-outline", th.dim.fg), rest)
  else if t.startsWith "✓" then (some (Codicon.cp "check", th.gitAdded.fg), rest)
  else if t.startsWith "✗" then (some (Codicon.cp "error", (th.diag .error).fg), rest)
  else (none, t)

/-- The row of a point in the window: its shown row. -/
def rowAt? (s : State) (p : PxLayout) (x y : Nat) : Option DRow := do
  let b := bodyRect p
  if !b.contains x y then none
  let ds := drows s
  let (start, n) := window s p ds
  -- the drawn row under the point (moved up by the part of a row the wheel scrolled out; the row
  -- after the window, shown in part, has its own cell)
  let sub := viewSub s
  let i := RowScroll.rowAt b.y VsM.rowH sub y
  if i ≥ n + PxPanel.listAfter b n sub then none
  ds[start + i]?

/-- The painter of the rows of the list tabs, in points. Empty unless a list tab with items is
shown. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || !isList s || itemCount s == 0 then return #[]
  let th := s.theme
  let m := s.uiMetrics
  let b := bodyRect p
  if b.h < VsM.rowH then return #[]
  let bg := s.theme.bgOr .panel th.editor.bg
  let ds := drows s
  let (start, n) := window s p ds
  -- the rows moved up by the part of a row the wheel scrolled out, cut at the body
  let (rects, c) := listRows b n (viewSub s)
  let mut out : Array
    ChromeOp :=
    #[.rect b.x b.y b.w (b.h / 2) bg, .rect b.x b.y b.w b.h bg (VsM.radius - 1),
      .clip c.x c.y c.w c.h]
  let (sel, _) := s.panel.listPos.getD (0, 0)
  let focused := s.focus == Focus.panel
  let pn := s.panel
  let root := pn.search.root
  for k in [0:rects.size] do
    let some d := ds[start + k]? | break
    let r := rects[k]!
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    let isSel := d == .item sel || d == .more sel
    if isSel then
      out := out.push
        (.rect r.x r.y r.w r.h
          (s.theme.bgOr (if focused then .listActiveSel else .listInactiveSel) th.tabActiveBg))
      if focused then
        out := out.push (.stroke r.x r.y r.w r.h (s.theme.fgOr .listFocusOutline th.accent.fg) 1)
    else if PxIcons.hovered s r then
      out := out.push (.rect r.x r.y r.w r.h (s.theme.bgOr .listHover th.tabActiveBg))
    let fg := if isSel && focused then s.theme.fgOr .listActiveSel th.editor.fg else th.editor.fg
    match d with
    | .file path cnt first =>
      let rel := Ideil.Core.Path.relToOr path (if pn.tab == .search then root else s.tree.cwd)
      let name := (System.FilePath.mk rel).fileName.getD rel
      let name := if pn.tab == .search then Search.sourceLabel pn.search.hits[first]! ++ name
        else name
      let dir := ((System.FilePath.mk rel).parent.map (·.toString)).getD ""
      let dir := if dir == "." then "" else dir
      -- another file changed since its build: its rows' places may have moved
      let stale := pn.tab == .references && pn.refs.any fun e => e.path == path && e.stale
      let dir := if !stale then dir
        else if dir.isEmpty then RefEntry.staleMark else s!"{dir} {RefEntry.staleMark}"
      if m.icons then
        let open_ := ds[start + k + 1]?.any (· matches .item _)
        out := out.push
          (.icon
            (Codicon.cp
              (if open_ then
                "chevron-down" else
                  "chevron-right")) (r.x + 8) (r.y + 3) 16 (s.theme.fgOr .iconFg th.editor.fg))
        let (cp, col) := PxIcons.ofName name
        out := out.push (PxIcons.iconOp s (FileIcon.ofPath name) cp col (r.x + 26) (r.y + 3))
      out := out.push (.text (r.x + 48) ty name font fg)
      let nw := m.widthPt font 400 name
      let cnt := if pn.tab == .search then max cnt pn.search.hits[first]!.sourceCount else cnt
      let badge := toString cnt
      let bw := m.widthPt 11 600 badge + 10
      let bx := r.x + r.w - min (r.x + r.w) (12 + bw)
      if !dir.isEmpty then
        out := out.push
          (.text (r.x + 48 + nw + 8) ty (m.ellipsize 12 400 dir (bx - min bx (r.x + 56 + nw + 8)))
            12 th.dim.fg)
      let bbg := s.theme.bgOr .badge th.accent.fg
      let bfg := ThemePalette.controlText th .badge bbg
      out := out.push (.rect bx (r.y + 3) bw 16 bbg 8)
      out := out.push
        (.text (bx + 5) (r.y + 3 + (16 - min 16 (m.lineBox 11)) / 2) badge 11 bfg 600)
    | .more i =>
      out := out.push
        (.text (r.x + 48) ty
          (m.ellipsize font 400 (Search.notice pn.search i) (r.w - min r.w 60)) font th.dim.fg)
    | .item i =>
      match pn.tab with
      | .search | .references =>
        let (line, col, len, ln) := match pn.tab with
          | .search => let h := pn.search.hits[i]!; (h.text, h.pos.col, h.len, h.pos.line)
          | _ => let e := pn.refs[i]!; (e.text, e.pos.col, identLen e.text e.pos.col, e.pos.line)
        -- as `Search.row`: only the characters the row shows are read (the blanks are one byte
        -- each), so a row from a very long line costs what a short one costs
        let lead := min col (line.takeWhile fun c => c == ' ' || c == '\t').utf8ByteSize
        let skip := if col - lead > 40 then col - 30 else lead
        let pre := Ideil.Core.Text.window line skip (col - skip)
        let pre := if skip > lead then "…" ++ pre else pre
        let mt := Ideil.Core.Text.window line col (min len Ideil.Core.Text.renderLimit)
        let post := Ideil.Core.Text.window line (col + len) Search.previewAfter
        let x0 := r.x + 48
        -- VS Code shows the line number only on the hovered row (`.search-view
        -- .linematch` has none; IDEiL's selection shows it too)
        let showLn := isSel || PxIcons.hovered s r
        let lnText := s!"{ln + 1}"
        let lw := if showLn then m.widthPt 12 400 lnText else 0
        let room := r.w - min r.w (48 + lw + (if showLn then 24 else 12))
        out := out.push (.clip r.x r.y (48 + room) r.h)
        out := out.push (.text x0 ty pre font fg)
        let mx := x0 + m.widthPt font 400 pre
        let mw := m.widthPt font 400 mt
        out := out.push (.rect mx (r.y + 3) mw 16 th.findMatchBg 2)
        out := out.push (.text mx ty mt font fg)
        out := out.push (.text (mx + mw) ty post font fg)
        out := out.push .unclip
        if showLn then
          out := out.push
            (.text (r.x + r.w - min (r.x + r.w) (12 + lw))
              (r.y + (r.h - min r.h (m.lineBox 12)) / 2) lnText 12 th.dim.fg)
      | _ =>
        let t :=
          match pn.tab with | .sorries => (pn.sorryRows[i]!).text | _ => (pn.auditRows[i]!).text
        let (ic, rest) := glyphIcon s t
        let (main, place) := match rest.splitOn "  " with
          | a :: bs@(_ :: _) => (("  ".intercalate bs).trimAscii.toString, a)
          | _ => (rest, "")
        let (main, place) := if pn.tab == .audit then (rest, "") else (main, place)
        if let some (cp, col) := ic then
          if m.icons then out := out.push (.icon cp (r.x + 12) (r.y + 3) 16 col)
        let x0 := r.x + 34
        let w0 := if pn.tab == .audit && i == 0 then 600 else 400
        let ms :=
          m.ellipsize font w0 main (r.w - min r.w (34 + 12 + (if place.isEmpty then 0 else 80)))
        out := out.push (.text x0 ty ms font fg w0)
        if !place.isEmpty then
          let mw := m.widthPt font w0 ms
          out := out.push
            (.text (x0 + mw + 8) ty (m.ellipsize font 400 place (r.w - min r.w (34 + mw + 20))) font
              th.dim.fg)
  out := out.push .unclip
  return out

/-- The messages of the Search tab and the empty message of Sorries, in the UI font. -/
def messageOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let pn := s.panel
  let msg := match pn.tab with
    | .search =>
      if pn.search.running.isSome && pn.search.hits.isEmpty then
        s!"Searching… ({pn.search.query})"
      else if pn.search.hits.isEmpty && pn.search.notices.isEmpty then
        (if pn.search.query.isEmpty then
          s!"No search yet (Find in Files: {KeyMap.keyNames s.isGui .findInFiles})" else
            s!"No results found for '{pn.search.query}'")
      else ""
    | .sorries =>
      if pn.sorryRows.isEmpty then Sorries.emptyText s.sorries.scanned s.sorries.pending
      else ""
    | _ => ""
  if msg.isEmpty then return #[]
  let b := bodyRect p
  if b.h < 24 then return #[]
  let m := s.uiMetrics
  let bg := s.theme.bgOr .panel s.theme.editor.bg
  #[.rect b.x b.y b.w (min b.h 48) bg,
    .text (b.x + 20) (b.y + (22 - min 22 (m.lineBox font)) / 2)
    (m.ellipsize font 400 msg (b.w - min b.w 28)) font
    (s.theme.fgOr .panel s.theme.editor.fg)]

/-- The chrome of the Scratchpad over its cells, with the Debug Console of VS Code as the model. The
text stays in cells (the editor font).

* The hint is in the UI font (no hint over the code of a page).
* The marks of the rows (`›` `✓` `✗`) are codicons (`chevron-right`, `check`, `error`).
* The input line is under a 1 point rule, with a `chevron-right` instead of `λ>`. -/
def scratchOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || s.panel.tab != .scratch then return #[]
  let th := s.theme
  let m := s.uiMetrics
  let bg := s.theme.bgOr .panel th.editor.bg
  let b := ScratchState.bodyRect l.panel (Panel.buttonRows .scratch)
  if b.h == 0 || b.w < 4 then return #[]
  let cw := p.geom.cellW / 100
  let ch := p.geom.cellH / 100
  let pt (c r : Nat) := p.cellPt p.tiles c r
  let x1 := p.colX (b.x + b.w)
  let mut out := #[]
  let n := b.h - 1
  -- a page's code (`ScratchState.fromPage`) is drawn by the cells alone: no hint, no marks
  let rows := if s.scratch.fromPage then #[] else s.scratch.visibleRows n
  if rows.isEmpty && n > 0 && !s.scratch.fromPage then
    let (x, y) := pt b.x b.y
    out := out ++
      #[.rect x y (x1 - min x1 x) ch bg, .text (x + 20) (y + (ch - min ch (m.lineBox font)) / 2)
      (m.ellipsize font 400
        s!"Type a command (#eval, #check, …) and press Enter; Up / Down recall, \
          {KeyMap.shellLiteral s.isGui "Ctrl-L"} clears"
        (x1 - min x1 (x + 28))) font th.dim.fg]
  if m.icons then
    for i in [0:rows.size] do
      let (x, y) := pt b.x (b.y + i)
      let ic := match rows[i]!.kind with
        | .cmd => some ("chevron-right", th.accent.fg) | .ok => some ("check", th.gitAdded.fg)
        | .err => some ("error", (th.diag .error).fg) | .info => none
      if let some (nm, col) := ic then
        out := out ++
          #[.rect x y (2 * cw) ch bg,
            .icon (Codicon.cp nm) (x + 1) (y + (ch - min ch 14) / 2) 14 col]
  let (x, y) := pt b.x (b.y + n)
  out :=
    out.push (.rect x (y - min y 1) (x1 - min x1 x) 1 (s.theme.fgOr .panelBorder th.borderLine))
  if m.icons then
    out := out ++
      #[.rect x y (3 * cw) ch bg,
        .icon (Codicon.cp "chevron-right") (x + 2) (y + (ch - min ch 16) / 2) 16 th.accent.fg]
  return out

/-- The `file:line:col` links of the Build output, as the Output view of VS Code shows them. Under
the pointer, the label is in `editorLink.activeForeground`, underlined. The press already jumps,
through the cell rule of the Build rows. The text stays in the cells (the editor font). The hovered
label is drawn again in that font (`PxHover.mono`) in the link color. Lake runs with `--no-ansi`, so
there are no colors to show. -/
def buildLinks (s : State) (l : Layout := layout s) : Array (PxRect × String × Nat) := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || s.panel.tab != .build || l.panel.h < 3 then return #[]
  let b := s.build
  let bRows := Panel.buttonRows .build b.data.running
  let rc := l.panel
  let body := rc.h - min rc.h (bRows + 1)
  let first := b.firstLine body
  let cw := p.geom.cellW
  let mut out := #[]
  for e in b.data.entries do
    if e.outLine < first || e.outLine ≥ first + body then continue
    let some line := b.data.lines[e.outLine]? | continue
    let some i := (line.splitOn e.label).head?.map (·.length) | continue
    if !(line.splitOn e.label).length > 1 then continue
    let row := rc.y + bRows + 1 + (e.outLine - first)
    if i + e.label.length > rc.w then continue
    let (x, y) := p.cellPt p.tiles (rc.x + i) row
    out := out.push (⟨x, y, e.label.length * cw / 100, p.geom.cellH / 100⟩, e.label, e.outLine)
  return out

/-- The painter of the build output link under the pointer, in points: its text with a rule below,
in the link color. Empty when the pointer is on no link. -/
def linkOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some (x, y) := s.hoverPt | return #[]
  let some (r, lab, li) := (buildLinks s l).find? (·.1.contains x y) | return #[]
  let c := match (s.theme.get .linkActive).fg with | .default => s.theme.accent.fg | c => c
  let sel := s.build.sel.bind (s.build.data.entries[·]?) |>.any (·.outLine == li)
  let bg := if sel then
    (match
      s.theme.panelSel.bg with
      | .default => s.theme.editor.bg | c => c) else s.theme.bgOr .panel s.theme.editor.bg
  let size := (l.px.map (·.geom.fontPt)).getD 12
  #[.rect r.x r.y r.w r.h bg, .text r.x r.y lab size c 1400,
    .rect r.x (r.y + r.h - min r.h 3) r.w 1 c]

/-- The ops of each painter of the panel body: the lists, the messages, the scratchpad and the
hovered link. -/
def allOps (s : State) (l : Layout := layout s) : Array ChromeOp :=
    ops s l ++ messageOps s l ++ scratchOps s l ++ linkOps s l

/-- The cell that a point on a list row stands for. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) : Option (Nat × Nat) := do
  let p ← l.px
  if p.panel.isEmpty || !isList s || itemCount s == 0 then none
  if !(bodyRect p).contains x y then none
  match rowAt? s p x y with
  | some d =>
    match d.item? >>= fun i => cellRow? s i l with
    | some r => return (l.panel.x + 2, r)
    | none => return (s.cols, s.rows)
  | none => return (s.cols, s.rows)

/-- The twistie of a file row (the 22 points from its left edge) toggles its collapse. A press on a
match row that the cell body does not show first scrolls the cell list to it. The cell body does not
show it because of collapsed files above it. Thus the press goes to its cell. The GUI shell takes
the events (`IdeilGui.Loop.pxEvents`). -/
def twistieEvents (s : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  ms.foldl (init := (s, #[])) fun (s, out) m =>
    match m.pt, (layout s).px with
    | some (x, y), some p =>
      if m.kind != .press || m.button != .left || p.panel.isEmpty || !isList s then
        (s, out.push m) else
      match rowAt? s p x y with
      | some (.file path _ _) =>
        if x < (bodyRect p).x + 26 then
          let c := if s.listCollapsed.contains path then
            s.listCollapsed.filter (· != path) else s.listCollapsed.push path
          ({ s with listCollapsed := c }, out)
        else (s, out.push m)
      | some (.item i) =>
        if (cellRow? s i).isSome then (s, out.push m) else
        let pn := s.panel
        let pn := match pn.tab with
          | .search =>
            { pn with searchScroll := i } | .references => { pn with refScroll := i } | _ => pn
        ({ s with panel := pn }, out.push m)
      | _ => (s, out.push m)
    | _, _ => (s, out.push m)

/-- The named targets: `panel.row:<n>` (the n-th list item, 0-based) and `panel.file:<name>` (a file
row). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || !isList s || itemCount s == 0 then return #[]
  let b := bodyRect p
  let ds := drows s
  let (start, n) := window s p ds
  let (rects, _) := listRows b n (viewSub s)
  let mut out := #[]
  for k in [0:n] do
    let some d := ds[start + k]? | break
    let r := rects[k]!
    match d with
    | .item i => out := out.push (s!"panel.row:{i}", r)
    | .file path _ _ =>
      out := out.push (s!"panel.file:{(path.fileName).getD ""}", r)
      out := out.push (s!"panel.twistie:{(path.fileName).getD ""}", ⟨r.x + 4, r.y, 22, r.h⟩)
    | .more _ => pure ()
  return out

end Ideil.UI.PxPanelList
