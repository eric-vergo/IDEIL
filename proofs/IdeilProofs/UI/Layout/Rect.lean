/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Layout.Rect

/-!
# Rectangles

These are properties of `Ideil.UI.Rect` and `Ideil.UI.PxRect`, the rectangles that each hit test
of the UI uses. A rectangle contains exactly the cells (or points) between its edges. Its left and
top edges are included, and its right and bottom edges are excluded. An empty rectangle (for
example, the rectangle of a hidden pane) contains nothing.

## Main statements

* `IdeilProofs.UI.Layout.Rect.contains_iff`: a cell is in a rectangle exactly when the cell is
  between the edges of the rectangle.
* `IdeilProofs.UI.Layout.Rect.contains_of_isEmpty`: an empty rectangle contains no cell.
* `IdeilProofs.UI.Layout.Rect.pxContains_iff`, `pxContains_of_isEmpty`: the same for rectangles in
  points.
-/

namespace IdeilProofs.UI.Layout.Rect

open Ideil.UI

/-- A cell is in a rectangle exactly when its column is in `[x, x + w)` and its row is in
`[y, y + h)`. -/
theorem contains_iff (r : Rect) (col row : Nat) :
    r.contains col row = true ↔ r.x ≤ col ∧ col < r.x + r.w ∧ r.y ≤ row ∧ row < r.y + r.h := by
  simp [Rect.contains, and_assoc]

/-- An empty rectangle contains no cell. An empty rectangle has no width or no height, as the
rectangle of a hidden pane. -/
theorem contains_of_isEmpty (r : Rect) (h : r.isEmpty = true) (col row : Nat) :
    r.contains col row = false := by
  simp only [Rect.isEmpty, Bool.or_eq_true, beq_iff_eq] at h
  simp only [Rect.contains, Bool.and_eq_false_iff, decide_eq_false_iff_not]
  omega

/-- A point is in a rectangle in points exactly when the point is between the edges of the
rectangle. The left and top edges are included, and the right and bottom edges are excluded. -/
theorem pxContains_iff (r : PxRect) (x y : Nat) :
    r.contains x y = true ↔ r.x ≤ x ∧ x < r.x + r.w ∧ r.y ≤ y ∧ y < r.y + r.h := by
  simp [PxRect.contains, and_assoc]

/-- An empty rectangle in points contains no point. -/
theorem pxContains_of_isEmpty (r : PxRect) (h : r.isEmpty = true) (x y : Nat) :
    r.contains x y = false := by
  simp only [PxRect.isEmpty, Bool.or_eq_true, beq_iff_eq] at h
  simp only [PxRect.contains, Bool.and_eq_false_iff, decide_eq_false_iff_not]
  omega

-- The statements are not vacuous: a 3 × 2 rectangle at (1, 1) holds (3, 2) and not (4, 2), and
-- a rectangle of width 0 is empty.
example : (⟨1, 1, 3, 2⟩ : Rect).contains 3 2 = true ∧ (⟨1, 1, 3, 2⟩ : Rect).contains 4 2 = false :=
  by decide
example : (⟨5, 5, 0, 9⟩ : PxRect).isEmpty = true := by decide

end IdeilProofs.UI.Layout.Rect
