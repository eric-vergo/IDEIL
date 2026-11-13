/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxPanel

/-!
# The panel's list tabs in pixels

Problems is drawn by `PxPanel.problemOps`; this module draws the other list tabs with the same 22
point row component (`list.*` colours, selection with the focus outline, hover):
- Search and References as VS Code's search view / references tree: a file row (chevron, the
  file's icon, its name, the folder dim, the match count as a badge at the right) above its match
  rows (indented, the line's text in the UI font with the match on
  `editor.findMatchHighlightBackground`); the line number dim at the right.
- Sorries and Audit as flat rows: the leading glyph (`?` `○` `✓` `✗`) as a codicon (warning,
  circle-large-outline, check, error), the text, the place dim.
- The empty / running messages in the UI font (`PxPanel.emptyOps`'s style).

The cell list stays the truth (selection, scroll, Enter, a press on a row): the 22 point rows show a
window that holds the selection; a point on a match row stands for its cell row, a file row for its
first match's (a press jumps there); a point on a row whose cell is not in the cell body's window
stands for no cell.

## References

* `docs/decisions/WP5-V6-panel.md`: the panel lists' design.
-/

namespace Ideil.UI.PxPanelList

open Ideil.Term PxPanel

/-- The list text size (points). -/
def font : Nat := 13

/-- A drawn row: a file head (path, its matches) or an item (its index in the tab's list). -/
inductive DRow
  /-- A file head: its path, its number of matches `n` and the index `first` of its first match. -/
  | file (path : System.FilePath) (n first : Nat)
  /-- An item of the tab's list, by index `i`. -/
  | item (i : Nat)
  /-- The row after the hits of a truncated search; `n` is its index in the list. -/
  | more (n : Nat)
deriving Inhabited, BEq

/-- The tab's items as display rows (files grouped for Search / References). -/
def drows (s : State) : Array DRow := Id.run do
  let pn := s.panel
  let paths : Array System.FilePath := match pn.tab with
    | .search => pn.search.hits.map (·.path)
    | .references => pn.refs.map (·.path)
    | .sorries => pn.sorryRows.map fun _ => ""
    | .audit => pn.auditRows.map fun _ => ""
    | _ => #[]
  let grouped := pn.tab == .search || pn.tab == .references
  -- a collapsed file shows its row only (the selection's file stays open: VS Code
  -- reveals it)
  let selPath := (pn.listPos.map (·.1)).bind (paths[·]?)
  -- `runs[i]`: how many rows from `i` on share its path (one pass from the end: a 20,000-hit
  -- search is drawn every frame while it runs)
  let mut runs : Array Nat := Array.replicate paths.size 1
  for k in [0:paths.size] do
    let i := paths.size - 1 - k
    if i + 1 < paths.size && paths[i + 1]! == paths[i]! then runs := runs.set! i (runs[i + 1]! + 1)
  let mut out := #[]
  for i in [0:paths.size] do
    if grouped && (i == 0 || paths[i - 1]! != paths[i]!) then
      out := out.push (.file paths[i]! runs[i]! i)
    if grouped && s.listCollapsed.contains paths[i]! && selPath != some paths[i]! then continue
    out := out.push (.item i)
  if pn.tab == .search && pn.search.truncated then out := out.push (.more paths.size)
  return out

/-- The number of items in the current panel tab's list (a truncated search counts one extra); 0
for a tab without a list. -/
def itemCount (s : State) : Nat := match s.panel.tab with
  | .search => s.panel.search.hits.size + (if s.panel.search.truncated then 1 else 0)
  | .references =>
    s.panel.refs.size | .sorries => s.panel.sorryRows.size | .audit => s.panel.auditRows.size
  | _ => 0

/-- Whether the current panel tab is drawn as a list (Search once it has a hit, also while it
runs; References, Sorries, Audit). -/
def isList (s : State) : Bool :=
  [PanelTab.search, .references, .sorries, .audit].contains s.panel.tab &&
    !(s.panel.tab == .search && s.panel.search.running.isSome && s.panel.search.hits.isEmpty)

/-- The item a display row stands for. -/
def DRow.item? : DRow → Option Nat
  | .file _ _ f => some f | .item i => some i | .more n => some n

/-- The window: (first display row, rows that fit). It starts at the cell scroll's item (its file
row when it is the file's first) and moves on to hold the selection, unless the wheel moved the
view last (`PanelState.listWheel`). -/
def window (s : State) (p : PxLayout) (ds : Array DRow) : Nat × Nat :=
  let n := (bodyRect p).h / VsM.rowH
  let (sel, sc) := s.panel.listPos.getD (0, 0)
  let at_ (i : Nat) : Nat := (ds.findIdx? (· == .item i)).getD ((ds.findIdx? (· == .more i)).getD 0)
  let st0 := at_ sc
  let st0 := if st0 > 0 && (ds[st0 - 1]? matches some (.file ..)) then st0 - 1 else st0
  let sd := at_ sel
  -- after the wheel the view is the wheel's, wherever the selection is
  (if sd ≥ st0 + n && !s.panel.listWheel then sd + 1 - n else st0, n)

/-- The cell row a list item stands for (`none`: outside the cell body's window). -/
def cellRow? (s : State) (i : Nat) (l : Layout := layout s) : Option Nat :=
  let bRows := Panel.buttonRows s.panel.tab s.build.data.running
  let body := l.panel.h - min l.panel.h (1 + bRows)
  let (_, sc) := s.panel.listPos.getD (0, 0)
  let rows := itemCount s
  let sc := min sc (rows - min body rows)
  if sc ≤ i && i < sc + body then some (l.panel.y + 1 + bRows + (i - sc)) else none

/-- The identifier at `col` of `line` (a reference's match: its length). -/
def identLen (line : String) (col : Nat) : Nat :=
  ((line.toList.drop col).takeWhile Ideil.Core.isIdentChar).length

/-- A sorry / audit row's glyph as a codicon and colour, and the text without it. -/
def glyphIcon (s : State) (t : String) : Option (Nat × Color) × String :=
  let th := s.theme
  let rest := (t.drop 1).trimAsciiStart.toString
  if t.startsWith "?" then (some (Codicon.cp "warning", (th.diag .warning).fg), rest)
  else if t.startsWith "○" then (some (Codicon.cp "circle-large-outline", th.dim.fg), rest)
  else if t.startsWith "✓" then (some (Codicon.cp "check", th.gitAdded.fg), rest)
  else if t.startsWith "✗" then (some (Codicon.cp "error", (th.diag .error).fg), rest)
  else (none, t)

/-- A point's row in the window: its display row. -/
def rowAt? (s : State) (p : PxLayout) (x y : Nat) : Option DRow := do
  let b := bodyRect p
  if !b.contains x y then none
  let ds := drows s
  let (start, n) := window s p ds
  let i := (y - b.y) / VsM.rowH
  if i ≥ n then none
  ds[start + i]?

/-- The painter of the list tabs' rows in points; empty unless a list tab with items is shown. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || !isList s || itemCount s == 0 then return #[]
  let th := s.theme
  let m := s.uiMetrics
  let b := bodyRect p
  if b.h < VsM.rowH then return #[]
  let bg := s.theme.bgOr .panel th.editor.bg
  let mut out : Array
    ChromeOp :=
    #[.rect b.x b.y b.w (b.h / 2) bg, .rect b.x b.y b.w b.h bg (VsM.radius - 1),
      .clip b.x b.y b.w b.h]
  let ds := drows s
  let (start, n) := window s p ds
  let (sel, _) := s.panel.listPos.getD (0, 0)
  let focused := s.focus == Focus.panel
  let pn := s.panel
  let root := pn.search.root
  for k in [0:n] do
    let some d := ds[start + k]? | break
    let r : PxRect := ⟨b.x, b.y + k * VsM.rowH, b.w, VsM.rowH⟩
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
    | .file path cnt _ =>
      let rel := Ideil.Core.Path.relToOr path (if pn.tab == .search then root else s.tree.cwd)
      let name := (System.FilePath.mk rel).fileName.getD rel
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
        out := out.push (.icon cp (r.x + 26) (r.y + 3) 16 col)
      out := out.push (.text (r.x + 48) ty name font fg)
      let nw := m.widthPt font 400 name
      let badge := toString cnt
      let bw := m.widthPt 11 600 badge + 10
      let bx := r.x + r.w - min (r.x + r.w) (12 + bw)
      if !dir.isEmpty then
        out := out.push
          (.text (r.x + 48 + nw + 8) ty (m.ellipsize 12 400 dir (bx - min bx (r.x + 56 + nw + 8)))
            12 th.dim.fg)
      out := out.push (.rect bx (r.y + 3) bw 16 (s.theme.bgOr .badge th.accent.fg) 8)
      out := out.push
        (.text (bx + 5) (r.y + 3 + (16 - min 16 (m.lineBox 11)) / 2) badge 11
          (s.theme.fgOr .badge (.rgb 255 255 255)) 600)
    | .more _ =>
      out := out.push
        (.text (r.x + 48) ty
          (m.ellipsize font 400 Search.cutText (r.w - min r.w 60)) font th.dim.fg)
    | .item i =>
      match pn.tab with
      | .search | .references =>
        let (line, col, len, ln) := match pn.tab with
          | .search => let h := pn.search.hits[i]!; (h.text, h.pos.col, h.len, h.pos.line)
          | _ => let e := pn.refs[i]!; (e.text, e.pos.col, identLen e.text e.pos.col, e.pos.line)
        let cs := line.toList
        let lead := min col ((cs.takeWhile fun c => c == ' ' || c == '\t').length)
        let skip := if col - lead > 40 then col - 30 else lead
        let pre := String.ofList ((cs.drop skip).take (col - skip))
        let pre := if skip > lead then "…" ++ pre else pre
        let mt := String.ofList ((cs.drop col).take len)
        let post := String.ofList (cs.drop (col + len))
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

/-- The Search tab's messages and the Sorries' empty message in the UI font. -/
def messageOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty then return #[]
  let pn := s.panel
  let msg := match pn.tab with
    | .search =>
      if pn.search.running.isSome && pn.search.hits.isEmpty then
        s!"Searching… ({pn.search.query})"
      else if pn.search.hits.isEmpty then
        (if pn.search.query.isEmpty then
          s!"No search yet (Find in Files: {KeyMap.keyNames s.isGui .findInFiles})" else
            s!"No results found for '{pn.search.query}'")
      else ""
    | .sorries =>
      if pn.sorryRows.isEmpty then
        "No sorry in the project's .lean files (Refresh or F5 scans again)" else ""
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

/-- The Scratchpad's chrome over its cells (VS Code's Debug Console as the model): the
hint in the UI font, the rows' marks (`›` `✓` `✗`) as codicons (`chevron-right`, `check`, `error`),
the input line under a 1 point rule with a `chevron-right` in place of `λ>`. The text stays cells
(the editor font). -/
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
  let rows := s.scratch.visibleRows n
  if rows.isEmpty && n > 0 then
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

/-- The Build output's `file:line:col` links as VS Code's Output view shows them: under
the pointer, the label in `editorLink.activeForeground`, underlined (the press already jumps: the
Build rows' cell rule). The text stays the cells (the editor font); the hovered label is drawn again
in that font (`PxHover.mono`) in the link colour. Lake runs with `--no-ansi` (no colours to show).
-/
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

/-- The painter of the build output link under the pointer: its text with a rule below, in the
link colour, in points; empty when the pointer is on none. -/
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

/-- Every panel body painter's ops: the lists, the messages, the scratchpad and the hovered link. -/
def allOps (s : State) (l : Layout := layout s) : Array ChromeOp :=
    ops s l ++ messageOps s l ++ scratchOps s l ++ linkOps s l

/-- The cell a point on a list row stands for. -/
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

/-- A file row's twistie (the 22 points from its left edge) toggles its collapse; a
press on a match row that the cell body does not show (collapsed files above it) scrolls the cell
list to it first, so the press lands on its cell. Taken in the GUI shell (`IdeilGui.Loop.pxEvents`).
-/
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

/-- Named targets: `panel.row:<n>` (the n-th list item, 0-based), `panel.file:<name>` (a file row).
-/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some p := l.px | return #[]
  if p.panel.isEmpty || !isList s || itemCount s == 0 then return #[]
  let b := bodyRect p
  let ds := drows s
  let (start, n) := window s p ds
  let mut out := #[]
  for k in [0:n] do
    let some d := ds[start + k]? | break
    let r : PxRect := ⟨b.x, b.y + k * VsM.rowH, b.w, VsM.rowH⟩
    match d with
    | .item i => out := out.push (s!"panel.row:{i}", r)
    | .file path _ _ =>
      out := out.push (s!"panel.file:{(path.fileName).getD ""}", r)
      out := out.push (s!"panel.twistie:{(path.fileName).getD ""}", ⟨r.x + 4, r.y, 22, r.h⟩)
    | .more _ => pure ()
  return out

end Ideil.UI.PxPanelList
