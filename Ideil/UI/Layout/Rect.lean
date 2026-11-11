/-!
# Rectangles

The two rectangle types of the UI: `Rect` in cells of the reducer's grid (the terminal's screen, the
GUI's canvas) and `PxRect` in window points (the GUI's pixel chrome). No imports: the view-model types
(`Ideil/UI/VM/Types.lean`) and both layouts build on them.
-/

namespace Ideil.UI

structure Rect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited

def Rect.isEmpty (r : Rect) : Bool := r.w == 0 || r.h == 0
def Rect.contains (r : Rect) (col row : Nat) : Bool :=
  r.x ≤ col && col < r.x + r.w && r.y ≤ row && row < r.y + r.h

/-- A rectangle in window points (top-left origin). -/
structure PxRect where
  x : Nat := 0
  y : Nat := 0
  w : Nat := 0
  h : Nat := 0
deriving Repr, BEq, Inhabited

def PxRect.isEmpty (r : PxRect) : Bool := r.w == 0 || r.h == 0
def PxRect.contains (r : PxRect) (x y : Nat) : Bool := r.x ≤ x && x < r.x + r.w && r.y ≤ y && y < r.y + r.h
/-- The centre of a rectangle. -/
def PxRect.centre (r : PxRect) : Nat × Nat := (r.x + r.w / 2, r.y + r.h / 2)

end Ideil.UI
