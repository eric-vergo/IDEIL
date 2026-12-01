/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.PxIcons
import Ideil.UI.ListSlider
import Ideil.UI.VM.Types

/-!
# The Library tab in pixels

The Library page (`Ideil.UI.Library`), drawn as VS Code draws its extension list:

* a 20 point heading with a dim subtitle, and 15 point group headings;
* for each item, a block. Its first row has the title (13 points) and the buttons of the item. These
  are the 22 point buttons of VS Code: the first one has the primary `button` colors, and the others
  are secondary.
* then the authors, the license and source, and the state, in 12 point dim rows.

The selection of the keyboard is the block of the item on `list.hoverBackground`, with the focus
border. Its focused button has an outline.

The page is drawn over the cell page (`Library.draw` stays for the rules of the terminal and of the
cells). Each drawn row stands for its cell row (`cellAt?`), and each button for its cells
(`Library.buttonCells`). Thus a press, the hand pointer and the keys keep the cell rules
(`State.libraryMouse`). The buttons are named targets: `library:<id>:<label>` (`library:mil:Get`).
-/

namespace Ideil.UI.PxLibrary

open Ideil.Term

/-- The height of a drawn row of kind `r` (points). -/
def rowH : Library.Row → Nat
  | .title => 30
  | .note _ => 18
  | .blank => 10
  | .header _ => 30
  | .item _ => Library.rowPt + 4
  | .detail _ _ => 18

/-- A drawn row: its index in `Library.rows`, its box, the row. -/
structure Placed where
  /-- The index of the row in `Library.rows`. -/
  j : Nat
  /-- The box of the row in points. -/
  box : PxRect
  /-- The row. -/
  row : Library.Row

/-- The rectangle of the page (the gutter and text of the editor) in points, or `none` when it is
not shown. -/
def area? (s : State) (l : Layout := layout s) : Option PxRect := do
  if s.cur.kind != .library || s.overlay.isSome then none
  let p ← l.px
  let a := Library.area l
  if a.w == 0 || a.h == 0 then none
  let (x, y) := p.cellPt p.tiles a.x a.y
  let right := p.editor.x + p.editor.w - min (p.editor.x + p.editor.w) 1
  let bot := p.editor.y + p.editor.h - min (p.editor.y + p.editor.h) 1
  return ⟨x, y, right - min right x, bot - min bot y⟩

/-- The heights over which the page scrolls, for row `j` from 0. Each height is `rowH`, and the
first row has the 20 point top margin of the page above it. The page scrolls as one, as the Welcome
page does. -/
def scrollH (rs : Array Library.Row) (j : Nat) : Nat :=
  rowH (rs.getD j .blank) + (if j == 0 then 20 else 0)

/-- The slider of the page (`ListSlider`), when its rows are taller than the page. The value is
`none` when the page fits.

* The content is the heights of the rows (`scrollH`).
* The position is the heights of the rows above the first shown row, and the points of that row
  scrolled out (`Library.top`, `Library.subShown`). -/
def slider? (s : State) (l : Layout := layout s) : Option ListSlider := do
  let r ← area? s l
  let rs := Library.rows s.library
  let t0 := Library.top s (Library.area l).h
  let mut content := 0
  let mut above := 0
  for j in [0:rs.size] do
    let h := max (scrollH rs j) 1
    if j < t0 then above := above + h
    content := content + h
  ListSlider.of? r content (above + Library.subShown s (Library.area l).h)

/-- The rows from the first shown row of the cell page, inside the height of the cell page. Thus
each drawn row has its cell row.

* The rows are placed when their top is on the page. The last row can be shown in part.
* The first row moves up by the points that the page is scrolled by (`Library.subShown`).
* Rows that are fully above the page are left out.

The page scrolls as one, as the Welcome page does. The 20 point top margin is above the first row
only, and moves up with it. -/
def placed (s : State) (r : PxRect) (l : Layout := layout s) : Array Placed := Id.run do
  let rs := Library.rows s.library
  let h := (Library.area l).h
  let t0 := Library.top s h
  let sub := Library.subShown s h
  let x := r.x + 28
  let w := min 760 (r.w - min r.w 56)
  let mut y : Int := Int.ofNat (r.y + (if t0 == 0 then 20 else 0)) - sub
  let mut out := #[]
  for j in [t0:min rs.size (t0 + h)] do
    let row := rs[j]!
    let rh := rowH row
    if y ≥ Int.ofNat (r.y + r.h) then break
    if y + Int.ofNat rh > Int.ofNat r.y then
      out := out.push { j, box := ⟨x, y.toNat, w, rh⟩, row }
    y := y + Int.ofNat rh
  return out

/-- The buttons of item `it` on the box `b` of its title row. Each has its action and its box, from
right to left from the right edge of the box, 22 points high and 6 apart. -/
def buttons (s : State) (it : LibraryItem) (b : PxRect) : Array (Library.Action × PxRect) :=
  Id.run do
  let m := s.uiMetrics
  let acts := Library.actions s.library it
  let ws := acts.map fun a => m.widthPt 12 400 (a.label it.kind) + 20
  let total := ws.foldl (· + ·) 0 + 6 * (acts.size - min acts.size 1)
  let mut x := b.x + b.w - min (b.x + b.w) total
  let y := b.y + (b.h - min b.h 22) / 2
  let mut out := #[]
  for h : k in [0:acts.size] do
    let bw := ws.getD k 0
    out := out.push (acts[k], ⟨x, y, bw, 22⟩)
    x := x + bw + 6
  return out

