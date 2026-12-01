/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Rectangles

The two rectangle types of the UI:

* `Rect`, in cells of the grid of the reducer (the screen of the terminal, the canvas of the GUI);
* `PxRect`, in window points (the pixel chrome of the GUI).

The module has no imports. The view-model types (`Ideil/UI/VM/Types.lean`) and the two layouts build
on these types.
-/

namespace Ideil.UI

/-- A rectangle in cells (top-left origin, 0-based column and row). -/
structure Rect where
  /-- The left column. -/
  x : Nat := 0
  /-- The top row. -/
  y : Nat := 0
  /-- The width in cells. -/
  w : Nat := 0
  /-- The height in rows. -/
  h : Nat := 0
deriving Repr, BEq, Inhabited

/-- True if the rectangle has no cell (the rectangle of a hidden pane). -/
def Rect.isEmpty (r : Rect) : Bool := r.w == 0 || r.h == 0
/-- True if cell `(col, row)` is in the rectangle. -/
def Rect.contains (r : Rect) (col row : Nat) : Bool :=
  r.x ≤ col && col < r.x + r.w && r.y ≤ row && row < r.y + r.h

/-- A rectangle in window points (top-left origin). -/
structure PxRect where
  /-- The left edge, in points. -/
  x : Nat := 0
  /-- The top edge, in points. -/
  y : Nat := 0
  /-- The width, in points. -/
  w : Nat := 0
  /-- The height, in points. -/
  h : Nat := 0
deriving Repr, BEq, Inhabited

/-- True if the rectangle has no area. -/
def PxRect.isEmpty (r : PxRect) : Bool := r.w == 0 || r.h == 0
/-- True if point `(x, y)` is in the rectangle. -/
def PxRect.contains (r : PxRect) (x y : Nat) : Bool := r.x ≤ x && x < r.x + r.w && r.y ≤ y &&
  y < r.y + r.h
/-- The center of a rectangle. -/
def PxRect.centre (r : PxRect) : Nat × Nat := (r.x + r.w / 2, r.y + r.h / 2)

end Ideil.UI
