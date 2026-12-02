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
open IdeilProofs.Gui.Prim (balanced_append)

/-! ### Snapping -/

/-- For every `d`, if `a ≤ b` then `snap a d ≤ snap b d`. -/
theorem snap_mono {a b : Int} (d : Nat) (h : a ≤ b) : snap a d ≤ snap b d := by
  unfold snap
  rcases Nat.eq_zero_or_pos d with rfl | hd
  · simp
  have c : (0 : Int) < 2 * d := by omega
  by_cases ha : 0 ≤ a <;> by_cases hb : 0 ≤ b <;> simp only [ha, hb, ite_true, ite_false]
  · exact Int.ediv_le_ediv c (by omega)
  · omega
  · have h1 : 0 ≤ (2 * -a + d) / (2 * (d : Int)) := Int.ediv_nonneg (by omega) (by omega)
    have h2 : 0 ≤ (2 * b + d) / (2 * (d : Int)) := Int.ediv_nonneg (by omega) (by omega)
    omega
  · exact Int.neg_le_neg (Int.ediv_le_ediv c (by omega))

/-- For `0 < d`, `snap (n * d) d = n`: a value on the grid of `d` stays where it is. -/
theorem snap_mul (n : Int) {d : Nat} (hd : 0 < d) : snap (n * d) d = n := by
  unfold snap
  have c : (2 * (d : Int)) ≠ 0 := by omega
  have z : (d : Int) / (2 * d) = 0 := Int.ediv_eq_zero_of_lt (by omega) (by omega)
  by_cases hn : 0 ≤ n
  · have : 0 ≤ n * d := Int.mul_nonneg hn (by omega)
    simp only [this, ite_true]
    rw [show 2 * (n * d) + (d : Int) = d + n * (2 * d) by grind, Int.add_mul_ediv_right _ _ c, z]
    simp
  · have : ¬ 0 ≤ n * d := by
      intro h'; exact hn (Int.nonneg_of_mul_nonneg_left h' (by omega))
    simp only [this, ite_false]
    rw [show 2 * -(n * d) + (d : Int) = d + (-n) * (2 * d) by grind,
      Int.add_mul_ediv_right _ _ c, z]
    simp

/-- The hypothesis of `snap_mul` can be met: `snap (-3 * 2) 2 = -3`. -/
example : snap (-3 * 2) 2 = -3 := snap_mul (-3) (by decide)

/-- For every geometry `g`, if `a ≤ b` then `g.snapH a ≤ g.snapH b`. -/
theorem snapH_mono (g : Geom) {a b : Int} (h : a ≤ b) : g.snapH a ≤ g.snapH b :=
  snap_mono _ (Int.mul_le_mul_of_nonneg_right h (by omega))

/-! ### Clips -/

/-- An outline pushes and pops no clip: from any depth, the depth after it is the depth before. -/
private theorem outline_foldl (i : Option Nat) (out : Array Prim) (x y w h t : Float32)
    (c : UInt32) : (outline out x y w h t c).foldl Prim.step i = out.foldl Prim.step i := by
  unfold outline
  dsimp only
  repeat' split
  all_goals first | rfl | simp [Prim.step]

/-- An outline keeps the depth of the clips. -/
private theorem outline_depth (d : Nat) (out : Array Prim) (x y w h t : Float32) (c : UInt32) :
    depthAfter d (outline out x y w h t c).toList = depthAfter d out.toList := by
  unfold outline
  dsimp only
  repeat' split
  all_goals first | rfl | simp [depthAfter, Prim.step]

/-- A block of the canvas keeps the depth of the clips. -/
private theorem blitAt_depth (d : Nat) (g : Geom) (out : Array Prim)
    (col row cols rows x y : Int) :
    depthAfter d (blitAt g out col row cols rows x y).toList = depthAfter d out.toList := by
  unfold blitAt
  dsimp only
  repeat' split
  all_goals first | rfl | simp [depthAfter, Prim.step]

