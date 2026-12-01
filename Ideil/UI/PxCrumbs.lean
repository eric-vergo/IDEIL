/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.IconGap
import Ideil.UI.PxIcons

/-!
# The breadcrumbs in pixels

The breadcrumbs bar of VS Code (`BreadcrumbsControl.HEIGHT` 22, see `docs/design/chrome.md`,
"Breadcrumbs"). From 20 points in, the bar shows the segments of `Chrome.breadcrumbLayout`:

* the text is 13 points, in `breadcrumb.foreground` (the hovered segment in
  `breadcrumb.focusForeground`);
* the file has its icon, and symbols have their kind icons;
* a `chevron-right` (16) is between two segments.

A point on a segment stands for the first cell of the segment (`cellAt?`). Thus the cell rules
apply: quick open in a folder, the file menu and the outline pick.
-/

namespace Ideil.UI.PxCrumbs

open Ideil.Term

/-- The breadcrumb text size (points). -/
def font : Nat := 13
/-- The codicon between two segments (`chevron-right`). -/
def cpSep : Nat := Codicon.cp "chevron-right"
/-- The codicon of a symbol segment (`symbol-method`). -/
def cpSymbol : Nat := Codicon.cp "symbol-method"

/-- A placed segment: its cell range in the row, its text and icon, its point range. -/
structure Seg where
  /-- The first cell column of the segment in the row. -/
  a : Nat
  /-- The cell column after the last cell of the segment. -/
  b : Nat
  /-- What the segment names: the file, a directory or a symbol. -/
  crumb : Chrome.Crumb
  /-- The name of the segment. -/
  text : String
  /-- The codicon of the segment and its color, or `none` for a directory. -/
  icon : Option (Nat × Color)
  /-- The left edge of the segment in points (its icon, if any, comes first). -/
  x : Nat
  /-- The width of the segment in points, with the lead of the icon. -/
  w : Nat
deriving Inhabited

/-- The bar of one group: its state, cells, rectangle and segments. -/
structure Bar where
  /-- The state of the file and symbols that the bar shows. -/
  st : State
  /-- The row of the bar in cells. -/
  cells : Rect
  /-- The box of the bar in points. -/
  rect : PxRect
  /-- The placed segments, left to right. -/
  segs : Array Seg
deriving Inhabited

/-- The names of the segments (`Chrome.breadcrumbParts`), laid out from `x0`: the icon 16 + 3, the
text, and a 16 point separator between segments. -/
def place (st : State) (x0 : Nat) : Array Seg := Id.run do
  let m := st.uiMetrics
  let (_, cells) := Chrome.breadcrumbLayout st
  let parts := Chrome.breadcrumbParts st
  let mut out := #[]
  let mut x := x0
  for i in [0:parts.size] do
    let (name, c) := parts[i]!
    let (a, b, _) := cells.getD i (0, 0, c)
    let icon : Option (Nat × Color) := match c with
      | .file => some (PxIcons.ofName name)
      | .symbol _ => some (cpSymbol, PxIcons.purple)
      | .dir _ => none
    if i > 0 then x := x + 16
    -- `IconGap`'s gaps (the file icon 16 + 6, a symbol's 1 + 16 + 6)
    let site := match c with | .symbol _ => IconGap.Site.symbolCrumb | _ => .label
    let w := (if icon.isSome && m.icons then IconGap.lead m site else 0) + m.widthPt font 400 name
    out := out.push { a, b, crumb := c, text := name, icon, x, w }
    x := x + w
  return out

/-- The breadcrumb bars of the layout, one for each group (the second only in a split). Empty
without pixel geometry. -/
def bars (s : State) (l : Layout := layout s) : Array Bar := Id.run do
  let some p := l.px | return #[]
  let one (st : State) (r : Rect) : Option Bar :=
    if r.isEmpty then none else
    let (y, h) := p.rowBand r.y
    let rect : PxRect := ⟨p.colX r.x, y, p.spanW r.x r.w, h⟩
    some { st, cells := r, rect, segs := place st (rect.x + 20) }
  let mut out := #[]
  if let some b := one s l.breadcrumbs then out := out.push b
  if !l.splitBorder.isEmpty then
    let s2 := s.inactiveLook
    if let some b := one s2 (layout s2).breadcrumbs then out := out.push b
  return out

/-- The painter of the breadcrumb bars, in points. For each bar, it draws the background, the icons
and text of its segments (the hovered segment in the focus color) and the separators. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  let th := s.theme
  let fg := th.breadcrumbFg.fg
  let fgF := s.theme.fgOr .breadcrumbFocusFg th.editor.fg
  let mut out := #[]
  for b in bars s l do
    let r := b.rect
    out := out.push
      (.rect r.x r.y r.w r.h
        (match (s.theme.get .breadcrumbBg).bg with | .default => th.editor.bg | c => c))
    out := out.push (.clip r.x r.y r.w r.h)
    let ty := r.y + (r.h - min r.h (m.lineBox font)) / 2
    let iy := r.y + (r.h - min r.h 16) / 2
    for i in [0:b.segs.size] do
      let g := b.segs[i]!
      if i > 0 && m.icons then out := out.push (.icon cpSep (g.x - 16) iy 16 fg)
      let hov := s.hoverPt.any fun (x, y) => r.contains x y && g.x ≤ x && x < g.x + g.w
      let c := if hov then fgF else fg
      let mut x := g.x
      if let some (cp, ic) := g.icon then
        if m.icons then
          let site := match g.crumb with | .symbol _ => IconGap.Site.symbolCrumb | _ => .label
          let fi := match g.crumb with | .file => FileIcon.ofName g.text | _ => none
          out := out.push (PxIcons.iconOp s fi cp ic (x + IconGap.before site) iy)
          x := IconGap.labelX m site x
      out := out.push (.text x ty g.text font c)
    out := out.push .unclip
  return out

/-- The cell that a point on a bar stands for: the first cell of the segment. Between segments,
there is no cell. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (bs : Array Bar := bars s l) :
    Option (Nat × Nat) := do
  let b ← bs.find? (·.rect.contains x y)
  match b.segs.find? fun g => g.x ≤ x && x < g.x + g.w with
  | some g => return (b.cells.x + g.a, b.cells.y)
  | none => return (s.cols, s.rows)

/-- The named targets: `crumb:<i>` (0-based). The targets of the other group are `crumb:2:<i>`. -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let bs := bars s l
  let mut out := #[]
  for k in [0:bs.size] do
    let b := bs[k]!
    for i in [0:b.segs.size] do
      let g := b.segs[i]!
      out := out.push
        (s!"crumb:{if k == 0 then "" else "2:"}{i}", (⟨g.x, b.rect.y, g.w, b.rect.h⟩ : PxRect))
  return out

end Ideil.UI.PxCrumbs
