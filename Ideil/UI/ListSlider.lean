/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxIcons

/-!
# The overlay slider of a list in points

One model for the slider that VS Code draws over the right edge of a list (`AbstractScrollbar`
with `ScrollbarState`). The quick pick, the Library page and the list of the theme designer use
it. The point pass that drags the sliders over a popup, a page or a section
(`PxScroll.overlayEvents`) takes its arithmetic from it.

All values are in points and in natural numbers. A list has its `content` height, the `view` through
which it is seen, and the scroll position `pos`. The position goes from 0 to `content - view`, and
it is the points scrolled out above the view. The slider is a band `bandW` points wide at the right
edge of the view, with a thumb in it:

* **thumb**: `thumbLen` is the share of the view in the content, at least `minThumb` (the
  `ScrollbarState._MINIMUM_SLIDER_SIZE` of VS Code) and at most the track. `thumbOff` puts it at
  the share of the position in the space in which it moves, rounded down. Thus it is at the top at
  0 and exactly at the bottom of the band at `content - view`, and never moves against the
  position.
* **drag**: `dragPos` is the position whose thumb top is drawn at the pointer minus the points of
  the thumb that it grabbed. `posAt` gives the least such position. Thus the drawn thumb is exactly
  there each time that the content is at least as tall as the space.
* **press**: `press` on the thumb keeps the position and the grab. In the track off the thumb, it
  does the default of VS Code (`scrollByPage` off, `AbstractScrollbar._onPointerDown`). It gives the
  position that centers the thumb on the press. It also gives the point of the thumb that is then
  under the pointer, which holds the thumb for a drag.

The painter (`ListSlider.ops`) draws the thumb while the pointer is over the list or the thumb is
dragged. The color is `scrollbarSlider.background`, `hoverBackground` under the pointer, and
`activeBackground` during a drag. It is translucent, as the sliders of VS Code are.
-/

namespace Ideil.UI

open Ideil.Term

/-- A vertical list slider. All its values are in points:

* the band in which the thumb moves;
* the thumb as drawn;
* the position of the list;
* its deepest position (`content - view`, positive). -/
structure ListSlider where
  /-- The track: `bandW` points at the right edge of the view, as high as the view. -/
  band : PxRect
  /-- The thumb as drawn, in the band. -/
  thumb : PxRect
  /-- The position of the list, in points (at most `mx`). -/
  pos : Nat
  /-- The deepest position, `content - view`. -/
  mx : Nat
deriving Inhabited, Repr, BEq

/-- The sliders of the lists that draw a slider of this model. `code` is the number that
`State.overlayDrag?` keeps for a dragged one (0 to 3 are those of `PxScroll.Overlay`). -/
inductive ListSlider.Kind
  /-- The slider of the quick pick. -/
  | pick
  /-- The slider of the Library page. -/
  | library
  /-- The list of the theme designer. -/
  | designer
deriving BEq, Repr, Inhabited

namespace ListSlider

/-- The smallest height of the thumb (the `ScrollbarState._MINIMUM_SLIDER_SIZE` of VS Code). -/
def minThumb : Nat := 20

/-- The width of the band: the `verticalScrollbarSize` of a list. -/
def bandW : Nat := 10

/-- The width of the thumb, in the band at its right edge (the modern slider of the lists). -/
def thumbW : Nat := 8

/-- The number that `State.overlayDrag?` keeps for a dragged slider of kind `k`. -/
def Kind.code : Kind → Nat
  | .pick => 4 | .library => 5 | .designer => 6

/-- The kind that a number from `Kind.code` gives. -/
def Kind.ofCode? : Nat → Option Kind
  | 4 => some .pick | 5 => some .library | 6 => some .designer | _ => none

/-- The height of the thumb on a track `trackH` points high, for a list `content` points tall seen
through `view` points. It is the share of the view (rounded down), at least `minThumb`, and at most
the track. -/
def thumbLen (trackH content view : Nat) : Nat :=
  if content == 0 then trackH else min trackH (max minThumb (trackH * view / content))

/-- The offset of the thumb from the top of the track for position `pos` of at most `mx`, when the
thumb moves in `room` points. It is the share of the position in the space, rounded down. -/
def thumbOff (room mx pos : Nat) : Nat :=
  if mx == 0 then 0 else min pos mx * room / mx

