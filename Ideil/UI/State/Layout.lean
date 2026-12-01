/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Math
import Ideil.UI.State.TabStrip
import Ideil.UI.FileTree
import Ideil.UI.Layout.Points
import Ideil.UI.Panel
import Ideil.UI.WebPolicy

/-!
# State layout and scrolling

The state's geometry: `layout` (every pane's rectangle for the window size and the tab's kind),
the pixel panes' sizes (`syncPanePts`, `savedPanes`), hit-testing a cell (`hitAt`, `tabAt`), the
editor's rows and columns, `ensureVisible`, and `resize` with its clamp (`clampScroll`).

## Implementation notes

In the terminal the layout is computed in cells (`Layout.compute`). With pixel chrome it is
computed in points (`Layout.Points`, VS Code's split views) from each pane's size in points
(`LayoutPrefs.sidebarPt`, `infoPt`, `panelPt`, `splitProp`), and the cells are derived: a zoom
changes the cell size, and the points keep the panes the same size on screen. `syncPanePts` keeps
the cell preferences in step with the points and keeps the sizes each layout gave.
-/

namespace Ideil.UI

open Ideil.Core

/-- Whether web tab `w` shows the slim row (Back, Forward, Reload; Lean at the right; no address,
no breadcrumbs): its page is on one of IDEiL's own sites (the documentation server with the manual
and the bundled books, the blueprint's or a generated site's server: `WebSource.of`, or the site the
tab was opened on) and loaded. An external page, and a page that failed to load, keep the full row
with the address, so the user always sees where an outside page is. -/
def State.webSlim (s : State) (w : WebTab) : Bool :=
  !w.failed &&
    (WebSource.of w.url s.site.docsUrl? s.site.docsBooks s.site.url?.toList != .elsewhere ||
      (WebSource.under? w.url w.site).isSome)

/-- The frame line of web tab `w` (on its slim row, `webSlim`): when its page is on a blueprint
site IDEiL served whose own record does not say that its marks rest on the two-checker replay
(`SiteState.marks`, `SiteMarks.note?`), the words that the site's marks are its generator's and
that IDEiL has not checked them; `none` on every other page. VS Code's Simple Browser has no
such line: it serves no sites of its own. -/
def State.siteNote? (s : State) (w : WebTab) : Option String := do
  if w.failed then none
  let (_, m) ← s.site.marks.find? fun (base, _) => (WebSource.under? w.url base).isSome
  m.note?

/-- The short frame line where the whole one does not fit (`State.siteNote?`). -/
def siteNoteShort : String := "IDEiL has not checked this site's marks"

/-- The layout preferences in force for the shown tab: tabs without an engine get no infoview, so
their room goes to the content (the Color Theme tab, a diff, the Welcome tab, a Markdown preview,
a web tab; the preference is kept, other tabs show the infoview again); with pixel chrome the tab
strip is always shown and the Welcome page, the Color Theme editor and a web tab of IDEiL's own
sites (`webSlim`) have no breadcrumbs. -/
def State.layoutPrefs (s : State) : LayoutPrefs :=
  -- The inactive group's drawing takes the rule from the focused group's tab.
  let k := if s.drawingOther then (s.otherCur?.map (·.kind)).getD s.cur.kind else s.cur.kind
  let p := if k == .themeEditor || k == .welcome || k.isDiff || k.isMarkdown || k.isWeb ||
      k == .library then
    { s.prefs with infoview := false } else s.prefs
  -- the pixel chrome's tab strip is always shown, as VS Code's
  let p := if s.pxGeom.isSome then { p with tabsAlways := true } else p
  -- the workspace-trust banner while the root or the active file is in restricted mode
  let p := { p with banner := s.trust.bannerShown }
  -- VS Code's Welcome page and its settings-like pages (the Color Theme editor) have no resource,
  -- so no breadcrumbs; the terminal keeps its row
  -- the slim row of IDEiL's own sites has no breadcrumbs (`webSlim`)
  let slimWeb := match k with | .web w => s.webSlim w | _ => false
  if s.pxGeom.isSome && (k == .welcome || k == .themeEditor || k == .library || slimWeb) then
    { p with chrome := { p.chrome with breadcrumbs := false } } else p

/-- Whether the GUI's command bar row is shown in the window `g`. -/
def State.barShownPx (p : LayoutPrefs) (g : PxGeom) : Bool :=
  Layout.barShown p (g.winW * 100 / max g.cellW 1) 8

/-- What the point layout lays the window `g` out from (`Layout.Points.Input`): the pane sizes in
points of the preferences `p` (from the cells while the points are not known yet), the panel's
automatic height (`State.panelAutoPt`: a third of the window's height when the layout was first
made, kept afterwards, as VS Code's first panel size; a third of this window before that; a height
the user set, `panelRows` and `panelPt`, is kept), the editor groups' proportions. -/
def State.pointInput (s : State) (p : LayoutPrefs) (g : PxGeom) : Layout.Points.Input :=
  let cw := max g.cellW 1
  let ch := max g.cellH 1
  let top := Layout.cardsTop (State.barShownPx p g || g.titleInset > 0) p.banner
  let head := 2 + VsM.paneTitleH
  let panel := match p.panelRows with
    | none => if s.panelAutoPt > 0 then s.panelAutoPt else g.winH / 3
    | some r => if p.panelPt > 0 then p.panelPt else head + (r - min r 1) * ch / 100
  let split : Layout.Points.Split := if s.other?.isNone then .one else
    match p.splitProp with
    | some (l, r) => .ratio l r
    | none => if p.splitWidth == 0 then .even
      else .right (if p.splitPt > 0 then p.splitPt else Layout.splitPtOf p.splitWidth cw)
  { winW := g.winW, top, bottom := Layout.cardsBottom g.winH p.statusBar,
    side := if p.sidebarPt > 0 then p.sidebarPt else p.sidebarWidth * cw / 100,
    sideShown := p.sidebar,
    info := if p.infoPt > 0 then p.infoPt else (p.infoWidth * cw + 99) / 100,
    infoShown := p.infoview, split, panel, panelShown := s.build.visible }

