/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View.Bars
import Ideil.UI.View.Editor

/-!
# Side panes and the split editor

The cell painters of the panes around the editor: the infoview (`drawInfoview`), the side bar's
file tree and outline (`drawSidebar`), the bottom panel and its header buttons (`drawPanel`,
`drawPanelHeaderButtons`), the border being dragged (`drawDragHighlight`) and the split
editor's other group (`drawSplit`), with `borderGlyph`, the border cell of both front ends.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

open Ideil.Core.Text (padLeft oneLine)

/-- WP3-U1: the pane border cells: `│` in the terminal, blank in the GUI (where
`decorations` draws the line in points). -/
def borderGlyph (s : State) : Char := if s.isGui then ' ' else '│'

/-- Infoview (WP2-P5): a `│` border column, then `Infoview.render` at the pane's text width:
the title row on top, the body rows from the scroll position. -/
def drawInfoview (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  let rc := l.infoview
  if rc.isEmpty then return scr
  let left := rc.x
  let w := rc.w - 1
  let mut scr := scr
  for r in [0:rc.h] do
    scr := scr.set (rc.y + r) left { ch := borderGlyph s, style := s.theme.border }
  let st := s.infoState
  let rows := Infoview.render st s.theme w
  let put (scr : Screen) (y : Nat) (row : Array Cell) : Screen := Id.run do
    let mut scr := scr
    for x in [0:row.size] do
      scr := scr.set y (left + 1 + x) row[x]!
    return scr
  if let some row := rows[0]? then scr := put scr rc.y row
  let first := 1 + min st.scroll (st.maxScroll w (rc.h - 1))
  for i in [0:rc.h - 1] do
    if let some row := rows[first + i]? then
      scr := put scr (rc.y + 1 + i) row
  return scr

/-- The sidebar: the file tree (P6, `FileTree.draw`) with a `│` border on its right. Dirty
open files get a `●`, the active one is bold, the selection shows while the pane is focused. -/
def drawSidebar (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.sidebar.isEmpty then scr else
  let abs := fun (p : System.FilePath) => Path.absOf p s.tree.cwd
  let dirty := s.allDocs.filterMap fun d => if d.doc.dirty then some (abs d.doc.path) else none  -- round 4 C4
  -- WP3-U8: the tree keeps `h - outlineRows` rows, the OUTLINE section the rest
  let orc := Chrome.outlineRect s l
  let scr := FileTree.draw scr s.tree s.theme { l.sidebar with h := l.sidebar.h - orc.h } dirty
    (some (abs s.doc.path)) (s.focus == .sidebar)
    (borderGlyph s) (fun p => (s.git.markOf p).map fun m => (m.glyph, m.style s.theme))  -- WP3-U6
    (s.git.dirs.contains ·)
  -- F-1 (W1 open issue, mouse parity): no folder open: an `[Open Folder…]` button on the first row
  let scr := if !s.tree.root.toString.isEmpty || l.sidebar.h ≤ orc.h then scr else
    scr.putStr l.sidebar.y l.sidebar.x (" " ++ FileTree.openFolderButton)
      { s.theme.accent with bg := s.theme.sidebarBg } (l.sidebar.w - 1)
  drawOutline scr s orc
where
  /-- WP3-U8: `▾ OUTLINE` and one row per symbol (kind glyph + name), the current one in
  `accent`. -/
  drawOutline (scr : Screen) (s : State) (rc : Rect) : Screen := Id.run do
    if rc.isEmpty then return scr
    let th := s.theme
    let bg : Style := { bg := th.sidebarBg }
    let inner := rc.w - 1
    let mut scr := scr
    for r in [0:rc.h] do
      scr := scr.fill (rc.y + r) rc.x inner { ch := ' ', style := bg }
      scr := scr.set (rc.y + r) (rc.x + rc.w - 1) { ch := borderGlyph s, style := { th.border with bg := th.sidebarBg } }
    let head := (if s.outlineOpen then " ▾ " else " ▸ ") ++ "OUTLINE"
    scr := scr.putStr rc.y rc.x head { bg with bold := true } inner
    if !s.outlineOpen then return scr
    let body := rc.h - 1
    let ss := s.cur.symbols
    if ss.isEmpty then
      -- F-2 (QA6-218), WP5-O1: without an engine request (read-only tab, `engine: off`) the
      -- outline is the computed one (syntactic for Lean): "unavailable" only before it ran; the
      -- external engine answers like the others
      -- F-12 (QA8-102): the wording is `State.outlineEmptyText` (nothing on a non-text tab)
      let some msg := s.outlineEmptyText | return scr
      if body > 0 then scr := scr.putStr (rc.y + 1) rc.x msg { th.dim with bg := th.sidebarBg } inner
      return scr
    let cur := Chrome.currentSymbol? s
    let sc := Chrome.outlineScroll s body
    for i in [0:body] do
      let k := sc + i
      if h : k < ss.size then
        let st : Style := if cur == some k then { th.accent with bg := th.sidebarBg, bold := true } else bg
        scr := scr.putStr (rc.y + 1 + i) rc.x (ellipsize ("   " ++ Chrome.symbolRow ss[k]) inner) st inner
    return scr

/-- Round 4 M2: the panel header's ` [+]` / ` [⟳]` (`Panel.headerButtonCells`), in accent, right
before ` ⤢ ×` (with the chrome's panel buttons). -/
def drawPanelHeaderButtons (scr : Screen) (s : State) (l : Layout) : Screen :=
  if !s.prefs.chrome.panelButtons || l.panel.isEmpty then scr else
  let (text, cells) := Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w
  match cells[0]? with
  | none => scr
  | some (x, _, _) =>
    let scr := scr.putStr l.panel.y (l.panel.x + x - 1) text { s.theme.accent with bg := s.theme.panelHeader.bg, bold := true } (text.length + 2)
    -- A3: the Search tab's toggles that are on, highlighted
    cells.foldl (fun scr (a, w, c) => if !Panel.searchToggleOn s.panel.search c then scr else
      let lab := ((Panel.headerButtons s.panel.tab).find? (·.cmd == c)).map (·.label) |>.getD ""
      scr.putStr l.panel.y (l.panel.x + a) s!"[{lab}]" { s.theme.panelSel with bold := true } w) scr

/-- The bottom panel in its rectangle: Build / Problems / References tabs (P4, `Panel.draw`). -/
def drawPanel (scr : Screen) (s : State) (l : Layout) : Screen :=
  if l.panel.isEmpty then scr else
  -- F-2 (QA7-205): the header's right-hand cells (` ⤢ ×`, ` [⟳]` / ` [+]`) are reserved
  let reserve := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then 0
    else 4 + Ideil.Term.listWidth (Panel.headerButtonCells s.panel.tab s.build.data.running l.panel.w).1.toList
  let scr := Panel.draw scr s.panel s.build s.problems l.panel s.theme reserve
  let scr := if s.panel.tab == .terminal then Terminal.draw scr s.term l.panel s.theme else scr  -- WP3-T3
  let scr := if s.panel.tab == .scratch then s.scratch.draw scr l.panel s.theme (Panel.buttonRows .scratch) else scr  -- round 4 B6
  -- WP3-U8: ` ⤢ ×` on the right of the header
  let scr := if !s.prefs.chrome.panelButtons || l.panel.w < 8 then scr else
    scr.putStr l.panel.y (l.panel.x + l.panel.w - 4) " ⤢ ×" s.theme.panelHeader 4
  let scr := drawPanelHeaderButtons scr s l  -- round 4 M2: ` [+]` / ` [⟳]` before them
  -- round 5 V4: with pixel chrome the body is on `panel.background` (VS Code's #191A1B), not the
  -- editor's: the default-background cells of the body take it
  let scr := if s.pxGeom.isNone then scr else Id.run do
    let pbg := s.theme.panelHeader.bg
    let mut scr := scr
    for r in [l.panel.y + 1:l.panel.y + l.panel.h] do
      for c in [l.panel.x:l.panel.x + l.panel.w] do
        let cell := scr.get r c
        if cell.style.bg == .default then scr := scr.set r c { cell with style := { cell.style with bg := pbg } }
    return scr
  -- WP3-U1: the sidebar's border column ends in `┴` on the header row (terminal only)
  if s.isGui || l.sidebar.isEmpty then scr else
  scr.set l.panel.y (l.sidebar.x + l.sidebar.w - 1) { ch := '┴', style := s.theme.border }

/-- Terminal: the border being dragged (its column, or the panel header row) in `borderActive`.
The GUI draws a thick accent line instead (`decorations`). -/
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
  | some .splitBorder =>  -- round 4 C4
    for i in [0:l.splitBorder.h] do
      scr := scr.modifyStyle (l.splitBorder.y + i) l.splitBorder.x fun _ => st
  | some (.tab _) =>  -- round 4 C4: the drop target's tab bar
    if s.splitDropHover then
      let r := if l.tabBar2.isEmpty then l.tabBar else l.tabBar2
      for i in [0:r.w] do
        scr := scr.modifyStyle r.y (r.x + i) fun c => { c with fg := st.fg, bold := true }
  | _ => pure ()
  return scr

/-- Round 4 C4: the split editor's other group, drawn by the real functions on the swapped state
(`State.inactiveLook`: nothing looks focused), and the `│` border column between the groups
(blank in the GUI, where `decorations` draws the line). -/
def drawSplit (scr : Screen) (s : State) (l : Layout) : Screen := Id.run do
  if l.splitBorder.isEmpty then return scr
  let s2 := s.inactiveLook
  let l2 := layout s2
  let mut scr := drawEditor (drawBreadcrumbs (drawTabBar scr s2 l2) s2 l2) s2 l2
  let b := l.splitBorder
  for i in [0:b.h] do
    scr := scr.set (b.y + i) b.x { ch := borderGlyph s, style := s.theme.border }
  return scr
-- WP3-U9 end

end Ideil.UI