/-- The least position whose thumb is drawn `t` points below the top of the track (clamped to the
`room`). It is the inverse of `thumbOff`. -/
def posAt (room mx t : Nat) : Nat :=
  if room == 0 then 0 else min mx ((min t room * mx + room - 1) / room)

/-- The slider of a list seen through `view` (the rectangle in points that shows its rows), with
`content` points of rows at position `pos`. It is `none` when each row fits (`content ≤ view`) or
the view is empty. -/
def of? (view : PxRect) (content pos : Nat) : Option ListSlider :=
  if view.h == 0 || view.w == 0 || content ≤ view.h then none else
  let w := min view.w bandW
  let mx := content - view.h
  let band : PxRect := ⟨view.x + view.w - w, view.y, w, view.h⟩
  let th := thumbLen view.h content view.h
  let tw := min w thumbW
  let pos := min pos mx
  some { band, pos, mx,
         thumb := ⟨band.x + w - tw, band.y + thumbOff (view.h - th) mx pos, tw, th⟩ }

/-- The points in which the thumb moves: the band minus the thumb. -/
def room (sl : ListSlider) : Nat := sl.band.h - min sl.band.h sl.thumb.h

/-- True if height `y` is on the thumb. -/
def onThumb (sl : ListSlider) (y : Nat) : Bool := sl.thumb.y ≤ y && y < sl.thumb.y + sl.thumb.h

/-- The position whose thumb is drawn with its top `grab` points above the pointer at height `y`
(clamped to the band). -/
def dragPos (sl : ListSlider) (grab y : Nat) : Nat :=
  let top := y - min y grab
  posAt sl.room sl.mx (top - min top sl.band.y)

/-- The position that centers the thumb on a press at height `y` of the band. -/
def centredPos (sl : ListSlider) (y : Nat) : Nat := sl.dragPos (sl.thumb.h / 2) y

/-- A left press at height `y` of the band. It gives the position after the press, and the points
below the top of the thumb that the pointer holds. On the thumb, the position stays, and the grab
is the point hit. Off the thumb, the thumb is centered on the press (`centredPos`). The grab is
then the point of the thumb now under the pointer (the least thumb point when the clamp left the
thumb above it). -/
def press (sl : ListSlider) (y : Nat) : Nat × Nat :=
  if sl.onThumb y then (sl.pos, y - sl.thumb.y) else
  let p := sl.centredPos y
  let t := sl.band.y + thumbOff sl.room sl.mx p
  (p, min (y - min y t) (sl.thumb.h - min sl.thumb.h 1))

/-- The color of the slider. It is `scrollbarSlider.activeBackground` during a drag,
`hoverBackground` while the pointer is over `hover`, and `background` in other cases. IDEiL brings
it back from the color that the translucent slider of VS Code has over `bg`
(`PxIcons.sliderUnblend`). The result is the raw color that the painter draws at
`PxIcons.sliderAlpha`. -/
def colour (s : State) (dragging hover : Bool) (bg : Color) : Color :=
  let c := if dragging then s.theme.bgOr .scrollbarSliderActiveBg s.theme.dim.fg
    else if hover then s.theme.bgOr .scrollbarSliderHoverBg s.theme.dim.fg
    else s.theme.bgOr .scrollbarSliderBg s.theme.dim.fg
  PxIcons.sliderUnblend c bg

/-- True if slider `k` is in a drag (`State.overlayDrag?`). -/
def dragging (s : State) (k : Kind) : Bool := s.overlayDrag?.any (·.1 == k.code)

/-- True if the slider is shown. This is true while the pointer is over the list (`surface`) or the
band. It is also true during a drag of the thumb (the `auto` visibility of VS Code). -/
def shown (s : State) (sl : ListSlider) (k : Kind) (surface : PxRect) : Bool :=
  dragging s k || s.hoverPt.any fun (x, y) => surface.contains x y || sl.band.contains x y

/-- The slider of kind `k` over `bg`: its thumb, translucent, while it is `shown` over `surface`.
Else nothing. -/
def ops (s : State) (sl : ListSlider) (k : Kind) (surface : PxRect) (bg : Color) :
    Array ChromeOp :=
  if !shown s sl k surface then #[] else
  let hov := s.hoverPt.any fun (x, y) => sl.band.contains x y
  #[.rect sl.thumb.x sl.thumb.y sl.thumb.w sl.thumb.h (colour s (dragging s k) hov bg)
      VsM.radiusSmall PxIcons.sliderAlpha]

end ListSlider

end Ideil.UI