/-- `l` with its editor tiles' cells drawn moved up by the part of a row their tabs are scrolled
by (`PxTile.dy`): `sub1` for the focused group's tile (`editor`), `sub2` for the other group's
(`editor2`). -/
def Layout.scrolledBy (l : Layout) (sub1 sub2 : Nat) (fixed1 fixed2 : Nat := 0) : Layout :=
  if sub1 == 0 && sub2 == 0 then l else
  { l with px := l.px.map fun p =>
      { p with tiles := p.tiles.map fun t =>
          if t.name == "editor" then { t with dy := sub1, fixed := fixed1 }
          else if t.name == "editor2" then { t with dy := sub2, fixed := fixed2 } else t } }

/-- `l` with the `tail` under its editor tiles' whole rows (`PxTile.tail`) kept only for a group
whose tab scrolls by points (`ed1` the focused group's, `ed2` the other's): the other tab kinds
draw their own page and show no row in part. -/
def Layout.tailsFor (l : Layout) (ed1 ed2 : Bool) : Layout :=
  if ed1 && ed2 then l else
  { l with px := l.px.map fun p =>
      { p with tiles := p.tiles.map fun t =>
          if (t.name == "editor" && !ed1) || (t.name == "editor2" && !ed2) then { t with tail := 0 }
          else t } }

/-- `l` with its infoview tile's cells drawn moved up by `sub` hundredths of a point (the part of a
row the infoview's body is scrolled by, `InfoviewState.subShown`). -/
def Layout.infoScrolledBy (l : Layout) (sub : Nat) : Layout :=
  if sub == 0 then l else
  { l with px := l.px.map fun p =>
      { p with tiles := p.tiles.map fun t =>
          if t.name == "infoview" then { t with dy := sub } else t } }

/-- `l` with its panel tile's cells drawn moved up by `sub` hundredths of a point (the part of a
line the build output is scrolled by, `BuildPanel.subShown`), its first `fixed` rows (the button
row over the output) kept in place. -/
def Layout.panelScrolledBy (l : Layout) (sub fixed : Nat) : Layout :=
  if sub == 0 then l else
  { l with px := l.px.map fun p =>
      { p with tiles := p.tiles.map fun t =>
          if t.name == "panel" then { t with dy := sub, fixed } else t } }

/-- The build output's rows in a panel `h` rows high (its header and button row taken off). -/
def State.buildBodyRows (s : State) (h : Nat) : Nat :=
  h - min h (1 + Panel.buttonRows s.panel.tab s.build.data.running)

/-- Whether a tab of this kind scrolls by points with pixel chrome (VS Code's editor, diff editor
and Markdown preview do): a text, diff or Markdown preview tab. The other kinds scroll by rows or
not at all (Welcome scrolls by its own points, an image zooms, a web page scrolls itself). -/
def EditorDoc.scrollsByPt (d : EditorDoc) : Bool :=
  d.kind == .text || d.kind.isDiff || d.kind.isMarkdown

/-- The part of a row a tab is scrolled by, as drawn: `scrollSub` for the kinds that scroll by
points (`scrollsByPt`), 0 for the others. -/
def EditorDoc.subShown (d : EditorDoc) : Nat := if d.scrollsByPt then d.scrollSub else 0

/-- The rows at the top of a tab's text area that do not scroll: a Markdown preview's toolbar. -/
def EditorDoc.fixedRows (d : EditorDoc) : Nat := if d.kind.isMarkdown then 1 else 0

/-- The side bar's rows in points with pixel chrome and the OUTLINE section on: `(top, bottom)`,
from under the side bar's title to the card's bottom edge less its border; `none` otherwise. -/
def State.sideRowsPt? (s : State) (l : Layout) : Option (Nat × Nat) := do
  let p ← l.px
  if l.sidebar.isEmpty || !s.prefs.chrome.outlineSection then none
  let bottom := p.sidebar.y + p.sidebar.h - min (p.sidebar.y + p.sidebar.h) 1
  return (p.sidebar.y + 1 + VsM.paneTitleH, bottom)

/-- The smallest OUTLINE section a sash drag leaves: its header and one row (VS Code's pane
minimum, a header and a little body). -/
def State.outlineMinPt : Nat := FileTree.headerPt + VsM.rowH

/-- The smallest tree a sash drag leaves above the OUTLINE section: its folder's header and one
row. -/
def State.treeMinPt : Nat := FileTree.headerPt + VsM.rowH

/-- The OUTLINE section's height `pt` (header included) clamped to what the side bar's rows
`(top, bottom)` hold: at least `outlineMinPt`, leaving the tree `treeMinPt`. -/
def State.outlineClamp (top bottom pt : Nat) : Nat :=
  let room := bottom - min bottom top
  max outlineMinPt (min pt (room - min room treeMinPt))