/-- The painter of the Library page, in points. Empty when the page is not shown. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some r := area? s l | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let fg := th.editor.fg
  let dim := th.dim.fg
  let v := s.library
  let sel := Library.selected? s
  let fb := Library.focusedBtn s
  let mut out : Array ChromeOp := #[.rect r.x r.y r.w r.h th.editor.bg]
  let ps := placed s r l
  -- the page scrolls as one: the rows pass under its top edge and are cut at its bottom
  out := out.push (.clip r.x r.y r.w r.h)
  -- the selected item's block: its title row and its rows under it
  if let some i := sel then
    let blk := ps.filter fun pl => pl.row.item? == some i
    if let (some a, some z) := (blk[0]?, blk.back?) then
      let y1 := z.box.y + z.box.h
      out := out.push (.rect (a.box.x - min a.box.x 10) a.box.y (a.box.w + 20) (y1 - a.box.y)
        (s.theme.bgOr .listHover th.tabActiveBg) VsM.radiusSmall)
      out := out.push (.stroke (a.box.x - min a.box.x 10) a.box.y (a.box.w + 20) (y1 - a.box.y)
        (s.theme.fgOr .focusBorder th.accent.fg) 1 VsM.radiusSmall)
  for pl in ps do
    let b := pl.box
    let ty (size : Nat) := b.y + (b.h - min b.h (m.lineBox size)) / 2
    match pl.row with
    | .title => out := out.push (.text b.x (ty 20) Library.heading 20 fg)
    | .note t => out := out.push (.text b.x (ty 13) (m.ellipsize 13 400 t b.w) 13 dim)
    | .blank => pure ()
    | .header t =>
      out := out.push (.text b.x (b.y + (b.h - min b.h (m.lineBox 15)) / 2 + 3) t 15 fg)
    | .item i =>
      let some it := v.scan.items[i]? | continue
      let bs := buttons s it b
      let room := match bs[0]? with | some (_, bx) => bx.x - min bx.x (b.x + 12) | none => b.w
      out := out.push (.text b.x (ty 13) (m.ellipsize 13 600 it.title room) 13 fg)
      for h : k in [0:bs.size] do
        let (a, bx) := bs[k]
        let primary := k == 0
        let hov := s.hoverPt.any fun (x, y) => bx.contains x y
        let bg := if primary then s.theme.bgOr .button th.accent.fg
          else s.theme.bgOr .buttonSecondary th.tabActiveBg
        let bg := if hov then s.theme.bgOr .buttonHoverBg bg else bg
        let tfg := if primary then
            ThemePalette.controlText th .button (s.theme.bgOr .button th.accent.fg)
          else s.theme.fgOr .buttonSecondary fg
        out := out.push (.rect bx.x bx.y bx.w bx.h bg 2)
        if sel == some i && k == fb then
          out := out.push (.stroke (bx.x - min bx.x 2) (bx.y - min bx.y 2) (bx.w + 4) (bx.h + 4)
            (s.theme.fgOr .focusBorder th.accent.fg) 1 4)
        let lbl := a.label it.kind
        out := out.push (.text (bx.x + (bx.w - min bx.w (m.widthPt 12 400 lbl)) / 2)
          (bx.y + (bx.h - min bx.h (m.lineBox 12)) / 2) lbl 12 tfg)
    | .detail _ t => out := out.push (.text b.x (ty 12) (m.ellipsize 12 400 t b.w) 12 dim)
  out := out.push .unclip
  -- the page's slider over its right edge, while the pointer is over the page
  if let some sl := slider? s l then out := out ++ ListSlider.ops s sl .library r th.editor.bg
  return out

/-- The cell that a point on the page stands for:

* over a button, the cell of the button;
* over the block of an item, the cell of the row of the item;
* in other places on the page, no cell.

The value `none` means that this is not the Library page. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (r? : Option PxRect := area? s l) :
    Option (Nat × Nat) := do
  let r ← r?
  if !r.contains x y then none
  let a := Library.area l
  let t0 := Library.top s a.h
  let (x0, _) := Library.cols a
  match (placed s r l).find? fun pl => pl.box.y ≤ y && y < pl.box.y + pl.box.h with
  | some pl =>
    let row := a.y + (pl.j - t0)
    match pl.row with
    | .item i =>
      let some it := s.library.scan.items[i]? | return (s.cols, s.rows)
      let cs := Library.buttonCells s.library it a
      match (buttons s it pl.box).findIdx? (·.2.contains x y) with
      | some k => return ((cs[k]?.map fun (_, cx, _) => cx + 1).getD (x0 + 1), row)
      | none => return (x0 + 1, row)
    | .detail _ _ => return (x0 + 3, row)
    | _ => return (s.cols, s.rows)
  | none => return (s.cols, s.rows)

/-- The named targets in points: each shown button, `library:<id>:<label>`. When the page scrolls,
also `library.slider` (the thumb) and `library.slider.track` (the band). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let some r := area? s l | return #[]
  let mut out := #[]
  for pl in placed s r l do
    if let .item i := pl.row then
      if let some it := s.library.scan.items[i]? then
        for (a, bx) in buttons s it pl.box do
          out := out.push (s!"library:{it.id}:{(a.label it.kind).replace " " "_"}", bx)
  if let some sl := slider? s l then
    out := out ++ #[("library.slider", sl.thumb), ("library.slider.track", sl.band)]
  return out

end Ideil.UI.PxLibrary
