/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Lower
import IdeilProofs.Gui.Prim

/-!
# Device pixels and the clips of a lowered frame

These are properties of `IdeilGui.Lower`, which lowers the stored layers of a frame (the chrome,
the canvas tiles, the cell decorations, the cursor) to the primitives that the C side draws.

`snap` puts a coordinate on its device pixel: the nearest integer to `v / d`, with a tie away from
zero. It is monotone, so the order of two coordinates stays after snapping, and an edge never
passes the edge after it. A value that is already on the grid stays where it is. `Geom.snapH`,
which the lowering calls for a coordinate in hundredths of a point, is monotone too.

Each part of a lowered frame pops every clip that it pushes (`IdeilGui.balanced`), whatever the
stored ops are: a pop without a clip of the part is dropped, and a part that ends with clips pushed
pops them. Thus the whole frame is balanced, and the clip stack of the C side is empty after it.
The property is about the list of primitives. It does not say what the C side's stack of eight
clips draws.

## Main statements

* `IdeilProofs.Gui.Lower.snap_mono`: snapping is monotone.
* `IdeilProofs.Gui.Lower.snap_mul`: a multiple of the divisor snaps to its quotient.
* `IdeilProofs.Gui.Lower.snapH_mono`: the device pixel of a coordinate is monotone in it.
* `IdeilProofs.Gui.Lower.lowerChrome_balanced`: both parts of the lowered chrome are balanced.
* `IdeilProofs.Gui.Lower.parts_balanced`: the primitives of a lowered frame are balanced.
-/

namespace IdeilProofs.Gui.Lower

open IdeilGui IdeilGui.Lower

/-- For every `d`, if `a ≤ b` then `snap a d ≤ snap b d`. -/
theorem snap_mono {a b : Int} (d : Nat) (h : a ≤ b) : snap a d ≤ snap b d := by
  sorry

/-- For `0 < d`, `snap (n * d) d = n`: a value on the grid of `d` stays where it is. -/
theorem snap_mul (n : Int) {d : Nat} (hd : 0 < d) : snap (n * d) d = n := by
  sorry

/-- The hypothesis of `snap_mul` can be met: `snap (-3 * 2) 2 = -3`. -/
example : snap (-3 * 2) 2 = -3 := snap_mul (-3) (by decide)

/-- For every geometry `g`, if `a ≤ b` then `g.snapH a ≤ g.snapH b`. -/
theorem snapH_mono (g : Geom) {a b : Int} (h : a ≤ b) : g.snapH a ≤ g.snapH b := by
  sorry

/-- For every geometry `g`, glyph faces `faces` and stored ops `ops`, both lists of
`lowerChrome g faces ops` (the chrome under the tiles and the chrome over them) are balanced. -/
theorem lowerChrome_balanced (g : Geom) (faces : UInt32) (ops : Array PxOp) :
    balanced (lowerChrome g faces ops).1.toList ∧ balanced (lowerChrome g faces ops).2.toList := by
  sorry

/-- For all stored layers, the primitives of the lowered frame
`(parts g faces ops ds ts dx dy cell pt cursor).prims` are balanced. -/
theorem parts_balanced (g : Geom) (faces : UInt32) (ops : Array PxOp) (ds : Array DecoOp)
    (ts : Array Nat) (dx dy : Int) (cell pt : Option (Nat × Nat)) (cursor : UInt32) :
    balanced (parts g faces ops ds ts dx dy cell pt cursor).prims.toList := by
  sorry

end IdeilProofs.Gui.Lower