/-- A drawing op keeps the depth of the clips. -/
private theorem drawOp_depth (d : Nat) (g : Geom) (faces : UInt32) (ox oy : Float32)
    (out : Array Prim) (op : PxOp) :
    depthAfter d (drawOp g faces ox oy out op).toList = depthAfter d out.toList := by
  cases op <;> simp only [drawOp] <;> (repeat' split) <;>
    first | rfl | exact outline_depth .. | exact blitAt_depth .. | simp [depthAfter, Prim.step]

/-- A stored op added to a segment keeps its depth the depth of its primitives. -/
private theorem add_depth (g : Geom) (faces : UInt32) (ox oy : Float32) (s : Seg) (op : PxOp)
    (h : depthAfter 0 s.out.toList = some s.depth) :
    depthAfter 0 (s.add g faces ox oy op).out.toList = some (s.add g faces ox oy op).depth := by
  cases op <;> simp only [Seg.add]
  case clip => simp [depthAfter, List.foldl_append, Prim.step] at h ⊢; simp [h]
  case unclip =>
    split
    · exact h
    · simp [depthAfter, Prim.step] at h ⊢; simp [h]; omega
  all_goals rw [drawOp_depth]; exact h

/-- `n` pops from depth `n` end at depth 0. -/
private theorem replicate_pop (n : Nat) :
    List.foldl Prim.step (some n) (List.replicate n Prim.clipPop) = some 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [List.replicate_succ, Prim.step, ih]

/-- A closed segment is balanced. -/
private theorem close_balanced (s : Seg) (h : depthAfter 0 s.out.toList = some s.depth) :
    balanced s.close.toList := by
  unfold balanced Seg.close
  simp only [depthAfter] at h ⊢
  simp [List.foldl_append, h, Prim.step, replicate_pop]

/-- The invariant of `lowerChrome`: the segment's depth is that of its primitives, and the part
under the tiles is balanced. -/
private def ChromeInv (a : ChromeAcc) : Prop :=
  depthAfter 0 a.cur.out.toList = some a.cur.depth ∧ balanced a.under.toList

/-- `chromeStep` keeps the invariant. -/
private theorem step_inv (g : Geom) (faces : UInt32) (a : ChromeAcc) (op : PxOp)
    (h : ChromeInv a) : ChromeInv (chromeStep g faces a op) := by
  obtain ⟨hc, hu⟩ := h
  unfold chromeStep
  by_cases hm : (!a.marked && op.isTiles) = true
  · simp only [hm, ↓reduceIte]
    refine ⟨rfl, ?_⟩
    dsimp only
    split
    · exact close_balanced _ hc
    · rfl
  · simp only [hm, Bool.false_eq_true, ↓reduceIte]
    rcases a with ⟨under, cur, pending, marked, before⟩
    rcases pending with _ | ⟨ox, oy⟩ <;> cases op <;>
      first | exact ⟨hc, hu⟩ | exact ⟨add_depth _ _ _ _ _ _ hc, hu⟩

/-- A property kept by each step of a fold holds after it. -/
private theorem foldl_inv {α β : Type} (P : β → Prop) (f : β → α → β) (l : List α) (b : β)
    (h0 : P b) (hs : ∀ b x, P b → P (f b x)) : P (l.foldl f b) := by
  induction l generalizing b with
  | nil => exact h0
  | cons x l ih => exact ih _ (hs _ _ h0)

/-- For every geometry `g`, glyph faces `faces` and stored ops `ops`, both lists of
`lowerChrome g faces ops` (the chrome under the tiles and the chrome over them) are balanced. -/
theorem lowerChrome_balanced (g : Geom) (faces : UInt32) (ops : Array PxOp) :
    balanced (lowerChrome g faces ops).1.toList ∧ balanced (lowerChrome g faces ops).2.toList := by
  have h : ChromeInv (ops.foldl (chromeStep g faces) {}) := by
    rw [← Array.foldl_toList]
    exact foldl_inv ChromeInv _ _ _ ⟨rfl, rfl⟩ (fun b x hb => step_inv g faces b x hb)
  exact ⟨h.2, close_balanced _ h.1⟩

/-- A cell decoration keeps a balanced list balanced. -/
private theorem decoPrims_depth (g : Geom) (out : Array Prim) (d : DecoOp)
    (h : depthAfter 0 out.toList = some 0) :
    depthAfter 0 (decoPrims g out d).toList = some 0 := by
  unfold decoPrims
  dsimp only
  repeat' split
  all_goals first
    | exact h
    | (rw [outline_depth]; exact h)
    | simp_all [depthAfter, Prim.step, outline_foldl]

/-- The lowered cell decorations are balanced. -/
private theorem lowerDecos_balanced (g : Geom) (ds : Array DecoOp) :
    balanced (lowerDecos g ds).toList := by
  have h : depthAfter 0 (ds.foldl (decoPrims g) #[]).toList = some 0 := by
    rw [← Array.foldl_toList]
    exact foldl_inv (fun out => depthAfter 0 out.toList = some 0) _ _ #[] rfl
      (fun b x hb => decoPrims_depth g b x hb)
  unfold balanced lowerDecos
  simp only [depthAfter] at h ⊢
  simp [h, Prim.step]

/-- The lowered canvas is balanced. -/
private theorem lowerTiles_balanced (g : Geom) (ts : Array Nat) (dx dy : Int) :
    balanced (lowerTiles g ts dx dy).toList := by
  unfold lowerTiles
  split
  · rfl
  · exact foldl_inv (fun out => depthAfter 0 out.toList = some 0) _ _ #[] rfl
      (fun b _ hb => by rw [blitAt_depth]; exact hb)

/-- The lowered cursor is balanced. -/
private theorem lowerCursor_balanced (g : Geom) (cell pt : Option (Nat × Nat)) (c : UInt32) :
    balanced (lowerCursor g cell pt c).toList := by
  unfold lowerCursor
  split <;> rfl

/-- For all stored layers, the primitives of the lowered frame
`(parts g faces ops ds ts dx dy cell pt cursor).prims` are balanced. -/
theorem parts_balanced (g : Geom) (faces : UInt32) (ops : Array PxOp) (ds : Array DecoOp)
    (ts : Array Nat) (dx dy : Int) (cell pt : Option (Nat × Nat)) (cursor : UInt32) :
    balanced (parts g faces ops ds ts dx dy cell pt cursor).prims.toList := by
  have hc := lowerChrome_balanced g faces ops
  simp only [parts, Parts.prims, Array.toList_append]
  exact balanced_append (balanced_append (balanced_append (balanced_append (balanced_append
    hc.1 (lowerTiles_balanced ..)) (lowerDecos_balanced ..)) rfl) hc.2) (lowerCursor_balanced ..)

end IdeilProofs.Gui.Lower
