/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Scroll positions by points over rows

The lists, trees, hovers and panes of VS Code keep one integer scroll position in pixels:

* the wheel and the trackpad move it by their distance;
* the first drawn row is the row under the position;
* the rows are drawn moved up by the rest.

The pixel surfaces of IDEiL keep that position as two values. `top` is the first shown row, the
index that the cell rules already use. `sub` is the points of that row scrolled out above the top of
the surface (less than the height of that row). Thus each key, reveal and press rule that reads the
first row does not change, and only the wheel of the GUI sets `sub`.

The rows can have different heights (the folder header of the Explorer is 28 points, and its rows
are 22). `move` goes over them one row at a time, so `sub` always stays below the height of its row.
The position stays between the top and the deepest position (`mx`, `mxSub`):

* For a view that is a whole number of rows high, the deepest position is the first row of the last
  page at sub 0, as the cell rules keep `top`.
* For a view taller than its whole rows (`maxOf`), it is the position at which the last row ends at
  the bottom of the view, as the lists of VS Code end.

The surfaces draw row `k` (from 0, the first shown row) at `rowY`, and clip their rows to the whole
rows of the surface. When `sub > 0`, they show the row after the last whole row in part. A point
stands for the drawn row under it (`rowAt`).

## Main definitions

* `RowScroll.down`, `RowScroll.up`, `RowScroll.move`: the position moved by points.
* `RowScroll.maxOf`: the deepest position of a view that is not a whole number of rows.
* `RowScroll.pos`, `RowScroll.ofPos`: rows of one height, and the points inside them.
* `RowScroll.rowY`, `RowScroll.rowAt`: where a drawn row is, and the drawn row under a point.

## References

* `docs/design/scrolling.md`: the surfaces that scroll by points, and the choices.
* `docs/design/scrolling.md`: the position of the editor (`State.scrollPos`), the model.
-/

namespace Ideil.UI.RowScroll

/-- `(top, sub)` moved down by `d` points over rows of heights `hs` (a height of 0 counts as 1). It
stops at `(mx, mxSub)`: row `mx`, `mxSub` points into it. `fuel` is a limit on the rows passed
(`move` gives enough). -/
def down (hs : Nat → Nat) (mx : Nat) (mxSub : Nat := 0) : (fuel top sub d : Nat) → Nat × Nat
  | 0, top, sub, _ => if top ≥ mx then (mx, mxSub) else (top, sub)
  | fuel + 1, top, sub, d =>
    if top > mx || (top == mx && sub + d ≥ mxSub) then (mx, mxSub) else
    if top == mx then (mx, sub + d) else
    let h := max (hs top) 1
    if sub + d < h then (top, sub + d) else down hs mx mxSub fuel (top + 1) 0 (sub + d - h)

/-- `(top, sub)` moved up by `d` points over rows of heights `hs`. It stops at the top (0, 0).
`fuel` is a limit on the rows passed (`move` gives enough). -/
def up (hs : Nat → Nat) : (fuel top sub d : Nat) → Nat × Nat
  | 0, top, sub, _ => (top, sub)
  | fuel + 1, top, sub, d =>
    if d ≤ sub then (top, sub - d) else
    if top == 0 then (0, 0) else up hs fuel (top - 1) (max (hs (top - 1)) 1) (d - sub)

/-- `(top, sub)` moved by `d` points (+ is down) over rows of heights `hs`. It stays between
`(0, 0)` and `(mx, mxSub)`. By default this is the top of row `mx`. A surface whose view is not a
whole number of rows ends with its last row at its bottom (`maxOf`). -/
def move (hs : Nat → Nat) (mx top sub : Nat) (d : Int) (mxSub : Nat := 0) : Nat × Nat :=
  let (top, sub) := if top > mx || (top == mx && sub ≥ mxSub) then (mx, mxSub) else (top, sub)
  if d ≥ 0 then down hs mx mxSub (mx + 1) top sub d.toNat
  else up hs (top + 1) top sub d.natAbs

/-- The deepest position over `n` rows of heights `hs` for a view `view` points high, as
`(row, points into it)`. At that position, the last row ends at the bottom of the view
(`scrollHeight - height` of VS Code). The value is `(0, 0)` when the rows fit. -/
def maxOf (hs : Nat → Nat) (n view : Nat) : Nat × Nat := Id.run do
  let total := (List.range n).foldl (fun a j => a + max (hs j) 1) 0
  if total ≤ view then return (0, 0)
  let mut rest := total - view
  let mut k := 0
  while k < n do
    let h := max (hs k) 1
    if rest < h then return (k, rest)
    rest := rest - h
    k := k + 1
  return (n, 0)

/-- The position of `(top, sub)` over rows of `h` points, in points. -/
def pos (h top sub : Nat) : Nat := top * h + sub

/-- The position `p` (points) over rows of `h` points as `(top, sub)`. -/
def ofPos (h p : Nat) : Nat × Nat := (p / max h 1, p % max h 1)

/-- The top edge of drawn row `k` (from 0, the first shown row) of rows `h` points high. The first
row is moved up by `sub` under the top `y0` of the surface. Thus the first row is above `y0` when
`sub > 0`. -/
def rowY (y0 h sub k : Nat) : Nat := y0 + k * h - sub

/-- The drawn row under point `y`, of rows `h` points high that start at `y0`, with the first moved
up by `sub`. The value is its index from 0 (the first shown row). Points above `y0` are row 0. -/
def rowAt (y0 h sub y : Nat) : Nat := (y - min y y0 + sub) / max h 1

end Ideil.UI.RowScroll