/-- The OUTLINE section's automatic height in points (its sash set none), its header included: a
row per symbol (at least one), at most half the side bar's rows `room` points. It follows the
window by points, so the section's header moves with the window's bottom without jumping back a
row. -/
def State.outlineAutoPt (s : State) (room : Nat) : Nat :=
  min (FileTree.headerPt + max 1 s.cur.symbols.size * VsM.rowH) (room / 2)

/-- The y of the OUTLINE section's header with pixel chrome (the section expanded and the side bar
tall enough for both minimums): the card's bottom less the section's height in points, the one its
sash set (`LayoutPrefs.outlinePt`) or else the automatic one (`outlineAutoPt`), clamped; `none`
otherwise (the section in rows, as in the terminal). -/
def State.outlineTopPt? (s : State) (l : Layout) : Option Nat := do
  if !s.outlineOpen then none
  let (top, bottom) ← s.sideRowsPt? l
  if bottom < top + outlineMinPt + treeMinPt then none
  let pt := if s.prefs.outlinePt == 0 then s.outlineAutoPt (bottom - top) else s.prefs.outlinePt
  return bottom - outlineClamp top bottom pt

/-- With the OUTLINE section's height in points (`outlineTopPt?`): the tree's whole rows above
the section (from its first row shown, its folder headers 28 points) and the section's whole
symbol rows under its header; `none` without pixel chrome. -/
def State.outlineFit? (s : State) (l : Layout) : Option (Nat × Nat) := do
  let t ← s.outlineTopPt? l
  let (top, bottom) ← s.sideRowsPt? l
  let rs := s.tree.rows
  let (n, _) := (List.range 400).foldl (init := (0, top, false)) (fun (n, y, stop) k =>
    if stop then (n, y, true) else
    let h := FileTree.rowPt rs (s.tree.scroll + k)
    if y + h ≤ t then (n + 1, y + h, false) else (n, y, true)) |> fun (n, y, _) => (n, y)
  return (n, (bottom - min bottom (t + FileTree.headerPt)) / VsM.rowH)

