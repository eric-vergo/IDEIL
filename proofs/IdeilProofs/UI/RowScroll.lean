/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RowScroll

/-!
# Scroll positions over rows

These are properties of `Ideil.UI.RowScroll.ofPos` and `Ideil.UI.RowScroll.pos`. These functions
change a scroll position in points into the first row shown and its points scrolled out (`top`,
`sub`), and back. The remaining points always stay below the height of a row. A split of a
position and then a join gives back the position. These two properties are for rows of one
height. The surfaces with rows of different heights move with `RowScroll.move`, which these
theorems do not cover.

## Main statements

* `IdeilProofs.UI.RowScroll.ofPos_sub_lt`: the points in a row stay below its height.
* `IdeilProofs.UI.RowScroll.pos_ofPos`: a position split into rows and points, and then joined,
  gives back the position.
-/

namespace IdeilProofs.UI.RowScroll

open Ideil.UI.RowScroll

/-- For each position `p`, the points that `ofPos` leaves in the first row stay below the height
`h` of the row. If `h` is zero, the height is taken as one point. -/
theorem ofPos_sub_lt (h p : Nat) : (ofPos h p).2 < max h 1 :=
  Nat.mod_lt _ (Nat.lt_of_lt_of_le Nat.zero_lt_one (Nat.le_max_right h 1))

/-- For rows of a positive height `h`, split a position `p` into rows of `h` points and the
remaining points (`ofPos`). Then join them again (`pos`). The result is `p`. -/
theorem pos_ofPos (h p : Nat) (hh : 0 < h) : pos h (ofPos h p).1 (ofPos h p).2 = p := by
  simp only [pos, ofPos, Nat.max_eq_left hh]
  exact Nat.div_add_mod' p h

example : ofPos 22 100 = (4, 12) ∧ pos 22 4 12 = 100 := by decide

end IdeilProofs.UI.RowScroll
