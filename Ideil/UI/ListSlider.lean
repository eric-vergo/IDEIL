/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxIcons

/-!
# The overlay slider of a list in points

One model for the slider VS Code draws over a list's right edge (`AbstractScrollbar` with
`ScrollbarState`): the quick pick, the Library page and the theme designer's list use it, and the
point pass that drags the sliders over a popup, a page or a section (`PxScroll.overlayEvents`) takes
its arithmetic from it.

Everything is in points and in natural numbers. A list is described by its `content` height, the
`view` it is seen through and the scroll position `pos` (0 to `content - view`, the points scrolled
out above the view); the slider is a band `bandW` points wide at the view's right edge with a thumb
inside it:

* **thumb**: `thumbLen` is the view's share of the content, at least `minThumb` (VS Code's
  `ScrollbarState._MINIMUM_SLIDER_SIZE`) and at most the track; `thumbOff` places it at the
  position's share of the room it moves in, rounded down, so it sits at the top at 0 and exactly
  at the bottom of the band at `content - view`, and never moves against the position.
* **drag**: `dragPos` is the position whose thumb is drawn with its top where the pointer, less the
  points of the thumb it grabbed, puts it (`posAt`: the least such position, so the drawn thumb is
  exactly there whenever the content is at least as tall as the room).
* **press**: `press` on the thumb keeps the position and the grab; in the track off the thumb it is
  VS Code's default (`scrollByPage` off, `AbstractScrollbar._onPointerDown`): the position that
  centres the thumb on the press, and the point of the thumb then under the pointer, which holds it
  for a drag.

The painter (`ListSlider.ops`) draws the thumb in `scrollbarSlider.background`, `hoverBackground`
under the pointer and `activeBackground` while it is dragged, translucent as VS Code's sliders are,
while the pointer is over the list or the thumb is dragged.
-/

namespace Ideil.UI

open Ideil.Term

/-- A vertical list slider: the band the thumb moves in, the thumb as drawn, the list's position
and its deepest one (`content - view`, positive), all in points. -/
structure ListSlider where
  /-- The track: `bandW` points at the view's right edge, as high as the view. -/
  band : PxRect
  /-- The thumb as drawn, inside the band. -/
  thumb : PxRect
  /-- The list's position, in points (at most `mx`). -/
  pos : Nat
  /-- The deepest position, `content - view`. -/
  mx : Nat
deriving Inhabited, Repr, BEq

/-- The sliders of the lists that draw one of this model's; the number `State.overlayDrag?` keeps
for a dragged one is `code` (0 to 3 are `PxScroll.Overlay`'s own). -/
inductive ListSlider.Kind
  /-- The quick pick's. -/
  | pick
  /-- The Library page's. -/
  | library
  /-- The theme designer's list. -/
  | designer
deriving BEq, Repr, Inhabited

namespace ListSlider

/-- The thumb's smallest height (VS Code's `ScrollbarState._MINIMUM_SLIDER_SIZE`). -/
def minThumb : Nat := 20

/-- The band's width: a list's `verticalScrollbarSize`. -/
def bandW : Nat := 10

/-- The thumb's width, inside the band at its right edge (the lists' modern slider). -/
def thumbW : Nat := 8

/-- The number `State.overlayDrag?` keeps for a dragged slider of kind `k`. -/
def Kind.code : Kind → Nat
  | .pick => 4 | .library => 5 | .designer => 6

/-- The kind a number `Kind.code` gave. -/
def Kind.ofCode? : Nat → Option Kind
  | 4 => some .pick | 5 => some .library | 6 => some .designer | _ => none

/-- The thumb's height on a track `trackH` points high for a list `content` points tall seen
through `view` points: the view's share (rounded down), at least `minThumb`, at most the track. -/
def thumbLen (trackH content view : Nat) : Nat :=
  if content == 0 then trackH else min trackH (max minThumb (trackH * view / content))