/-- `l` with its side bar's rows the OUTLINE section's points give (`outlineFit?`: the tree's
whole rows, the header, the section's whole rows), when its height is set in points. -/
def Layout.withOutlineFit (l : Layout) (s : State) : Layout :=
  match s.outlineFit? l with
  | some (tr, br) => { l with sidebar := { l.sidebar with h := tr + 1 + br } }
  | none => l

/-- Where every pane goes for the state's window size. In the terminal: `Layout.compute` over the
cells. With pixel chrome: the point layout (`Layout.Points`) over the window's points, and the
cells derived from it (`Layout.Points.cells`), so the layout is a function of the state and the
window size in points alone; then every pane in points (`Layout.withPx`). -/
def layout (s : State) : Layout :=
  let p := s.layoutPrefs
  let findRows := (s.find?.map (·.rows)).getD 0
  let lc2 := (s.otherCur?.map (·.buf.lineCount)).getD 0
  match s.pxGeom with
  | some g =>
    let i := s.pointInput p g
    let pn := Layout.Points.panes i
    Layout.Points.cells p i pn g.cellW g.cellH (State.barShownPx p g) p.banner s.docCount findRows
      s.buf.lineCount (s.other?.map fun _ => s.activeGroup == 1) lc2
    -- the tree's 22 point rows, then every pane in points
    |>.pxSidebar s.pxGeom
    |>.withPx s.pxGeom
    -- the OUTLINE section's height in points, when its sash set one
    |>.withOutlineFit s
    -- the editor tiles moved by the part of a row their tabs are scrolled by
    |>.scrolledBy s.cur.subShown ((s.otherCur?.map (·.subShown)).getD 0) s.cur.fixedRows
      ((s.otherCur?.map (·.fixedRows)).getD 0)
    -- and the infoview's
    |>.infoScrolledBy s.cur.info.subShown
    -- the row in part under the whole rows for the tabs that scroll by points
    |>.tailsFor s.cur.scrollsByPt ((s.otherCur?.map (·.scrollsByPt)).getD true)
    -- and the build output's
    |> fun l => if s.panel.tab != .build then l else
      l.panelScrolledBy (s.build.subShown (s.buildBodyRows l.panel.h))
        (Panel.buttonRows .build s.build.data.running)
  | none =>
  -- the gutter follows the line count, of the other group's tab too
  let go (p : LayoutPrefs) :=
    Layout.compute p s.cols s.rows s.docCount s.build findRows s.buf.lineCount
      (s.other?.map fun _ => (s.prefs.splitWidth, s.activeGroup == 1)) lc2
  let l := go p
  -- the infoview yields to a split that would not fit beside it (the user's groups stay; the
  -- preference is kept, so the infoview shows again once both fit)
  if s.other?.isSome && p.infoview && l.splitBorder.isEmpty then
    let l' := go { p with infoview := false }
    if l'.splitBorder.isEmpty then l else l'
  else l

/-- The pane sizes made the points' (GUI with pixel chrome). After a zoom (the cell size changed
since the last sync) the cells follow the points; otherwise a change of the cells (a key, a
double click, the config, the session) sets the points (`n` cells: `n × cell`), and points not
known yet (an old config) come from the cells. Then the sizes the point layout gives the panes
are kept as theirs, as VS Code's split views keep their views' sizes from one layout to the next:
a side bar that gave way to a narrow window stays at that width when the window grows again (the
editor takes the room), and a split read from a session gets its proportions. -/
def State.syncPanePts (s : State) : State := Id.run do
  let some g := s.pxGeom | return s
  let cw := max g.cellW 1
  let ch := max g.cellH 1
  let cellsOf (pt : Nat) : Nat := (pt * 100 + cw / 2) / cw
  let ptOf (c : Nat) : Nat := c * cw / 100
  let head := 2 + VsM.paneTitleH
  let rowsOf (pt : Nat) : Nat := 1 + (pt - min pt head) * 100 / ch
  let ptOfRows (r : Nat) : Nat := head + (r - min r 1) * ch / 100
  let zoom := s.paneCell != (0, 0) && s.paneCell != (g.cellW, g.cellH)
  let mut p := s.prefs
  if zoom then
    if p.sidebarPt > 0 then p := { p with sidebarWidth := cellsOf p.sidebarPt }
    if p.infoPt > 0 then p := { p with infoWidth := p.infoPt * 100 / cw }
    if p.splitPt > 0 && p.splitWidth > 0 then
      p := { p with splitWidth := Layout.splitCellsOf p.splitPt cw }
    if p.panelPt > 0 && p.panelRows.isSome then p := { p with panelRows := some (rowsOf p.panelPt) }
  else
    if p.sidebarPt == 0 || cellsOf p.sidebarPt != p.sidebarWidth then
      p := { p with sidebarPt := ptOf p.sidebarWidth }
    if p.infoPt == 0 || p.infoPt * 100 / cw != p.infoWidth then
      p := { p with infoPt := (p.infoWidth * cw + 99) / 100 }
    if p.splitWidth == 0 then p := { p with splitPt := 0, splitProp := none }
    else if p.splitPt == 0 || Layout.splitCellsOf p.splitPt cw != p.splitWidth then
      p := { p with splitPt := Layout.splitPtOf p.splitWidth cw, splitProp := none }
    match p.panelRows with
    | none => p := { p with panelPt := 0 }
    | some r =>
      if p.panelPt == 0 || rowsOf p.panelPt != r then p := { p with panelPt := ptOfRows r }
  -- the sizes the layout gave, and the cells that follow from them
  let l := layout { s with prefs := p }
  if l.sidePt > 0 then p := { p with sidebarPt := l.sidePt, sidebarWidth := cellsOf l.sidePt }
  if l.infoPt > 0 then p := { p with infoPt := l.infoPt, infoWidth := l.infoPt * 100 / cw }
  if l.splitPt > 0 && p.splitWidth > 0 then
    let room := (l.px.map (·.splitRoom)).getD 0
    p := { p with splitPt := l.splitPt, splitWidth := Layout.splitCellsOf l.splitPt cw,
                  splitProp := p.splitProp.orElse fun _ =>
                    some (room - min room l.splitPt, l.splitPt) }
  if p.panelRows.isSome && l.panelPt > 0 then
    p := { p with panelPt := l.panelPt, panelRows := some (rowsOf l.panelPt) }
  -- the panel's automatic height: a third of the window at the first layout, then the height the
  -- layout gave it (VS Code's grid keeps a view's size while the window changes)
  let auto := if s.panelAutoPt > 0 then s.panelAutoPt else g.winH / 3
  let auto := if p.panelRows.isNone && l.panelPt > 0 then l.panelPt else auto
  if p == s.prefs && s.paneCell == (g.cellW, g.cellH) && auto == s.panelAutoPt then return s
  return { s with prefs := p, paneCell := (g.cellW, g.cellH), panelAutoPt := auto }

