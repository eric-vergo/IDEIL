/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxSide
import Ideil.UI.PxHover
import Ideil.UI.PxHelp
import Ideil.UI.PxLibrary
import Ideil.UI.PxThemeEd
import Ideil.UI.ListSlider
import Ideil.UI.Panel

/-!
# Overlay scrollbars and sashes in pixels

`docs/decisions/WP5-V3-chrome.md`, "Scrollbars and sashes".

**Scrollbars**: VS Code's overlay sliders: 14 points wide on the editor (`editor.scrollbar.
verticalScrollbarSize`), 10 on the lists (the tree, the panel, the infoview), at the pane's right
edge over the content, `scrollbarSlider.background` (`hoverBackground` under the pointer,
`activeBackground` while dragged). The thumbs are the reducer's (`State.scrollThumbs`, in rows); a
point on a slider's band stands for the track cell of its row (`cellAt?`), so the cell rules
(drag, paging) apply.

**Sashes**: the gap between the side bar and the editor card (VS Code's 4 point sash) stands for the
side bar's border cell (a drag resizes it); while dragged, or under the pointer, the sash shows
`sash.hoverBorder` 4 points wide (VS Code delays the hover highlight 300 ms; IDEiL shows it at
once). The panel's sash is `PxPanel`'s; the infoview and split borders keep their cell rules (their
lines are the decorations, in points). -/

namespace Ideil.UI.PxScroll

open Ideil.Term

/-- A slider: the pane, its track's cells, the band in points the track covers (x, w: the slider's
column), the thumb's rows. -/
structure Slider where
  /-- The scrolled pane. -/
  pane : Layout.ScrollPane
  /-- The slider's track in cells. -/
  track : Rect
  /-- The band the track covers in points; `x` and `w` are the slider's column. -/
  band : PxRect
  /-- The thumb's box in points. -/
  thumb : PxRect
deriving Inhabited

/-- The points of track row `k` of a track: the side bar's rows for the tree, the tile's otherwise
(an editor's track is its text area, whatever part of a row the text is scrolled by).
-/
def rowY (p : PxLayout) (ts : Array PxTile) (pane : Layout.ScrollPane) (sideY : Nat) (r : Rect)
    (k : Nat)
    (hdr : Array Bool := #[]) : Nat :=
  match pane with
  | .tree => (PxSide.rowRectH p hdr (r.y + k - min (r.y + k) sideY)).y
  | _ => (p.cellPt (ts.map fun t => { t with dy := 0 }) r.x (r.y + k)).2

/-- The infoview's deepest position with pixel chrome, as `(row, hundredths of a point into it)`:
the last row at the bottom of its body (the points under the whole rows, the tile's `tail`), as its
wheel ends (`Infoview.scrollByPt`). -/
def infoDeepest (s : State) (p : PxLayout) : Nat × Nat :=
  let st := s.infoState
  let u := s.rowHund
  let height := s.infoBodyRows
  let tail := ((p.tiles.find? (·.name == "infoview")).map (·.tail)).getD 0
  let body := (Infoview.rowToggles st s.infoWidth).size - 1
  if tail == 0 then (Infoview.maxScroll st s.infoWidth height, 0) else
    RowScroll.maxOf (fun _ => u) body (height * u + tail)

/-- The panel list's window with pixel chrome: the rows of 22 points (`VsM.rowH`) it has, the first
row shown and the points of it scrolled out (the wheel's view, else the window that holds the
selection), and the deepest position (the last row at the body's bottom, `RowScroll.maxOf`). -/
def listWindow (s : State) (p : PxLayout) : Nat × (Nat × Nat) × (Nat × Nat) :=
  let probs := s.panel.tab == .problems
  let ds := if probs then #[] else PxPanelList.drows s
  let total := if probs then s.problems.size else ds.size
  let view := (PxPanel.bodyRect p).h
  let n := max 1 (view / VsM.rowH)
  let at_ := match PxPanelList.view? s with
    | some v => v
    | none =>
      (if probs then PxPanelList.problemStart s n else PxPanelList.windowStart s n ds, 0)
  (total, at_, RowScroll.maxOf (fun _ => VsM.rowH) total view)

/-- The scroll position of `pane` and the deepest one, in hundredths of a point, as the pane scrolls
with pixel chrome (VS Code's `ScrollbarState`: the slider's place is the position's share of the
deepest): the editor groups by rows of the cell height and the part of a row, to the last line at
the top (`editor.scrollBeyondLastLine`); the tree by its rows' heights; the infoview and the build
output by rows and the part of a row, to their last row at the bottom; a panel list by its 22 point
rows; the terminal by whole rows. `none` without pixel geometry or with nothing to scroll. -/
def position? (s : State) (l : Layout) (pane : Layout.ScrollPane) : Option (Nat × Nat) := do
  let p ← l.px
  let u := max p.geom.cellH 1
  let r ← match pane with
    | .editor =>
      let i ← s.scrollInfo .editor
      let sub := if s.pixelScroll then s.cur.subShown else 0
      pure (i.top * u + sub, (i.total - min i.total 1) * u)
    | .editor2 =>
      let d ← s.otherCur?
      let i ← s.scrollInfo .editor2
      pure (i.top * u + d.subShown, (i.total - min i.total 1) * u)
    | .tree =>
      let rs := s.tree.rows
      let hs := FileTree.rowPt rs
      let (mx, mxSub) ← s.treeDeepest l
      let sum (k : Nat) : Nat := (List.range k).foldl (fun a j => a + hs j) 0
      pure ((sum s.tree.scroll + PxSide.treeSub s) * 100, (sum mx + mxSub) * 100)
    | .infoview =>
      let st := s.infoState
      let (mx, mxSub) := infoDeepest s p
      pure (st.scroll * u + Infoview.subShown st, mx * u + mxSub)
    | .panel =>
      match s.panel.tab with
      | .build =>
        let body := s.panelBody
        let n := s.build.data.lines.size
        pure (s.build.firstLine body * u + s.build.subShown body, (n - min body n) * u)
      | .terminal =>
        let i ← s.scrollInfo .panel
        pure (i.top * u, (i.total - min i.total i.visible) * u)
      | .scratch => none
      | _ =>
        let (_, (st, sub), (mx, mxSub)) := listWindow s p
        pure ((st * VsM.rowH + sub) * 100, (mx * VsM.rowH + mxSub) * 100)
  if r.2 == 0 then none else return (min r.1 r.2, r.2)

/-- A slider's thumb offset in points from its track's top: the scroll position's share of the
deepest (`position?`) times the room the thumb moves in (the track's `trackH` less the thumb's
`thumbH`); `none` when the pane has no position in points. -/
def thumbY (s : State) (l : Layout) (pane : Layout.ScrollPane) (trackH thumbH : Nat) :
    Option Nat := do
  let (pos, mx) ← position? s l pane
  return pos * (trackH - min trackH thumbH) / mx

/-- The position whose thumb is drawn `t` points below the track's top when the thumb moves in
`room` points over positions up to `mx`: the least position drawn there (`thumbY` rounds down), so
the drawn thumb is exactly at `t` when `mx ≥ room`; clamped to the track. -/
def posAt (room mx t : Nat) : Nat := ListSlider.posAt room mx t

/-- `s` with `pane` scrolled to `pos` hundredths of a point (`position?`'s units), each pane by its
own rules: the editor's line and the part of it (whole rows on a tab that does not scroll by points
and inside a display formula's rows, `setScrollTop`); the tree and a panel list from their top by
`RowScroll.move` (a list keeps the result as the wheel's view, `PanelState.listView`); the
infoview and the build output likewise over their rows; the terminal to the nearest row. A position
past the last whole point is rounded up, so the thumb is drawn no higher than asked. -/
def setPos (s : State) (l : Layout) (pane : Layout.ScrollPane) (pos : Nat) : State := Id.run do
  let some p := l.px | return s
  let u := max p.geom.cellH 1
  let pts := (pos + 99) / 100
  match pane with
  | .editor =>
    let s := s.setScrollTop .editor (pos / u)
    -- the part of a row on a line's own first row (not inside a display formula's rows)
    let first := s.scrollLine + s.mathRowsBefore s.scrollLine == pos / u
    s.setScrollPos s.scrollLine (if s.pixelScroll && first then pos % u else 0)
  | .editor2 =>
    return { s with other? := s.other?.map fun g => { g with docs := g.docs.modify g.active fun d =>
        let mx := d.buf.lineCount - min d.buf.lineCount 1
        let line := min (pos / u) mx
        { d with scrollLine := line,
                 scrollSub := if d.scrollsByPt && line == pos / u then pos % u else 0 } } }
  | .tree =>
    let some (mx, mxSub) := s.treeDeepest l | return s
    let (scroll, scrollSub) := RowScroll.move (FileTree.rowPt s.tree.rows) mx 0 0 pts mxSub
    return { s with tree := { s.tree with scroll, scrollSub } }
  | .infoview =>
    let (mx, mxSub) := infoDeepest s p
    let (scroll, scrollSub) := RowScroll.move (fun _ => u) mx 0 0 pos mxSub
    s.setInfo { s.infoState with scroll, scrollSub, subAt := scroll }
  | .panel =>
    match s.panel.tab with
    | .build =>
      let body := s.panelBody
      let n := s.build.data.lines.size
      let mx := n - min body n
      let (t, sub) := RowScroll.move (fun _ => u) mx 0 0 pos
      let follow := t ≥ mx && s.build.sel.isNone
      return { s with build := { s.build with scroll := if follow then none else some t,
                                              scrollSub := if follow then 0 else sub } }
    | .terminal => s.setScrollTop .panel ((pos + u / 2) / u)
    | .scratch => s
    | t =>
      let (_, _, (mx, mxSub)) := listWindow s p
      let (st, sub) := RowScroll.move (fun _ => VsM.rowH) mx 0 0 pts mxSub
      let ds := if t == .problems then #[] else PxPanelList.drows s
      let sc := if t == .problems then st else ((ds[st]?.bind PxPanelList.DRow.item?).getD 0)
      return { s with panel :=
          { s.panel with listWheel := true, listView := some (t, st, sub) }.withListScroll sc }

/-- The overlay sliders of the panes that scroll, with their tracks and thumbs; empty without
pixel geometry. -/
def sliders (s : State) (l : Layout := layout s) : Array Slider := Id.run do
  let some p := l.px | return #[]
  let ts := p.tiles
  let mut out := #[]
  for (pane, r, off, len) in s.scrollThumbs do
    -- modern UI's list scrollbars are 8 (`applyScrollbarSize`), the editor's 14
    let w := if pane == .editor || pane == .editor2 then 14 else 8
    let right := match pane with
      | .tree => p.sidebar.x + p.sidebar.w - min (p.sidebar.x + p.sidebar.w) 1
      -- the point-exact infoview's slider at the card's edge (its cells may end before
      -- it)
      | .infoview =>
        if l.infoPt > 0 then
          p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1 else
            (p.cellPt ts r.x r.y).1 + p.geom.cellW / 100
      | _ => (p.cellPt ts r.x r.y).1 + p.geom.cellW / 100
    let rh := if pane == .tree then VsM.rowH else p.geom.cellH / 100
    let hdr := if pane == .tree then PxSide.headerFlags s l else #[]  -- headers 28
    let y0 := rowY p ts pane l.sidebar.y r 0 hdr
    let y1 := rowY p ts pane l.sidebar.y r (r.h - min r.h 1) hdr + rh
    let t0 := rowY p ts pane l.sidebar.y r off hdr
    let t1 := rowY p ts pane l.sidebar.y r (off + len - min (off + len) 1) hdr + rh
    let th := t1 - min t1 t0
    -- the tree's track is its view, whatever rows it shows (its headers are taller), and its
    -- thumb VS Code's share of it (`ScrollbarState`: the view over the rows' height, at least 20)
    let (y0, y1, th) := match pane, s.treeView l with
      | .tree, some (a, b) =>
        let rs := s.tree.rows
        let total := (List.range rs.size).foldl (fun t j => t + FileTree.rowPt rs j) 0
        let v := b - a
        (a, b, min v (max 20 (v * v / max total 1)))
      | _, _ => (y0, y1, th)
    -- the thumb at its exact share of the position (`thumbY`), as VS Code's slider follows the
    -- scroll position
    let t0 := (thumbY s l pane (y1 - min y1 y0) th).map (y0 + ·) |>.getD t0
    out := out.push { pane, track := r, band := ⟨right - min right w, y0, w, y1 - min y1 y0⟩,
                      thumb := ⟨right - min right w, t0, w, th⟩ }
  return out

/-- `s` with the pane of slider `sl` scrolled so that its thumb is drawn with its top at `top`
(window points; clamped to the track): the inverse of how the thumb is drawn (`thumbY`, `posAt`). -/
def dragTo (s : State) (l : Layout) (sl : Slider) (top : Nat) : State :=
  let room := sl.band.h - min sl.band.h sl.thumb.h
  match position? s l sl.pane with
  | some (_, mx) => setPos s l sl.pane (posAt room mx (top - min top sl.band.y))
  | none => s

/-- A left press at height `y` on slider `sl`, as VS Code's scroll bar takes it: on the thumb, the
state as it is and the points below the thumb's top where it was grabbed; in the track off the
thumb, the pane scrolled so that the thumb is centred on the press
(`ScrollbarState.getDesiredScrollPositionFromOffset`) and the point of the thumb now under the
pointer, which then holds the thumb for a drag (`AbstractScrollbar._sliderPointerDown`). -/
def press (s : State) (sl : Slider) (y : Nat) : State × Nat :=
  let th := sl.thumb.h
  if sl.thumb.y ≤ y && y < sl.thumb.y + th then (s, y - sl.thumb.y) else
  let s := dragTo s (layout s) sl (y - min y (th / 2))
  let t := (((sliders s).find? (·.pane == sl.pane)).map (·.thumb.y)).getD sl.thumb.y
  (s, min (y - min y t) (th - min th 1))

/-! ### Sliders over a popup, a page or a section

The OUTLINE section, the key reference, the hover and the completion list draw their own sliders
(`PxSide.outlineThumb?`, `PxHelp.slider?`, `PxHover.hoverSlider?`, `PxHover.suggestSlider?`); the
GUI shell's point pass drags them by the same rule as the panes' (`overlayEvents`, `posAt`), as VS
Code's Outline view, hover and suggest widget let their scroll bars be dragged. The quick pick, the
Library page and the theme designer's list draw theirs with `ListSlider` and are dragged here the
same way (`Overlay.list`). -/

/-- A slider the point pass drags. -/
inductive Overlay
  /-- The OUTLINE section's. -/
  | outline
  /-- The key reference's. -/
  | help
  /-- The hover's. -/
  | hover
  /-- The completion list's. -/
  | suggest
  /-- The slider of a list drawn with `ListSlider`: the quick pick's, the Library page's, the theme
  designer's. -/
  | list (k : ListSlider.Kind)
deriving BEq, Repr, Inhabited

/-- The number `State.overlayDrag?` keeps for a slider. -/
def Overlay.code : Overlay → Nat
  | .outline => 0 | .help => 1 | .hover => 2 | .suggest => 3 | .list k => k.code

/-- The slider of a number `Overlay.code` gave. -/
def Overlay.ofCode? : Nat → Option Overlay
  | 0 => some .outline | 1 => some .help | 2 => some .hover | 3 => some .suggest
  | n => (ListSlider.Kind.ofCode? n).map .list

/-- A drawn slider of the point pass: its band and thumb in points, its surface's position and the
deepest one, in points. -/
structure OverlaySlider where
  /-- Whose slider. -/
  kind : Overlay
  /-- The band the thumb moves in. -/
  band : PxRect
  /-- The thumb as drawn. -/
  thumb : PxRect
  /-- The surface's position in points. -/
  pos : Nat
  /-- The deepest position in points (positive). -/
  mx : Nat
deriving Inhabited

/-- The point pass's slider of a list drawn with `ListSlider`. -/
def OverlaySlider.ofList (k : ListSlider.Kind) (sl : ListSlider) : OverlaySlider :=
  { kind := .list k, band := sl.band, thumb := sl.thumb, pos := sl.pos, mx := sl.mx }

/-- The slider's model (`ListSlider`): the arithmetic of the drag and the press. -/
def OverlaySlider.model (sl : OverlaySlider) : ListSlider :=
  { band := sl.band, thumb := sl.thumb, pos := sl.pos, mx := sl.mx }

/-- The sliders the point pass drags in the frame of `s` (only while nothing is drawn over them: no
overlay over the OUTLINE section; the popups and the key reference are on top). -/
def overlaySliders (s : State) (l : Layout := layout s) : Array OverlaySlider := Id.run do
  let some p := l.px | return #[]
  let mut out : Array OverlaySlider := #[]
  -- the lists' sliders: the pick over everything, the page and the designer's list under the rest
  if let some sl := (PxPick.geo? s l).bind (·.slider?) then
    out := out.push (OverlaySlider.ofList .pick sl)
  if s.mode == .normal && s.overlay.isNone then
    let hdr := PxSide.headerFlags s l
    if let some t := PxSide.outlineThumb? s l p hdr then
      let b := PxSide.outlineBody s l p hdr
      let body := (Chrome.outlineRect s l).h - 1
      let n := s.cur.symbols.size
      let mx := (n - min n body) * VsM.rowH
      let pos := min mx (Chrome.outlineScroll s body * VsM.rowH + PxSide.outlineSub s l)
      if mx > 0 then
        out := out.push
          { kind := .outline, band := { t with y := b.y, h := b.h }, thumb := t, pos, mx }
  if let some (vm, hs) := PxHelp.frame? s l then
    if let some b := hs.get? .box then
      if let some (band, thumb) := PxHelp.slider? vm b then
        let (pos, mx) := PxHelp.offsets vm b
        out := out.push { kind := .help, band, thumb, pos, mx }
  if let some hg := PxHover.hoverGeo? s l then
    if let some (band, thumb) := PxHover.hoverSlider? hg then
      out := out.push
        { kind := .hover, band, thumb, pos := hg.off, mx := hg.flow.y - min hg.flow.y hg.view.h }
  if let (some sg, some c) := (PxHover.suggestGeo? s l, s.completion?) then
    if let some (band, thumb, pos, mx) := PxHover.suggestSlider? sg c then
      out := out.push { kind := .suggest, band, thumb, pos, mx }
  if let some sl := PxLibrary.slider? s l then out := out.push (OverlaySlider.ofList .library sl)
  if let some sl := (PxThemeEd.geo? s l).bind (PxThemeEd.slider? s) then
    out := out.push (OverlaySlider.ofList .designer sl)
  return out.filter (·.mx > 0)

/-- `s` with the surface of slider kind `k` at `pos` points (clamped to its deepest, `mx`): the
OUTLINE section's first row and the part of it, the key reference's likewise, the hover's points,
the completion list's first row and the part of it (the selection stays), the quick pick's, the
Library page's and the designer's list's first row and the part of it (what their wheels set). -/
def setOverlay (s : State) (k : Overlay) (mx pos : Nat) : State :=
  let pos := min pos mx
  match k with
  | .outline =>
    let (k, sub) := RowScroll.ofPos VsM.rowH pos
    { s with outlineScroll? := some k, outlineSub := sub }
  | .help =>
    let (t, sub) := RowScroll.ofPos PxHelp.rowH pos
    { s with helpScroll := t, helpSub := sub }
  | .hover =>
    { s with hover? := s.hover?.map fun h => { h with scroll := 0, scrollPt := pos, maxPt := mx } }
  | .suggest =>
    match s.completion?, s.pxGeom with
    | some c, some g =>
      let (scroll, scrollSub) := RowScroll.ofPos (PxHover.lineH g) pos
      { s with completion? := some { c with scroll, scrollSub } }
    | _, _ => s
  | .list .pick =>
    match s.overlay with
    | some (.quickPick q) =>
      let (scroll, scrollSub) := RowScroll.ofPos PxPick.rowH pos
      { s with overlay := some (.quickPick { q with scroll, scrollSub }) }
    | _ => s
  | .list .library =>
    let l := layout s
    match PxLibrary.area? s l with
    | some r =>
      let rs := Library.rows s.library
      let hs := PxLibrary.scrollH rs
      let (mx, mxSub) := RowScroll.maxOf hs rs.size r.h
      let (t, sub) := RowScroll.move hs mx 0 0 pos mxSub
      let sel := (Library.selected? s).getD 0
      { s with library := { s.library with top? := some (t, sel), sub } }
    | none => s
  | .list .designer =>
    let (t, sub) := RowScroll.ofPos (ThemeEditor.listRowPt s) pos
    s.setThemeEd { s.cur.themeEd with wheelTop? := some t, wheelSub := sub }

/-- The GUI shell's drag of the sliders over a popup, a page or a section (`overlaySliders`), in
points as the panes' (`press`, `dragTo`): a left press on a band grabs the thumb (or centres it on
the press first), a drag keeps the grabbed point under the pointer, the release (or the next
press) ends it; those events are taken, the others are left for the reducer. -/
def overlayEvents (s : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  ms.foldl (init := (s, #[])) fun (s, out) m =>
    let s := if m.kind == .press then { s with overlayDrag? := none } else s
    match m.pt, s.overlayDrag? with
    | some (_, y), some (code, grab) =>
      if m.kind == .release then ({ s with overlayDrag? := none }, out) else
      if m.kind != .drag then (s, out.push m) else
      match (Overlay.ofCode? code).bind fun k => (overlaySliders s).find? (·.kind == k) with
      | some sl => (setOverlay s sl.kind sl.mx (sl.model.dragPos grab y), out)
      | none => (s, out)
    | some (x, y), none =>
      if m.kind != .press || m.button != .left then (s, out.push m) else
      match (overlaySliders s).find? (·.band.contains x y) with
      | none => (s, out.push m)
      | some sl =>
        let th := sl.thumb.h
        if sl.model.onThumb y then
          ({ s with overlayDrag? := some (sl.kind.code, y - sl.thumb.y) }, out)
        else
          -- off the thumb: centred on the press, then held
          let s := setOverlay s sl.kind sl.mx (sl.model.centredPos y)
          let t := (((overlaySliders s).find? (·.kind == sl.kind)).map (·.thumb.y)).getD sl.thumb.y
          ({ s with overlayDrag? := some (sl.kind.code, min (y - min y t) (th - min th 1)) }, out)
    | none, _ => (s, out.push m)

/-- The side bar's sash: the gap between its card and the editor card. -/
def sideSash (p : PxLayout) : PxRect :=
  if p.sidebar.isEmpty then
    {} else
      ⟨p.sidebar.x + p.sidebar.w, p.sidebar.y,
        p.editor.x - min p.editor.x (p.sidebar.x + p.sidebar.w), p.sidebar.h⟩

/-- VS Code's `auto` visibility: the slider shows while the pointer is over its pane (or it is
dragged); the pane: the band's rows across the card (the editor's text, the side bar …). -/
def shown (s : State) (p : PxLayout) (sl : Slider) : Bool :=
  let dragging := s.drag == some (.scrollbar sl.pane)
  let hov := s.hoverPt.any fun (x, y) => sl.band.contains x y
  let pane : PxRect := match sl.pane with
    | .tree => p.sidebar
    | .panel => p.panel
    | _ => ⟨sl.band.x - min sl.band.x 2000, sl.band.y, 2000 + sl.band.w, sl.band.h⟩
  let near := s.hoverPt.any fun (x, y) => pane.contains x y && x + 1200 ≥ sl.band.x
  dragging || hov || near

/-- The panes whose slider is shown. -/
def shownPanes (s : State) (l : Layout := layout s) : Array Layout.ScrollPane :=
  match l.px with
  | some p => (sliders s l).filter (shown s p) |>.map (·.pane)
  | none => #[]

/-- The editor's scroll shadow while its text is scrolled down (VS Code's `.scroll-decoration`:
`scrollbar.shadow`, inset 6 points under the editor's top edge): a 1 point line in the colour
along the top of the gutter and the text, and the soft shadow under it, cut to the editor. Empty
at the top of the file and for a tab that is not text. -/
def shadowOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  if s.cur.kind != .text || (s.scrollLine == 0 && s.cur.scrollSub == 0) then return #[]
  if l.text.isEmpty then return #[]
  let (x, y) := p.cellPt p.tiles l.gutter.x l.text.y
  let (x1, _) := p.cellPt p.tiles (l.text.x + l.text.w - 1) l.text.y
  let w := x1 + p.geom.cellW / 100 - min (x1 + p.geom.cellW / 100) x
  let c := s.theme.fgOr .scrollbarShadow (.rgb 0 0 0)
  return #[.clip x y w 6, .shadow x (y - min y 6) w 6 c 0 6, .unclip, .rect x y w 1 c]

/-- VS Code's slider fade-out (`.monaco-scrollable-element > .invisible.fade
{ transition: opacity .8s linear }`). -/

def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some p := l.px | return #[]
  let mut out := shadowOps s l
  for sl in sliders s l do
    let dragging := s.drag == some (.scrollbar sl.pane)
    let hov := s.hoverPt.any fun (x, y) => sl.band.contains x y
    -- a slider that stopped being shown fades out (its alpha down to 0 in 800 ms)
    let alpha := if shown s p sl then 133 else
      match s.sliderFades.find? (·.1 == sl.pane) with
      | some (_, t0) =>
        if s.nowMs < t0 + PxIcons.sliderFadeMs then
          133 * (t0 + PxIcons.sliderFadeMs - s.nowMs) / PxIcons.sliderFadeMs else 0
      | none => 0
    if alpha == 0 then continue
    let c := ListSlider.colour s dragging hov s.theme.editor.bg
    -- `.modern-ui .scrollbar>.slider` r4 (`cornerRadius.small`)
    out := out.push
      (.rect sl.thumb.x sl.thumb.y sl.thumb.w sl.thumb.h c VsM.radiusSmall alpha)
  -- the side bar's sash while dragged or hovered
  let ss := sideSash p
  let line := s.theme.fgOr .sashHover s.theme.accent.fg
  if !ss.isEmpty &&
    (s.drag == some .sidebarBorder || s.hoverPt.any fun (x, y) => ss.contains x y) then
    out := out.push (.rect ss.x ss.y ss.w ss.h line)
  -- the panel's sash likewise
  if !p.panel.isEmpty then
    let ps :
      PxRect :=
      ⟨p.panel.x, p.editor.y + p.editor.h, p.panel.w,
        p.panel.y - min p.panel.y (p.editor.y + p.editor.h)⟩
    if s.drag == some .panelHeader || s.hoverPt.any fun (x, y) => ps.contains x y then
      out := out.push (.rect ps.x ps.y ps.w ps.h line)
  return out

/-- The cell a point on a slider's band or on the side bar's sash stands for. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (sls : Array Slider := sliders s l) :
    Option (Nat × Nat) := do
  let p ← l.px
  if (sideSash p).contains x y then return (l.sidebar.x + l.sidebar.w - 1, l.sidebar.y)
  let sl ← sls.find? (·.band.contains x y)
  -- the track row under y
  let r := sl.track
  let k := (List.range r.h).findRev? (fun k => rowY p p.tiles sl.pane l.sidebar.y r k ≤ y) |>.getD 0
  return (r.x, r.y + k)

/-- The named targets in points: `scroll:<pane>` (the thumb) and `scroll.track:<pane>` (the band)
per slider, and `sash:sidebar`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some p := l.px | return #[]
  let key : Layout.ScrollPane → String
    | .editor => "editor"
    | .editor2 => "editor2" | .tree => "tree" | .infoview => "infoview" | .panel => "panel"
  let mut out := (sliders s l).map fun sl => (s!"scroll:{key sl.pane}", sl.thumb)
  out := out ++ (sliders s l).map fun sl => (s!"scroll.track:{key sl.pane}", sl.band)
  if !(sideSash p).isEmpty then out := out.push ("sash:sidebar", sideSash p)
  return out

end Ideil.UI.PxScroll
