/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RowScroll

/-!
# Scroll positions over rows

Properties of `Ideil.UI.RowScroll.ofPos` and `Ideil.UI.RowScroll.pos`, which turn a scroll
position in points into the first row shown and the points of it scrolled out (`top`, `sub`) and
back: the points left over always stay below a row's height, and splitting a position and joining
it again gives the position back. Both hold for rows of one height; the surfaces whose rows differ
in height move by `RowScroll.move`, which these theorems do not cover.

## Main statements

* `IdeilProofs.UI.RowScroll.ofPos_sub_lt`: the points within a row stay below its height.
* `IdeilProofs.UI.RowScroll.pos_ofPos`: a position split into rows and points gives it back.
-/

namespace IdeilProofs.UI.RowScroll

open Ideil.UI.RowScroll

/-- The points `ofPos` leaves within the first row stay below the row's height (`h`, taken as one
point when it is zero), whatever the position `p`. -/
theorem ofPos_sub_lt (h p : Nat) : (ofPos h p).2 < max h 1 :=
  Nat.mod_lt _ (Nat.lt_of_lt_of_le Nat.zero_lt_one (Nat.le_max_right h 1))

/-- A position `p` split into rows of `h` points and the points left (`ofPos`) and joined again
(`pos`) is `p`, for rows of a positive height. -/
theorem pos_ofPos (h p : Nat) (hh : 0 < h) : pos h (ofPos h p).1 (ofPos h p).2 = p := by
  simp only [pos, ofPos, Nat.max_eq_left hh]
  exact Nat.div_add_mod' p h

example : ofPos 22 100 = (4, 12) ∧ pos 22 4 12 = 100 := by decide

end IdeilProofs.UI.RowScroll