/-- The split view a sash of kind `k` belongs to in the point layout of `i`, the sash's index in
it, and the offset that turns the end of the view before the sash into the point the pointer
holds (points along the split view's axis); `none`: not a sash, or no split. -/
def pointSashOf (i : Layout.Points.Input) (k : Drag) : Option (SplitView × Nat × Nat) :=
  match k with
  | .sidebarBorder => some (Layout.Points.row i, Layout.Points.sideSash, 0)
  | .infoBorder => some (Layout.Points.row i, Layout.Points.infoSash, 0)
  -- the pointer holds the panel card's top edge, a gap under the editor card
  | .panelHeader => some (Layout.Points.column i, Layout.Points.panelSash, i.top + VsM.gap)
  | .splitBorder =>
    let pn := Layout.Points.panes i
    let room := Layout.Points.groupRoom i pn.editor
    (Layout.Points.proportionsOf i.split room).map fun (l, r) =>
      -- the groups start at the editor card's inner left edge
      (Layout.Points.groups l r room, Layout.Points.splitSash,
        Layout.Points.actPt + pn.side + VsM.gap + 1)
  | _ => none

/-- A sash of the pixel chrome dragged to `pos` (points along its axis: x for the side bar's, the
infoview's and the split's border, y for the panel's top edge), as VS Code's split views drag a
sash (`SplitView.dragStart`, `dragTo`, `dragEnd`): the first motion starts the drag from the
point where the pointer was pressed (`State.pressPt?`; the sash's position when no press point is
known), every motion resizes by the pointer's travel from there, the views on either side
clamped to their limits (the side bar snaps shut more than half its minimum below it, and opens
again when dragged back), and the new sizes become the panes' (the split's as its proportions).
Other drags, and `s` without pixel geometry, are unchanged. -/
def State.sashDragTo (s : State) (k : Drag) (pos : Nat) : State := Id.run do
  let some g := s.pxGeom | return s
  let cw := max g.cellW 1
  let ch := max g.cellH 1
  let i := s.pointInput s.layoutPrefs g
  let some (sv, idx, origin) := pointSashOf i k | return s
  -- measured from the press, as VS Code's sash: a press beside the border's exact point does not
  -- make the border jump to the pointer
  let pressed := s.pressPt?.map fun (x, y) => if k == .panelHeader then y else x
  let (d, start) := s.sash?.getD
    (sv.dragStart idx, pressed.getD (origin + sv.offsets.getD (idx + 1) 0))
  let sv := (sv.dragTo d ((pos : Int) - start)).dragEnd
  let at_ (n : Nat) := SplitView.itemAt sv.items n
  let mut p := s.prefs
  match k with
  | .sidebarBorder | .infoBorder =>
    let sd := at_ 1
    let pt := if sd.visible then sd.size else sd.cachedSize.getD p.sidebarPt
    p := { p with sidebar := sd.visible, sidebarPt := pt,
                  sidebarWidth := (pt * 100 + cw / 2) / cw }
    let inf := at_ 4
    if inf.visible && i.infoShown then
      p := { p with infoPt := inf.size, infoWidth := inf.size * 100 / cw }
  | .panelHeader =>
    let pt := (at_ 2).size
    let head := 2 + VsM.paneTitleH
    p := { p with panelPt := pt, panelRows := some (1 + (pt - min pt head) * 100 / ch) }
  | _ =>
    let (l, r) := ((at_ 0).size, (at_ 1).size)
    p := { p with splitProp := some (l, r), splitPt := r, splitWidth := Layout.splitCellsOf r cw }
  return { s with prefs := p, sash? := some (d, start) }

/-- The pane sizes to save: the points, and the cells at the default editor font
(Menlo 12: what a terminal or an older build reads), so the cells written do not depend on the zoom
in force. -/
def State.savedPanes (s : State) : LayoutPrefs × PanePts :=
  let p := s.prefs
  match s.pxGeom with
  | none => (p, { sidebar := (some p.sidebarPt).filter (· > 0),
                  info := (some p.infoPt).filter (· > 0),
                  panel := (some p.panelPt).filter (· > 0),
                  split := (some p.splitPt).filter (· > 0) })
  | some g =>
    -- the cell size at 12 points (Menlo's advance and line height scale with the size)
    let cw := max 1 (g.cellW * 12 / max g.fontPt 1)
    let ch := max 1 (g.cellH * 12 / max g.fontPt 1)
    let cellsOf (pt : Nat) : Nat := (pt * 100 + cw / 2) / cw
    let head := 2 + VsM.paneTitleH
    let p := { p with
      sidebarWidth := if p.sidebarPt > 0 then max Layout.minSidebarWidth (cellsOf p.sidebarPt)
        else p.sidebarWidth
      infoWidth := if p.infoPt > 0 then max Layout.minInfoWidth (cellsOf p.infoPt) else p.infoWidth
      splitWidth := if p.splitPt > 0 && p.splitWidth > 0 then cellsOf p.splitPt else p.splitWidth
      panelRows := if p.panelPt > 0 then
          p.panelRows.map fun _ => max 2 (1 + (p.panelPt - min p.panelPt head) * 100 / ch)
        else p.panelRows }
    (p, { sidebar := (some p.sidebarPt).filter (· > 0), info := (some p.infoPt).filter (· > 0),
          panel := (some p.panelPt).filter (· > 0),
          split := (some p.splitPt).filter (· > 0) })

/-- The message of a panel that cannot show: `Layout.panelHeight` needs 12 rows
under the command bar, so with the bar shown the window needs 13. -/
def State.panelTooSmallMsg (s : State) : String :=
  let need := if (layout s).commandBar.isEmpty then 12 else 13
  s!"The panel needs at least {need} rows (now {s.rows})"

/-- The region under a cell with the GUI's wide border hits (`Layout.hit … wide`). -/
def State.hitAt (s : State) (col row : Nat) : Option Region := (layout s).hit col row s.isGui

namespace State

/-- The tab whose label covers screen column `col` of the tab bar (starting at `x0`), as
`tabBarItems` lays the bar out; the `Bool` says the column is on the tab's close button. -/
def tabAt (s : State) (x0 col : Nat) : Option (Nat × Bool) :=
  let (_, _, items) := s.tabBarItems (layout s).tabBar.w
  (items.find? fun (_, x, l) => x0 + x ≤ col && col < x0 + x + Ideil.Term.listWidth l.toList).map
    fun (i, x, l) =>
      -- the label's last two cells (`× `) are the close button
      let w := Ideil.Term.listWidth l.toList
      (i, s.prefs.chrome.tabClose && x0 + x + w ≤ col + 2)

end State

namespace State

/-- Rows for buffer text (minus message line, status bar, tab bar and build panel, and a
Markdown preview's toolbar row). -/
def editorRows (s : State) : Nat :=
  (layout s).text.h - (if s.cur.kind.isMarkdown then 1 else 0)

/-- Columns of the editor area, including gutter. -/
def editorCols (s : State) : Nat := let l := layout s; l.gutter.w + l.text.w

/-- Whether the goals pane is actually drawn (needs enough width). -/
def goalsVisible (s : State) : Bool := (layout s).infoview.w > 0

/-- Columns of the text area (without the gutter). -/
def textCols (s : State) : Nat := (layout s).text.w

/-- The active document has unsaved changes. -/
def dirty (s : State) : Bool := s.doc.dirty

/-- Scroll so the cursor is visible. -/
def ensureVisible (s : State) : State :=
  let p := s.buf.cur
  let h := max s.editorRows 1
  let w := max s.textCols 1
  let off := p.line < s.scrollLine || p.line ≥ s.scrollLine + h
  -- a jump to an off-screen line centres it (clamped to the last full screen)
  let sl := if s.centerJump && off then
      min (p.line - h / 2) (s.buf.lineCount - min s.buf.lineCount h)
    else if p.line < s.scrollLine then p.line
    else if p.line ≥ s.scrollLine + h then p.line + 1 - h else s.scrollLine
  -- math preview: display blocks take rows, so the caret's row is counted from the top
  let sl := if !s.mathActive || p.line < sl then sl else Id.run do
    let mut sl := sl
    let mut rows :=
      (List.range (p.line - sl)).foldl (fun n i => n + 1 + s.mathExtraRows (sl + i)) 0
    while rows ≥ h && sl < p.line do
      rows := rows - (1 + s.mathExtraRows sl)
      sl := sl + 1
    return sl
  -- horizontal scroll in cells: advance `scrollCol` (a codepoint index) until the
  -- cells from it to the cursor leave room for the cursor's own cell
  let sc := if p.col < s.scrollCol then p.col
    else if s.mathActive && !(s.lineMap p.line).isIdentity then Id.run do
      -- math preview: the cells through the map at candidate scrolls, the first scroll that
      -- shows the caret found by halving (each try maps the line once, so a far jump costs the
      -- logarithm of the distance, not the distance), no farther than the drawn part's end
      let hides (sc : Nat) : Bool := (s.lineMapAt p.line sc).toDisplay p.col ≥ w
      let cap := min p.col (s.lineMap p.line).chars.size
      if !hides s.scrollCol || cap ≤ s.scrollCol then return s.scrollCol
      if hides cap then return cap
      -- `hides lo` and `!hides hi` throughout
      let mut lo := s.scrollCol
      let mut hi := cap
      for _ in [0:64] do
        if hi ≤ lo + 1 then break
        let mid := (lo + hi) / 2
        if hides mid then lo := mid else hi := mid
      return hi
    else Id.run do
    -- a caret past the drawn part of a line the editor cuts (`Text.renderLimit`) is drawn after
    -- the marker: the cells up to the marker's end are revealed, and only the drawn part is read
    let line := s.buf.getLine p.line
    let cut := Text.cutForView line && p.col > Text.renderLimit && !s.cur.renderAll
    let pc := if cut then Text.renderLimit else p.col
    let seg := (Text.window line s.scrollCol (pc - min pc s.scrollCol)).toList
    let mut sc := s.scrollCol
    -- columns past the end of the line count one cell each
    let mut width := Ideil.Term.listWidth seg + (pc - min pc s.scrollCol - seg.length) +
      (if cut then overflowCells line.length else 0)
    let mut rest := seg
    while width ≥ w do
      match rest with
      | c :: cs => width := width - Ideil.Term.charWidth c; rest := cs
      | [] => width := width - 1
      sc := sc + 1
    return if cut then min sc pc else sc
  -- the caret on the first row, partly scrolled out at the top: the row is shown whole (VS
  -- Code reveals the caret's line)
  let s := s.setScroll sl sc
  if p.line == sl && s.scrollSub > 0 then s.setScrollPos sl 0 else s

/-- Whether the active tab scrolls by points: the GUI with pixel chrome and a text, diff or
Markdown preview tab (`EditorDoc.scrollsByPt`). The terminal UI and the other tab kinds scroll by
whole rows. -/
def pixelScroll (s : State) : Bool := s.pxGeom.isSome && s.cur.scrollsByPt

/-- The editor's row height in hundredths of a point (the cell height; 100 without pixel
geometry). -/
def rowHund (s : State) : Nat := max ((s.pxGeom.map (·.cellH)).getD 100) 1

/-- The editor's scroll position in hundredths of a point: `scrollLine` rows of `rowHund` and
`scrollSub` below them. -/
def scrollPos (s : State) : Nat := s.scrollLine * s.rowHund + s.scrollSub

/-- Scroll the active text tab by `d` whole points (+ down), as VS Code's editor scrolls by
pixels: the position is kept between the top and the last line's top, the first row shown is the
position over the row height (`scrollLine`), the rest is `scrollSub`. Without `pixelScroll`, by
the rows of `d` points (rounded toward zero). -/
def scrollByPt (s : State) (d : Int) : State :=
  let rh := s.rowHund
  let mx := (s.buf.lineCount - min s.buf.lineCount 1) * rh
  let pos := min mx (Int.toNat (Int.ofNat s.scrollPos + d * 100))
  if s.pixelScroll then s.setScrollPos (pos / rh) (pos % rh)
  else s.setScrollLine (pos / rh)

/-- The rows after the focused group's text area that its tile shows in part (`PxTile.rowsAfter`:
moved up by part of a row, or the pane's points under its whole rows): 0 in the terminal. -/
def textRowsAfter (s : State) (l : Layout := layout s) : Nat :=
  match l.px with
  | some p => ((p.tiles.find? (·.name == "editor")).map (·.rowsAfter p.geom.cellH)).getD 0
  | none => 0

/-- The editor's view height in hundredths of a point: its text area's whole rows and the points
under them (`PxTile.tail`); the rows times `rowHund` without pixel geometry. -/
def textViewHund (s : State) (l : Layout := layout s) : Nat :=
  let tail := match l.px with
    | some p => ((p.tiles.find? (·.name == "editor")).map (·.tail)).getD 0
    | none => 0
  l.text.h * s.rowHund + tail

/-- `s` with the row drawn at text area row `k` (from 0) made whole, as VS Code reveals the line a
press puts the caret on: a first row moved up under the top is shown from its top, a row cut by
the bottom (the rows after the whole ones) scrolled up to end at the bottom. Other rows, and the
terminal, unchanged. -/
def revealTextRow (s : State) (k : Nat) : State :=
  if !s.pixelScroll then s else
  if k == 0 && s.scrollSub > 0 then s.setScrollPos s.scrollLine 0 else
  let bottom := (k + 1) * s.rowHund
  let view := s.textViewHund + s.scrollSub
  if bottom ≤ view then s else s.scrollByPt (Int.ofNat ((bottom - view + 99) / 100))

/-- The screen row a GUI mouse event over the focused group's text area stands for: the row drawn
under its point. In an editor scrolled by part of a row (`PxTile.dy`) the bottom of the text area
shows part of the row after it, `text.y + text.h` (the hit map gives its last row there, which
keeps the region right); everywhere else the event's own row (the hit map's cell, a scripted
cell, the terminal's). -/
def textRowOf (s : State) (m : Ideil.Term.Mouse) : Nat :=
  match m.pt, (layout s).px with
  | some (x, y), some p =>
    match p.tiles.find? fun t => t.name == "editor" && t.inPart with
    | some t =>
      if (p.tileRect t).contains x y then
        t.src.y + p.tileRowAt t y
      else m.row
    | none => m.row
  | _, _ => m.row

/-- Whether screen cell (`col`, `row`) is on the row after the text area that an editor scrolled
by part of a row shows at its bottom (`textRowOf`), in the text's columns. -/
def onRowAfterText (s : State) (col row : Nat) : Bool :=
  let l := layout s
  let t := l.text
  s.textRowsAfter l > 0 && row ≥ t.y + t.h && row < t.y + t.h + s.textRowsAfter l &&
    t.x ≤ col && col < t.x + t.w

/-- Narrowest terminal that shows the goals pane. -/
def goalsMinCols (s : State) : Nat := s.prefs.infoWidth + Layout.infoReserve

/-- The cells the text may scroll past the end of the widest line: VS Code's
`editor.scrollBeyondLastColumn` (4 columns), and with pixel chrome the editor's overlay scrollbar
(14 points, as VS Code adds `verticalScrollbarWidth` to the content width). -/
def scrollBeyondCols (s : State) : Nat :=
  4 + match s.pxGeom with
    | some g => (1400 + g.cellW - 1) / max g.cellW 1
    | none => 0

/-- The cells a line on screen may fill: the text area's width less `scrollBeyondCols` (at
least 1). -/
def scrollRoom (s : State) : Nat :=
  let w := max s.textCols 1
  max (w - min w s.scrollBeyondCols) 1

/-- The buffer lines on screen, from `scrollLine`. -/
def linesOnScreen (s : State) : List String :=
  let last := min (s.scrollLine + max s.editorRows 1) s.buf.lineCount
  (List.range (last - min last s.scrollLine)).map fun i => s.buf.getLine (s.scrollLine + i)

/-- How many codepoints from the head of `cs` fit in `budget` cells (`Ideil.Term.charWidth`), and
whether one more would not fit (`true`) rather than `cs` running out (`false`). -/
def fitCount (cs : List Char) (budget : Nat) : Nat × Bool := Id.run do
  let mut used := 0
  let mut n := 0
  for c in cs do
    let w := Ideil.Term.charWidth c
    if used + w > budget then return (n, true)
    used := used + w
    n := n + 1
  return (n, false)

/-- The first codepoint column from which line `l` as the editor draws it (its drawn part,
`Text.shownPart`, and a cut line's marker, `overflowCells`) fits in `room` cells: 0 when it fits
whole. Read from the end of the drawn part backwards: the last `room + 1` codepoints, which are
enough unless zero-width marks among them leave cells over (then the whole drawn part). The cost
is the cells shown, at most `Text.renderLimit` codepoints, whatever the line's length. With `all`
(the render limit off for the editor) the whole line is drawn, without a marker, and read from its
end back over at most `room + 1 + Text.renderLimit` codepoints. -/
def fitFrom (l : String) (room : Nat) (all : Bool := false) : Nat :=
  let t := if all then l else Text.shownPart l
  let n := t.length
  let budget := room - min room (if all then 0 else overflowCells l.length)
  let tail (k : Nat) : List Char := (t.takeEnd k).toString.toList.reverse
  let k := budget + 1
  let (j, full) := fitCount (tail k) budget
  if full || k ≥ n then n - j else
  let k2 := min n (k + Text.renderLimit)
  n - (fitCount (tail k2) budget).1

/-- The largest horizontal scroll (a codepoint index, as `scrollCol`) the lines on screen allow:
the first column from which the widest of them, with `scrollBeyondCols` after its end, still
fills the text area's width (`fitFrom`). 0 when every line on screen fits. As VS Code's maximum
`scrollLeft` after a layout (its widest line is re-measured from the lines it renders, which stop
at `editor.stopRenderingLineAfter` with their marker). Each line is read from its drawn end back
over the room's cells only. -/
def maxScrollCol (s : State) : Nat :=
  let room := s.scrollRoom
  s.linesOnScreen.foldl (fun m l => max m (fitFrom l room s.cur.renderAll)) 0

/-- `sc ≤ maxScrollCol`: some line on screen, shown from codepoint `sc - 1`, is wider than
`scrollRoom` (`fitFrom`, which reads each line from its drawn end back over the room's cells
only, so a very long line costs no more than a short one). -/
def scrollColAllowed (s : State) (sc : Nat) : Bool :=
  let room := s.scrollRoom
  sc == 0 || s.linesOnScreen.any fun l => fitFrom l room s.cur.renderAll ≥ sc

/-- The scroll of the shown text kept and only clamped to the new maximum, in both axes: the
vertical one to the last line (the wheel's maximum), the horizontal one to `maxScrollCol`.
Other tab kinds (a diff, a preview, an image) keep theirs unchanged. -/
def clampScroll (s : State) : State :=
  if s.cur.kind != .text then s else
  let sl := min s.scrollLine (s.buf.lineCount - min s.buf.lineCount 1)
  let s := if sl == s.scrollLine then s else s.setScrollLine sl
  -- the last line's top is the deepest position
  let s := if sl + 1 ≥ s.buf.lineCount && s.scrollSub > 0 then s.setScrollPos sl 0 else s
  if s.scrollColAllowed s.scrollCol then s else
  s.setScroll s.scrollLine (min s.scrollCol s.maxScrollCol)

/-- `(top, sub)` over rows of `h`: `sub` brought below `h` by moving `top` on by the whole rows in
it (the normal form of a position whose row height shrank under it). -/
def resplit (top sub h : Nat) : Nat × Nat := (top + sub / max h 1, sub % max h 1)

/-- The positions kept as a row and the part of it scrolled out, in their normal form (the part
below the row's height) after the row height changed (a zoom changes the cell): every surface
whose rows are the editor's cell high, each tab's editor position in both groups (a text tab's
kept at or above its last line's top) and its infoview's, the build output's, the completion
list's and the scratch output's; the other lists' rows keep their point heights through a zoom.
`s` itself when every one is in its normal form already (the check reads a few numbers per tab).
The one normalisation of a row height change: the reducer's `resize`, the shell's geometry update
and `prepareFrame` before every frame all call it. -/
def normRowSubs (s : State) : State :=
  if s.pxGeom.isNone then s else
  let rh := s.rowHund
  let bad (d : EditorDoc) : Bool :=
    d.scrollSub ≥ rh || Infoview.InfoviewState.subShown d.info ≥ rh
  let fix (d : EditorDoc) : EditorDoc := Id.run do
    let mut d := d
    if d.scrollSub ≥ rh then
      let (l, sub) := resplit d.scrollLine d.scrollSub rh
      let last := d.buf.lineCount - min d.buf.lineCount 1
      d := if d.kind == .text && l ≥ last then { d with scrollLine := last, scrollSub := 0 }
        else { d with scrollLine := l, scrollSub := sub }
    let i := d.info
    if Infoview.InfoviewState.subShown i ≥ rh then
      let (t, sub) := resplit i.scroll i.scrollSub rh
      d := { d with info := { i with scroll := t, scrollSub := sub, subAt := t } }
    return d
  let s := if s.docs.any bad || s.other?.any (·.docs.any bad) then s.mapAllDocs fix else s
  let b := s.build
  let s := match b.scroll with
    | some f =>
      if b.scrollSub < rh then s else
      let (f, sub) := resplit f b.scrollSub rh
      { s with build := { b with scroll := some f, scrollSub := sub } }
    | none => s
  let s := match s.completion? with
    | some c =>
      let h := max 1 (rh / 100)
      if c.scrollSub < h then s else
      let (t, sub) := resplit c.scroll c.scrollSub h
      { s with completion? := some { c with scroll := t, scrollSub := sub } }
    | none => s
  -- the scratch output, counted up from its newest row
  let sc := s.scratch
  if sc.scrollSub < rh then s else
  let (t, sub) := resplit sc.scroll sc.scrollSub rh
  { s with scratch := { sc with scroll := t, scrollSub := sub } }

/-- A resize keeps both scroll positions of both editor groups, clamped to the new maximum
(`clampScroll`), as VS Code's editor does on a layout: the caret may leave the view and is not
brought back, and text that fits after the window grew is shown from its start (the clamp). Every
part-row position is first brought below the row height (`normRowSubs`: a zoom's resize comes with
a new cell). -/
def resize (s : State) (cols rows : Nat) : State :=
  let s1 := { s with cols, rows }.normRowSubs
  let s1 := if s1.isSplit then s1.swapped.clampScroll.swapped else s1
  let s' := s1.clampScroll
  -- the "Split needs at least N editor columns" message follows the size
  let s' := if !s'.message.startsWith "Split needs at least " then s' else
    let l := layout s'
    if s'.isSplit && !l.splitBorder.isEmpty then s'.clearMessage
    else s'.withMessage
      s!"Split needs at least {Layout.splitMinCols} editor columns \
        (now {cols - l.sidebar.w - l.infoview.w})"
  -- the "Sidebar needs at least N columns (now M)" message too: gone once the sidebar fits,
  -- else with the new width
  if !s'.message.startsWith "Sidebar needs at least " then s' else
  if (layout s').sidebar.w > 0 || !s'.prefs.sidebar then s'.clearMessage
  else s'.withMessage s!"Sidebar needs at least {Layout.sidebarMinCols} columns (now {cols})"

end State

end Ideil.UI
