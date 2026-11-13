/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxSide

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

/-- A slider's thumb offset in points from its track's top, for the panes that scroll by points
(the editor groups, the infoview, the tree): the scroll position (its rows of `unit` hundredths of
a point and the part of a row, `sub`) over the largest, times the room the thumb moves in (the
track's `trackH` less the thumb's `thumbH`); `none` for the other panes. -/
def thumbY (s : State) (l : Layout) (pane : Layout.ScrollPane) (trackH thumbH : Nat) :
    Option Nat := do
  let p ← l.px
  let (sub, unit) ← match pane with
    | .editor => if s.pixelScroll then some (s.cur.subShown, p.geom.cellH) else none
    | .editor2 => (s.otherCur?.filter (·.scrollsByPt)).map fun d => (d.subShown, p.geom.cellH)
    | .infoview => some (s.cur.info.subShown, p.geom.cellH)
    | .tree => some (PxSide.treeSub s * 100, VsM.rowH * 100)
    | .panel => none
  let i ← s.scrollInfo pane
  if i.total ≤ i.visible then none
  let unit := max unit 1
  let mx := (i.total - i.visible) * unit
  let pos := min mx (i.top * unit + sub)
  return pos * (trackH - min trackH thumbH) / mx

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
    -- a pane that scrolls by points: the thumb at its exact share of the position (rows and the
    -- part of a row, `thumbY`), as VS Code's slider follows the pixel scroll position
    let th := t1 - min t1 t0
    let t0 := (thumbY s l pane (y1 - min y1 y0) th).map (y0 + ·) |>.getD t0
    out := out.push { pane, track := r, band := ⟨right - min right w, y0, w, y1 - min y1 y0⟩,
                      thumb := ⟨right - min right w, t0, w, th⟩ }
  return out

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
    let c := if dragging then s.theme.bgOr .scrollbarSliderActiveBg s.theme.dim.fg
      else if hov then
        s.theme.bgOr .scrollbarSliderHoverBg s.theme.dim.fg else
          s.theme.bgOr .scrollbarSliderBg s.theme.dim.fg
    -- `.modern-ui .scrollbar>.slider` r4 (`cornerRadius.small`)
    out := out.push
      (.rect sl.thumb.x sl.thumb.y sl.thumb.w sl.thumb.h (PxIcons.sliderUnblend c s.theme.editor.bg)
        VsM.radiusSmall alpha)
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
