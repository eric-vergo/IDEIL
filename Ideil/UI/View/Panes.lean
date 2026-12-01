/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View.Bars
import Ideil.UI.View.Editor
import Ideil.UI.Panel

/-!
# Side panes and the split editor

The cell painters of the panes around the editor:

* the infoview (`drawInfoview`);
* the file tree and the outline of the side bar (`drawSidebar`);
* the bottom panel and its header buttons (`drawPanel`, `drawPanelHeaderButtons`);
* the border that the user drags (`drawDragHighlight`);
* the other group of the split editor (`drawSplit`).

`borderGlyph` is the border cell of the two front ends.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

open Ideil.Core.Text (padLeft oneLine)

/-- The pane border cells: `│` in the terminal, blank in the GUI (where
`decorations` draws the line in points). -/
def borderGlyph (s : State) : Char := if s.isGui then ' ' else '│'

/-- The infoview: a `│` border column, then `Infoview.render` at the text width of the pane. The
title row is on top, and the body rows start from the scroll position. -/
def drawInfoview (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let rc := l.infoview
  if rc.isEmpty then return scr
  let left := rc.x
  let w := rc.w - 1
  let mut scr := scr
  for r in [0:rc.h] do
    scr := scr.set (rc.y + r) left { ch := borderGlyph s, style := s.theme.border }
  let st := s.infoState
  -- the layout the frame keeps (`Infoview.buildAll`); only the rows on screen are styled and put
  let b := Infoview.buildAll st s.theme w
  let rows := b.rows
  let put (scr : Screen) (y : Nat) (k : Nat) (row : Array Cell) : Screen := Id.run do
    let row := Infoview.styledRow st s.theme b k row
    let mut scr := scr
    for x in [0:row.size] do
      scr := scr.set y (left + 1 + x) row[x]!
    return scr
  if let some row := rows[0]? then scr := put scr rc.y 0 row
  let body := rows.size - min rows.size 1
  let first := 1 + min st.scroll (body - min body (rc.h - 1))
  -- the messages' display formulas whose head row is scrolled out above the first shown row (row
  -- 0, the header, stays)
  scr := s.mathOverAbove scr (b.spans.getD · #[]) first 1 (left + 1) (rc.y + 1) w
    (some (left + 1, rc.y + 1, w, rc.h - 1))
  for i in [0:rc.h - 1] do
    if let some row := rows[first + i]? then
      scr := put scr (rc.y + 1 + i) (first + i) row
      -- the messages' formulas over their cells (`Infoview.messageLines`)
      scr := s.mathOverRow scr (b.spans.getD (first + i) #[]) (left + 1) (rc.y + 1 + i) w
        (some (left + 1, rc.y + 1, w, rc.h - 1))
  return scr

/-- The sidebar: the file tree (`FileTree.draw`) with a `│` border on its right, git marks after the
names, and the OUTLINE section below it. Dirty open files get a `●`, and the active file is bold.
The selection shows when the pane has the focus. -/
def drawSidebar (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.sidebar.isEmpty then scr else
  let abs := fun (p : System.FilePath) => Path.absOf p s.tree.cwd
  let dirty := s.allDocs.filterMap fun d => if d.doc.dirty then some (abs d.doc.path) else none
  -- the tree keeps `h - outlineRows` rows, the OUTLINE section the rest
  let orc := Chrome.outlineRect s l
  let scr := FileTree.draw scr s.tree s.theme { l.sidebar with h := l.sidebar.h - orc.h } dirty
    (some (abs s.doc.path)) (s.focus == .sidebar)
    (borderGlyph s)
    (fun p => (s.git.markOf p).map fun m => (m.glyph, ({ fg := m.treeFg s.theme } : Style)))
    (s.git.dirFg? s.theme)
  -- no folder open: an `[Open Folder…]` button on the first row
  let scr := if !s.tree.root.toString.isEmpty || l.sidebar.h ≤ orc.h then scr else
    scr.putStr l.sidebar.y l.sidebar.x (" " ++ FileTree.openFolderButton)
      { s.theme.accent with bg := s.theme.sidebarBg } (l.sidebar.w - 1)
  drawOutline scr s orc
where
  /-- `▾ OUTLINE` and one row per symbol (kind glyph + name), the current one in
  `accent`. -/
  drawOutline (scr : Screen) (s : State) (rc : Rect) : Screen := Id.run do
    if rc.isEmpty then return scr
    let th := s.theme
    let bg : Style := { bg := th.sidebarBg }
    let inner := rc.w - 1
    let mut scr := scr
    for r in [0:rc.h] do
      scr := scr.fill (rc.y + r) rc.x inner { ch := ' ', style := bg }
      scr :=
        scr.set (rc.y + r) (rc.x + rc.w - 1)
          { ch := borderGlyph s, style := { th.border with bg := th.sidebarBg } }
    let head := (if s.outlineOpen then " ▾ " else " ▸ ") ++ "OUTLINE"
    -- the section header in `chrome.sectionHeader` (VS Code's `sideBarSectionHeader.*`)
    let hst : Style :=
      { fg := (th.get .sectionHeader).fg, bg := th.bgOr .sectionHeader th.sidebarBg, bold := true }
    scr := scr.fill rc.y rc.x inner { ch := ' ', style := hst }
    scr := scr.putStr rc.y rc.x head hst inner
    if !s.outlineOpen then return scr
    let body := rc.h - 1
    let ss := s.cur.symbols
    if ss.isEmpty then
      -- without an engine request (read-only tab, `engine: off`) the outline is the computed
      -- one (syntactic for Lean): "unavailable" only before it ran; the external engine
      -- answers like the others. The wording is `State.outlineEmptyText` (nothing on a
      -- non-text tab).
      let some msg := s.outlineEmptyText | return scr
      if body > 0 then
        scr :=
          scr.putStr (rc.y + 1) rc.x msg { th.dim with bg := th.sidebarBg } inner
      return scr
    let cur := Chrome.currentSymbol? s
    let sc := Chrome.outlineScroll s body
    for i in [0:body] do
      let k := sc + i
      if h : k < ss.size then
        let st : Style := if cur == some k then
          { th.accent with bg := th.sidebarBg, bold := true } else bg
        scr :=
          scr.putStr (rc.y + 1 + i) rc.x (ellipsize ("   " ++
          Chrome.symbolRow ss[k]) inner) st inner
    return scr

/-- The panel header's ` [+]` / ` [⟳]` (`Panel.headerButtonCells`), in accent, right
before ` ⤢ ×` (with the chrome's panel buttons). -/
def drawPanelHeaderButtons (scr : Screen) (s : State) (l : Layout) : Screen :=
  if !s.prefs.chrome.panelButtons || l.panel.isEmpty then scr else
  let (text, cells) := Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w
  match cells[0]? with
  | none => scr
  | some (x, _, _) =>
    let scr :=
      scr.putStr l.panel.y (l.panel.x + x - 1) text
        { s.theme.accent with bg := s.theme.panelHeader.bg, bold := true } (text.length + 2)
    -- the Search tab's toggles that are on, highlighted
    cells.foldl (fun scr (a, w, c) => if !Panel.searchToggleOn s.panel.search c then scr else
      let lab := ((Panel.headerButtons s.panel.tab).find? (·.cmd == c)).map (·.label) |>.getD ""
      scr.putStr l.panel.y (l.panel.x + a) s!"[{lab}]" { s.theme.panelSel with bold := true } w) scr

/-- The bottom panel in its rectangle (`Panel.draw`: Build, Problems, References, Search, …),
the terminal's and the scratchpad's bodies, and the header's buttons. -/
def drawPanel (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.panel.isEmpty then scr else
  -- the header's right-hand cells (` ⤢ ×`, ` [⟳]` / ` [+]`) are reserved
  let reserve := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then 0
    else
      4 + Ideil.Term.listWidth
      (Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w).1.toList
  let scr := Panel.draw scr s.panel s.build s.problems l.panel s.theme reserve s.isGui
    (Sorries.emptyText s.sorries.scanned s.sorries.pending) s.problemsEmptyText
  let scr := if s.panel.tab == .terminal then
      Terminal.draw scr s.term l.panel s.theme (s.pxGeom.isSome && s.focus == .panel) else scr
  let scr := if s.panel.tab == .scratch then
    s.scratch.draw scr l.panel s.theme (Panel.buttonRows .scratch) else scr
  -- ` ⤢ ×` on the right of the header
  let scr := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then scr else
    scr.putStr l.panel.y (l.panel.x + l.panel.w - 4) " ⤢ ×" s.theme.panelHeader 4
  let scr := drawPanelHeaderButtons scr s l  -- ` [+]` / ` [⟳]` before them
  -- with pixel chrome the body is on `panel.background` (VS Code's #191A1B), not the
  -- editor's: the default-background cells of the body take it
  let scr := if s.pxGeom.isNone then scr else Id.run do
    let pbg := s.theme.panelHeader.bg
    let mut scr := scr
    for r in [l.panel.y + 1:l.panel.y + l.panel.h] do
      for c in [l.panel.x:l.panel.x + l.panel.w] do
        let cell := scr.get r c
        if cell.style.bg == .default then
          scr :=
            scr.set r c { cell with style := { cell.style with bg := pbg } }
    return scr
  -- the sidebar's border column ends in `┴` on the header row (terminal only)
  if s.isGui || l.sidebar.isEmpty then scr else
  scr.set l.panel.y (l.sidebar.x + l.sidebar.w - 1) { ch := '┴', style := s.theme.border }

/-- The terminal: the border that the user drags (its column, or the panel header row) in
`borderActive`. The GUI draws a thick accent line instead (`decorations`). -/
def drawDragHighlight (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if s.isGui then return scr
  let st := s.theme.borderActive
  let mut scr := scr
  match s.drag with
  | some .sidebarBorder =>
    for i in [0:l.sidebar.h] do
      scr := scr.modifyStyle (l.sidebar.y + i) (l.sidebar.x + l.sidebar.w - 1) fun _ => st
  | some .infoBorder =>
    for i in [0:l.infoview.h] do
      scr := scr.modifyStyle (l.infoview.y + i) l.infoview.x fun _ => st
  | some .panelHeader =>
    for i in [0:l.panel.w] do
      scr := scr.modifyStyle l.panel.y (l.panel.x + i) fun c => { c with fg := st.fg }
  | some .splitBorder =>
    for i in [0:l.splitBorder.h] do
      scr := scr.modifyStyle (l.splitBorder.y + i) l.splitBorder.x fun _ => st
  | some (.tab _) =>  -- the drop target's tab bar
    if s.splitDropHover then
      let r := if l.tabBar2.isEmpty then l.tabBar else l.tabBar2
      for i in [0:r.w] do
        scr := scr.modifyStyle r.y (r.x + i) fun c => { c with fg := st.fg, bold := true }
  | _ => pure ()
  return scr

/-- The other group of the split editor, drawn by the real functions on the swapped state
(`State.inactiveLook`: nothing looks focused). Also the `│` border column between the groups, which
is blank in the GUI, where `decorations` draws the line. -/
def drawSplit (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if l.splitBorder.isEmpty then return scr
  let s2 := s.inactiveLook
  let l2 := layout s2
  let mut scr := drawEditor (drawBreadcrumbs (drawTabBar scr s2 l2) s2 l2) s2 l2
  let b := l.splitBorder
  for i in [0:b.h] do
    scr := scr.set (b.y + i) b.x { ch := borderGlyph s, style := s.theme.border }
  return scr

end Ideil.UI
