/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Scroll positions by points over rows

VS Code's lists, trees, hovers and panes keep one integer scroll position in pixels: the wheel and
the trackpad move it by their distance, the first row drawn is the one under the position, and the
rows are drawn moved up by the rest. IDEiL's pixel surfaces keep that position as the first row
shown (`top`, the index the cell rules already use) and the points of it scrolled out above the
surface's top (`sub`, below that row's height), so every key, reveal and press rule that reads the
first row is unchanged, and only the GUI's wheel sets `sub`.

The rows may differ in height (the Explorer's folder header is 28 points, its rows 22); `move`
walks them, one row at a time, so `sub` always stays below the height of the row it is in. The
position is kept between the top and the first row of the last page (`mx`, at sub 0), as the cell
rules keep `top`, so the surface at rest shows whole rows exactly as before.

The surfaces draw row `k` (from 0, the first shown) at `rowY`, clip their rows to the surface's
whole rows, and show the row after the last whole row in part while `sub > 0`; a point stands for
the drawn row under it (`rowAt`).

## Main definitions

* `RowScroll.down`, `RowScroll.up`, `RowScroll.move`: the position moved by points.
* `RowScroll.pos`, `RowScroll.ofPos`: rows of one height and the points within.
* `RowScroll.rowY`, `RowScroll.rowAt`: where a drawn row is, and the drawn row under a point.

## References

* `docs/decisions/WP7-FE13-pane-scroll.md`: the surfaces that scroll by points and the choices.
* `docs/decisions/WP7-FE12-pixel-scroll.md`: the editor's position (`State.scrollPos`), the model.
-/

namespace Ideil.UI.RowScroll

/-- `(top, sub)` moved down by `d` points over rows of heights `hs` (a height of 0 counts as 1),
stopping at row `mx` (its top). `fuel` bounds the rows passed (`move` gives enough). -/
def down (hs : Nat → Nat) (mx : Nat) : (fuel top sub d : Nat) → Nat × Nat
  | 0, top, sub, _ => if top ≥ mx then (mx, 0) else (top, sub)
  | fuel + 1, top, sub, d =>
    if top ≥ mx then (mx, 0) else
    let h := max (hs top) 1
    if sub + d < h then (top, sub + d) else down hs mx fuel (top + 1) 0 (sub + d - h)

/-- `(top, sub)` moved up by `d` points over rows of heights `hs`, stopping at the top (0, 0).
`fuel` bounds the rows passed (`move` gives enough). -/
def up (hs : Nat → Nat) : (fuel top sub d : Nat) → Nat × Nat
  | 0, top, sub, _ => (top, sub)
  | fuel + 1, top, sub, d =>
    if d ≤ sub then (top, sub - d) else
    if top == 0 then (0, 0) else up hs fuel (top - 1) (max (hs (top - 1)) 1) (d - sub)

/-- `(top, sub)` moved by `d` points (+ down) over rows of heights `hs`, kept between `(0, 0)` and
`(mx, 0)`. -/
def move (hs : Nat → Nat) (mx top sub : Nat) (d : Int) : Nat × Nat :=
  if top ≥ mx then
    if d ≥ 0 then (mx, 0) else up hs (mx + 1) mx 0 d.natAbs
  else if d ≥ 0 then down hs mx (mx + 1) top sub d.toNat
  else up hs (top + 1) top sub d.natAbs

/-- The position of `(top, sub)` over rows of `h` points, in points. -/
def pos (h top sub : Nat) : Nat := top * h + sub

/-- The position `p` (points) over rows of `h` points as `(top, sub)`. -/
def ofPos (h p : Nat) : Nat × Nat := (p / max h 1, p % max h 1)

/-- Drawn row `k` (from 0, the first shown) of rows `h` points high, the first moved up by `sub`
under the surface's top `y0`: its top edge (above `y0` for the first row while `sub > 0`). -/
def rowY (y0 h sub k : Nat) : Nat := y0 + k * h - sub

/-- The drawn row under point `y` of rows `h` points high starting at `y0`, the first moved up by
`sub`: its index from 0 (the first shown). Points above `y0` are row 0. -/
def rowAt (y0 h sub y : Nat) : Nat := (y - min y y0 + sub) / max h 1

/-- The points within a row stay below the row's height. -/
theorem ofPos_sub_lt (h p : Nat) : (ofPos h p).2 < max h 1 :=
  Nat.mod_lt _ (Nat.lt_of_lt_of_le Nat.zero_lt_one (Nat.le_max_right h 1))

/-- A position split into rows and points gives the position back. -/
theorem pos_ofPos (h p : Nat) (hh : 0 < h) : pos h (ofPos h p).1 (ofPos h p).2 = p := by
  simp only [pos, ofPos, Nat.max_eq_left hh]
  exact Nat.div_add_mod' p h

end Ideil.UI.RowScroll