/-- The thumb's offset from the track's top for position `pos` of at most `mx`, the thumb moving in
`room` points: the position's share of the room, rounded down. -/
def thumbOff (room mx pos : Nat) : Nat :=
  if mx == 0 then 0 else min pos mx * room / mx

/-- The least position whose thumb is drawn `t` points below the track's top (clamped to the
`room`): the inverse of `thumbOff`. -/
def posAt (room mx t : Nat) : Nat :=
  if room == 0 then 0 else min mx ((min t room * mx + room - 1) / room)

/-- The slider of a list seen through `view` (the rectangle in points that shows its rows) with
`content` points of rows at position `pos`; `none` when every row fits (`content ≤ view`) or the
view is empty. -/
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

/-- The points the thumb moves in: the band less the thumb. -/
def room (sl : ListSlider) : Nat := sl.band.h - min sl.band.h sl.thumb.h

/-- Whether height `y` is on the thumb. -/
def onThumb (sl : ListSlider) (y : Nat) : Bool := sl.thumb.y ≤ y && y < sl.thumb.y + sl.thumb.h

/-- The position whose thumb is drawn with its top `grab` points above the pointer at height `y`
(clamped to the band). -/
def dragPos (sl : ListSlider) (grab y : Nat) : Nat :=
  let top := y - min y grab
  posAt sl.room sl.mx (top - min top sl.band.y)

/-- The position that centres the thumb on a press at height `y` of the band. -/
def centredPos (sl : ListSlider) (y : Nat) : Nat := sl.dragPos (sl.thumb.h / 2) y

/-- A left press at height `y` of the band: the position afterwards and the points below the
thumb's top that the pointer holds. On the thumb the position stays and the grab is the point hit;
off it the thumb is centred on the press (`centredPos`) and the grab is the point of the thumb now
under the pointer (the least thumb point when the clamp left it above it). -/
def press (sl : ListSlider) (y : Nat) : Nat × Nat :=
  if sl.onThumb y then (sl.pos, y - sl.thumb.y) else
  let p := sl.centredPos y
  let t := sl.band.y + thumbOff sl.room sl.mx p
  (p, min (y - min y t) (sl.thumb.h - min sl.thumb.h 1))

/-- The slider's colour: `scrollbarSlider.activeBackground` while dragged,
`hoverBackground` while the pointer is over `hover`, `background` otherwise, brought back from the
colour VS Code's translucent slider has over `bg` (`PxIcons.sliderUnblend`) to the raw colour the
painter draws at `PxIcons.sliderAlpha`. -/
def colour (s : State) (dragging hover : Bool) (bg : Color) : Color :=
  let c := if dragging then s.theme.bgOr .scrollbarSliderActiveBg s.theme.dim.fg
    else if hover then s.theme.bgOr .scrollbarSliderHoverBg s.theme.dim.fg
    else s.theme.bgOr .scrollbarSliderBg s.theme.dim.fg
  PxIcons.sliderUnblend c bg

/-- Whether slider `k` is being dragged (`State.overlayDrag?`). -/
def dragging (s : State) (k : Kind) : Bool := s.overlayDrag?.any (·.1 == k.code)

/-- Whether the slider is shown: while the pointer is over the list (`surface`) or the band, or the
thumb is dragged (VS Code's `auto` visibility). -/
def shown (s : State) (sl : ListSlider) (k : Kind) (surface : PxRect) : Bool :=
  dragging s k || s.hoverPt.any fun (x, y) => surface.contains x y || sl.band.contains x y

/-- The slider of kind `k` over `bg`: its thumb, translucent, while it is `shown` over `surface`;
nothing otherwise. -/
def ops (s : State) (sl : ListSlider) (k : Kind) (surface : PxRect) (bg : Color) :
    Array ChromeOp :=
  if !shown s sl k surface then #[] else
  let hov := s.hoverPt.any fun (x, y) => sl.band.contains x y
  #[.rect sl.thumb.x sl.thumb.y sl.thumb.w sl.thumb.h (colour s (dragging s k) hov bg)
      VsM.radiusSmall PxIcons.sliderAlpha]

end ListSlider

end Ideil.UI
