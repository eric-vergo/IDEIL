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

`snap` puts a coordinate on its device pixel: the nearest integer to `v / d`, with a tie up.
It is monotone, so the order of two coordinates stays after snapping, and an edge never
passes the edge after it. A value that is already on the grid stays where it is. `Geom.snapH`,
which the lowering calls for a coordinate in hundredths of a point, is monotone too.

Each part of a lowered frame pops every clip that it pushes, and never has more than the eight clips
that the C side keeps pushed at a time (`IdeilGui.balanced`, `IdeilGui.clipKept`), whatever the
stored ops are: a pop without a clip of the part is dropped, a part that ends with clips pushed
pops them, and a clip nested deeper than eight replaces the top clip and its unclip puts the top
back. Thus the whole frame is balanced (`parts_balanced`).

The app does not send `parts` itself. It sends the bytes of `Store.frame`, which joins the bytes of
the parts that it kept from the last frame (`Memo`) with the bytes of the parts that it lowered
again. `frame_bytes` says that these bytes are the bytes of `Store.parts`, the parts of the
store's current layers and of the caches' view, for every store that the backend can make
(`Valid`: each kept value was lowered from the layers that its key names, and from the view when
its generation is the view's). A new view keeps a store valid when its generation is larger
(`valid_of_gen_lt`); each operation of the caches leaves the view as it is or makes its
generation larger (`IdeilProofs.Gui.Caches`). `frame_balanced` joins the two results: the bytes
that the app sends are the bytes of a balanced list of primitives. These properties are about the
list of primitives. That the C side draws each op in the clip that it asked for is read from its
source (`c/ideil_r_metal_rec.c`) and tested on a model of its stack
(`LeanTests/FramePrimitives.lean`), not proved.

## Main statements

* `IdeilProofs.Gui.Lower.snap_mono`: snapping is monotone.
* `IdeilProofs.Gui.Lower.snap_mul`: a multiple of the divisor snaps to its quotient.
* `IdeilProofs.Gui.Lower.snap_add`: a move by whole pixels moves the snapped coordinate by as many.
* `IdeilProofs.Gui.Lower.snapH_mono`: the device pixel of a coordinate is monotone in it.
* `IdeilProofs.Gui.Lower.lowerChrome_balanced`: both parts of the lowered chrome are balanced.
* `IdeilProofs.Gui.Lower.parts_balanced`: the primitives of a lowered frame are balanced.
* `IdeilProofs.Gui.Lower.frame_bytes`: the bytes that `Store.frame` gives are the bytes of the
  store's parts.
* `IdeilProofs.Gui.Lower.frame_balanced`: the bytes that `Store.frame` gives are the bytes of a
  balanced list of primitives.
* `IdeilProofs.Gui.Lower.valid_empty`, `frame_valid`, `push_valid`, `chromeClear_valid`,
  `deco_valid`, `decoClear_valid`, `setImages_valid`, `drawn_valid`, `valid_of_layers`,
  `valid_of_gen_lt`: every store that the backend makes keeps its cache valid.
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
  · exact Int.ediv_le_ediv (by omega) (by omega)

/-- For all integers `v`, `n` and every natural number `d` with `0 < d`,
`snap (v + n * d) d = snap v d + n`: a move by whole pixels moves the snapped coordinate by the
same number of pixels, at every position. -/
theorem snap_add (v n : Int) {d : Nat} (hd : 0 < d) : snap (v + n * d) d = snap v d + n := by
  unfold snap
  have c : (2 * (d : Int)) ≠ 0 := by omega
  rw [show 2 * (v + n * d) + (d : Int) = 2 * v + d + n * (2 * d) by grind,
    Int.add_mul_ediv_right _ _ c]

/-- The hypothesis of `snap_add` can be met: `snap (1 + 2 * 4) 4 = snap 1 4 + 2`. -/
example : snap (1 + 2 * 4) 4 = snap 1 4 + 2 := snap_add 1 2 (by decide)

/-- For `0 < d`, `snap (n * d) d = n`: a value on the grid of `d` stays where it is. -/
theorem snap_mul (n : Int) {d : Nat} (hd : 0 < d) : snap (n * d) d = n := by
  have z : snap 0 d = 0 := by
    unfold snap
    exact Int.ediv_eq_zero_of_lt (by omega) (by omega)
  have := snap_add 0 n hd
  rw [Int.zero_add, z, Int.zero_add] at this
  exact this

/-- The hypothesis of `snap_mul` can be met: `snap (-3 * 2) 2 = -3`. -/
example : snap (-3 * 2) 2 = -3 := snap_mul (-3) (by decide)

/-- For every geometry `g`, if `a ≤ b` then `g.snapH a ≤ g.snapH b`. -/
theorem snapH_mono (g : Geom) {a b : Int} (h : a ≤ b) : g.snapH a ≤ g.snapH b :=
  snap_mono _ (Int.mul_le_mul_of_nonneg_right h (by omega))

/-! ### Clips -/

/-- A primitive pushed after `out` that is not a clip keeps the depth of the clips. -/
private theorem push_depth (d : Nat) (out : Array Prim) (p : Prim)
    (hp : ∀ i, Prim.step i p = i) : depthAfter d (out.push p).toList = depthAfter d out.toList := by
  simp [depthAfter, List.foldl_append, hp]

/-- The depth after a primitive pushed after `out` is one step from the depth after `out`. -/
private theorem push_step (d : Nat) (out : Array Prim) (p : Prim) :
    depthAfter d (out.push p).toList = Prim.step (depthAfter d out.toList) p := by
  simp [depthAfter, List.foldl_append]

/-- A rectangle keeps the depth of the clips. -/
private theorem rect_step (i : Option Nat) (b : Box) (c : UInt32) : Prim.step i (.rect b c) = i :=
  rfl

/-- A quad keeps the depth of the clips. -/
private theorem quad_step (i : Option Nat) (t : UInt32) (s d : Box) (c : UInt32) :
    Prim.step i (.quad t s d c) = i := rfl

/-- A property kept by each step of a fold holds after it. -/
private theorem foldl_inv {α β : Type} (P : β → Prop) (f : β → α → β) (l : List α) (b : β)
    (h0 : P b) (hs : ∀ b x, P b → P (f b x)) : P (l.foldl f b) := by
  induction l generalizing b with
  | nil => exact h0
  | cons x l ih => exact ih _ (hs _ _ h0)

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

/-- UI text keeps the depth of the clips. -/
private theorem textFold_depth (d : Nat) (v : CacheState.View) (draw : Bool) (out : Array Prim)
    (x y : Float32) (s : String) (size weight : Nat) (c : UInt32) (kp : Float32) :
    depthAfter d (LowerText.textFold v draw out x y s size weight c kp).1.toList =
      depthAfter d out.toList := by
  unfold LowerText.textFold
  simp only []
  refine foldl_inv (fun (o : Array Prim × Float32) => depthAfter d o.1.toList =
    depthAfter d out.toList) _ _ _ rfl ?_
  intro b ch hb
  try simp only []
  split
  · exact hb
  · split
    · rw [push_depth _ _ _ (fun _ => rfl)]; exact hb
    · exact hb

/-- A drawing op keeps the depth of the clips. -/
private theorem drawOp_depth (d : Nat) (g : Geom) (faces : UInt32) (v : CacheState.View)
    (ox oy : Float32) (out : Array Prim) (op : PxOp) :
    depthAfter d (drawOp g faces v ox oy out op).toList = depthAfter d out.toList := by
  cases op <;> simp only [drawOp]
  case text => exact textFold_depth ..
  case icon =>
    unfold LowerText.iconPrims
    simp only []
    split
    · rfl
    · exact push_depth _ _ _ (fun _ => rfl)
  case tile => exact blitAt_depth ..
  all_goals (repeat' split) <;>
    first | rfl | exact outline_depth .. | simp [depthAfter, Prim.step, LowerText.glyphQuad]

/-- The invariant of a segment: its depth is the depth of its primitives, at most `clipKept`, and it
is `clipKept` while a clip nested deeper than that is open. -/
private def SegInv (s : Seg) : Prop :=
  depthAfter 0 s.out.toList = some s.depth ∧ s.depth ≤ clipKept ∧
    (s.over ≠ [] → s.depth = clipKept)

/-- A stored op added to a segment keeps the invariant of the segment. -/
private theorem add_inv (g : Geom) (faces : UInt32) (v : CacheState.View) (ox oy : Float32)
    (s : Seg) (op : PxOp) (h : SegInv s) : SegInv (s.add g faces v ox oy op) := by
  obtain ⟨hd, hk, ho⟩ := h
  cases op <;> simp only [Seg.add]
  case clip =>
    split
    · rename_i hlt
      refine ⟨?_, by simp only []; omega, fun hne => absurd (ho hne) (by omega)⟩
      simp only []
      rw [push_step, hd]
      simp [Prim.step, hlt]
    · rename_i hge
      have h8 : s.depth = clipKept := by omega
      refine ⟨?_, by simp only []; omega, fun _ => h8⟩
      simp only []
      rw [push_step, push_step, hd, h8]
      simp [Prim.step, clipKept]
  case unclip =>
    split
    · rename_i t rest hov
      have h8 : s.depth = clipKept := ho (by simp [hov])
      refine ⟨?_, by simp only []; omega, fun _ => h8⟩
      simp only []
      rw [push_step, push_step, hd, h8]
      simp [Prim.step, clipKept]
    · rename_i hov
      split
      · exact ⟨hd, hk, ho⟩
      · rename_i hz
        refine ⟨?_, by simp only []; omega, fun hne => by simp [hov] at hne⟩
        simp only []
        rw [push_step, hd]
        simp [Prim.step, hz]
  all_goals exact ⟨by rw [drawOp_depth]; exact hd, hk, ho⟩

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
  SegInv a.cur ∧ balanced a.under.toList

/-- `chromeStep` keeps the invariant. -/
private theorem step_inv (g : Geom) (faces : UInt32) (v : CacheState.View) (a : ChromeAcc)
    (op : PxOp) (h : ChromeInv a) : ChromeInv (chromeStep g faces v a op) := by
  obtain ⟨hc, hu⟩ := h
  unfold chromeStep
  by_cases hm : (!a.marked && op.isTiles) = true
  · simp only [hm, ↓reduceIte]
    refine ⟨⟨rfl, Nat.zero_le _, fun h => absurd rfl h⟩, ?_⟩
    dsimp only
    split
    · exact close_balanced _ hc.1
    · rfl
  · simp only [hm, Bool.false_eq_true, ↓reduceIte]
    rcases a with ⟨under, cur, pending, marked, before⟩
    rcases pending with _ | ⟨ox, oy⟩ <;> cases op <;>
      first | exact ⟨hc, hu⟩ | exact ⟨add_inv _ _ _ _ _ _ _ hc, hu⟩

/-- For every geometry `g`, glyph faces `faces`, view of the caches `v` and stored ops `ops`, both
lists of `lowerChrome g faces v ops` (the chrome under the tiles and the chrome over them) are
balanced. -/
theorem lowerChrome_balanced (g : Geom) (faces : UInt32) (v : CacheState.View)
    (ops : Array PxOp) :
    balanced (lowerChrome g faces v ops).1.toList ∧
      balanced (lowerChrome g faces v ops).2.toList := by
  have h : ChromeInv (ops.foldl (chromeStep g faces v) {}) := by
    rw [← Array.foldl_toList]
    exact foldl_inv ChromeInv _ _ _ ⟨⟨rfl, Nat.zero_le _, fun h => absurd rfl h⟩, rfl⟩
      (fun b x hb => step_inv g faces v b x hb)
  exact ⟨h.2, close_balanced _ h.1.1⟩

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
    | simp_all [depthAfter, Prim.step, outline_foldl, clipKept]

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

/-- The transparency grid keeps the depth of the clips. -/
private theorem gridPrims_depth (d : Nat) (out : Array Prim)
    (r : Float32 × Float32 × Float32 × Float32) (x0 y0 x1 y1 : Float32) (q : UInt32) :
    depthAfter d (gridPrims out r x0 y0 x1 y1 q).toList = depthAfter d out.toList := by
  unfold gridPrims
  try simp only []
  refine foldl_inv (fun o : Array Prim => depthAfter d o.toList = depthAfter d out.toList) _ _ _
    rfl ?_
  intro b j hb
  try simp only []
  split
  · exact hb
  · refine foldl_inv (fun o : Array Prim => depthAfter d o.toList = depthAfter d out.toList) _ _ _
      hb ?_
    intro b' i hb'
    try simp only []
    split
    · exact hb'
    · rw [push_depth _ _ _ (rect_step · ..)]; exact hb'

/-- A picture of the image tabs keeps a balanced list balanced. -/
private theorem imagePrims_depth (g : Geom) (v : CacheState.View) (clear : UInt32)
    (out : Array Prim) (d : ImgOp) (h : depthAfter 0 out.toList = some 0) :
    depthAfter 0 (imagePrims g v clear out d).toList = some 0 := by
  unfold imagePrims
  try simp only []
  split
  · split
    · exact h
    · rw [push_step, push_step, gridPrims_depth, push_step, h]
      rfl
  · exact h

/-- The lowered image tabs are balanced. -/
private theorem lowerImages_balanced (g : Geom) (v : CacheState.View) (clear : UInt32)
    (ds : Array ImgOp) : balanced (lowerImages g v clear ds).toList := by
  unfold lowerImages balanced
  rw [← Array.foldl_toList]
  exact foldl_inv (fun out => depthAfter 0 out.toList = some 0) _ _ #[] rfl
    (fun b x hb => imagePrims_depth g v clear b x hb)

/-- The lowered cursor is balanced. -/
private theorem lowerCursor_balanced (g : Geom) (cell pt : Option (Nat × Nat)) (c : UInt32) :
    balanced (lowerCursor g cell pt c).toList := by
  unfold lowerCursor
  split <;> rfl

/-- For all stored layers and every view of the caches `v`, the primitives of the lowered frame
`(parts g faces v ops ds ts dx dy imgs clear cell pt cursor).prims` are balanced. -/
theorem parts_balanced (g : Geom) (faces : UInt32) (v : CacheState.View) (ops : Array PxOp)
    (ds : Array DecoOp) (ts : Array Nat) (dx dy : Int) (imgs : Array ImgOp) (clear : UInt32)
    (cell pt : Option (Nat × Nat)) (cursor : UInt32) :
    balanced (parts g faces v ops ds ts dx dy imgs clear cell pt cursor).prims.toList := by
  have hc := lowerChrome_balanced g faces v ops
  simp only [parts, Parts.prims, Array.toList_append]
  exact balanced_append (balanced_append (balanced_append (balanced_append (balanced_append
    hc.1 (lowerTiles_balanced ..)) (lowerDecos_balanced ..)) (lowerImages_balanced ..)) hc.2)
    (lowerCursor_balanced ..)

/-! ### The bytes that the app sends -/

/-- The cache of `s` is valid for the view of the caches `v`: each value that it keeps is the bytes
of the part lowered from the layers that its key names. A kept chrome or image-tab value has
generations at most those of its layers and of `v`, and when they are equal it is the bytes of
those layers lowered with `v`. A kept decoration value has a generation at most that of its
layers, and when they are equal it is the bytes of those layers lowered. A kept canvas value is the
bytes of the tiles in its key lowered. -/
def Valid (s : Store) (v : CacheState.View) : Prop :=
  (∀ n g f cg x, s.chromeMemo.entry = some ((n, g, f, cg), x) → n ≤ s.opsGen ∧ cg ≤ v.gen ∧
    (n = s.opsGen → cg = v.gen →
      x = (encode (lowerChrome g f v s.ops).1, encode (lowerChrome g f v s.ops).2))) ∧
  (∀ n g x, s.decoMemo.entry = some ((n, g), x) → n ≤ s.decoGen ∧
    (n = s.decoGen → x = encode (lowerDecos g s.decos))) ∧
  (∀ ts sh g x, s.tileMemo.entry = some ((ts, sh, g), x) → x = encode (lowerTiles g ts sh.1 sh.2)) ∧
  (∀ n g cg cl x, s.imageMemo.entry = some ((n, g, cg, cl), x) → n ≤ s.imgGen ∧ cg ≤ v.gen ∧
    (n = s.imgGen → cg = v.gen → x = encode (lowerImages g v cl s.images)))

/-- The bytes of two lists of primitives joined are the bytes of each, joined. -/
private theorem encode_append (a b : Array Prim) : encode (a ++ b) = encode a ++ encode b := by
  apply ByteArray.ext
  apply Array.toList_inj.mp
  simp [ByteArray.data_append, IdeilProofs.Gui.Prim.encode_data]

/-- After `Memo.get`, the memo keeps the key and the value that it gave; that value is new
(`make ()`) or was kept under the same key. -/
private theorem get_spec {κ α : Type} [BEq κ] [LawfulBEq κ] (m : Memo κ α) (key : κ)
    (make : Unit → α) :
    (m.get key make).2.1.entry = some (key, (m.get key make).1) ∧
    ((m.get key make).1 = make () ∨ m.entry = some (key, (m.get key make).1)) := by
  rcases m with ⟨_ | ⟨k, x⟩⟩
  · simp [Memo.get]
  · by_cases hk : (k == key) = true
    · have := eq_of_beq hk; subst this; simp [Memo.get]
    · simp [Memo.get, hk]

/-- For every view `v`, the empty store is valid. -/
theorem valid_empty (v : CacheState.View) : Valid {} v := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> intros <;> simp_all

/-- In a valid store, the parts that `Store.frame` takes from its cache or lowers are the bytes of
the store's layers lowered. -/
private theorem frame_parts (s : Store) (g : Geom) (v : CacheState.View) (h : Valid s v) :
    (s.chromeMemo.get (s.opsGen, g, s.faces, v.gen) fun _ =>
      (encode (lowerChrome g s.faces v s.ops).1, encode (lowerChrome g s.faces v s.ops).2)).1 =
      (encode (lowerChrome g s.faces v s.ops).1, encode (lowerChrome g s.faces v s.ops).2) ∧
    (s.decoMemo.get (s.decoGen, g) fun _ => encode (lowerDecos g s.decos)).1 =
      encode (lowerDecos g s.decos) ∧
    (s.tileMemo.get (s.tiles, s.shift, g) fun _ =>
      encode (lowerTiles g s.tiles s.shift.1 s.shift.2)).1 =
      encode (lowerTiles g s.tiles s.shift.1 s.shift.2) ∧
    (s.imageMemo.get (s.imgGen, g, v.gen, s.clear) fun _ =>
      encode (lowerImages g v s.clear s.images)).1 = encode (lowerImages g v s.clear s.images) := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  refine ⟨?_, ?_, ?_, ?_⟩
  · rcases (get_spec s.chromeMemo _ _).2 with e | e
    · exact e
    · exact (hc _ _ _ _ _ e).2.2 rfl rfl
  · rcases (get_spec s.decoMemo _ _).2 with e | e
    · exact e
    · exact (hd _ _ _ e).2 rfl
  · rcases (get_spec s.tileMemo _ _).2 with e | e
    · exact e
    · exact ht _ _ _ _ e
  · rcases (get_spec s.imageMemo _ _).2 with e | e
    · exact e
    · exact (hi _ _ _ _ _ e).2.2 rfl rfl

/-- For every store `s`, geometry `g` and view of the caches `v` with `Valid s v`, the bytes of
`s.frame g v` are the bytes of the store's parts: `(s.frame g v).1 = encode (s.parts g v).prims`. -/
theorem frame_bytes (s : Store) (g : Geom) (v : CacheState.View) (h : Valid s v) :
    (s.frame g v).1 = encode (s.parts g v).prims := by
  obtain ⟨hc, hd, ht, hi⟩ := frame_parts s g v h
  simp only [Store.frame, Store.parts, parts, Parts.prims, hc, hd, ht, hi, encode_append]

/-- For every store `s`, geometry `g` and view `v` with `Valid s v`, the store after
`s.frame g v` is valid for `v`. -/
theorem frame_valid (s : Store) (g : Geom) (v : CacheState.View) (h : Valid s v) :
    Valid (s.frame g v).2 v := by
  obtain ⟨hc, hd, ht, hi⟩ := frame_parts s g v h
  have ec := (get_spec s.chromeMemo (s.opsGen, g, s.faces, v.gen) fun _ =>
    (encode (lowerChrome g s.faces v s.ops).1, encode (lowerChrome g s.faces v s.ops).2)).1
  have ed := (get_spec s.decoMemo (s.decoGen, g) fun _ => encode (lowerDecos g s.decos)).1
  have et := (get_spec s.tileMemo (s.tiles, s.shift, g) fun _ =>
    encode (lowerTiles g s.tiles s.shift.1 s.shift.2)).1
  have ei := (get_spec s.imageMemo (s.imgGen, g, v.gen, s.clear) fun _ =>
    encode (lowerImages g v s.clear s.images)).1
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro n g' f cg x e
    simp only [Store.frame, ec, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl, rfl, rfl⟩, rfl⟩ := e
    exact ⟨Nat.le_refl _, Nat.le_refl _, fun _ _ => hc⟩
  · intro n g' x e
    simp only [Store.frame, ed, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl⟩, rfl⟩ := e
    exact ⟨Nat.le_refl _, fun _ => hd⟩
  · intro ts sh g' x e
    simp only [Store.frame, et, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl, rfl⟩, rfl⟩ := e
    exact ht
  · intro n g' cg cl x e
    simp only [Store.frame, ei, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl, rfl, rfl⟩, rfl⟩ := e
    exact ⟨Nat.le_refl _, Nat.le_refl _, fun _ _ => hi⟩

/-- For every store `s` valid for `v` and every view `v'` of a larger generation, `s` is valid
for `v'`: a change of the caches' view in a new generation keeps a store valid. -/
theorem valid_of_gen_lt (s : Store) (v v' : CacheState.View) (h : Valid s v)
    (hg : v.gen < v'.gen) : Valid s v' := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  refine ⟨fun n g f cg x e => ?_, hd, ht, fun n g cg cl x e => ?_⟩
  · obtain ⟨h1, h2, -⟩ := hc n g f cg x e
    exact ⟨h1, by omega, fun _ h3 => absurd h3 (by omega)⟩
  · obtain ⟨h1, h2, -⟩ := hi n g cg cl x e
    exact ⟨h1, by omega, fun _ h3 => absurd h3 (by omega)⟩

/-- For every store `s` valid for `v` and op `op`, `s.push op` is valid for `v`. -/
theorem push_valid (s : Store) (v : CacheState.View) (op : PxOp) (h : Valid s v) :
    Valid (s.push op) v := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  unfold Store.push
  dsimp only
  split
  · exact ⟨hc, hd, ht, hi⟩
  · refine ⟨fun n g f cg x e => ?_, hd, ht, hi⟩
    obtain ⟨h1, h2, -⟩ := hc n g f cg x e
    exact ⟨Nat.le_succ_of_le h1, h2, fun hn => absurd hn (by simp; omega)⟩

/-- For every store `s` valid for `v`, `s.chromeClear` is valid for `v`. -/
theorem chromeClear_valid (s : Store) (v : CacheState.View) (h : Valid s v) :
    Valid s.chromeClear v := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  refine ⟨fun n g f cg x e => ?_, hd, ht, hi⟩
  obtain ⟨h1, h2, -⟩ := hc n g f cg x e
  exact ⟨Nat.le_succ_of_le h1, h2, fun hn => absurd hn (by simp [Store.chromeClear]; omega)⟩

/-- For every store `s` valid for `v` and decoration `d`, `s.deco d` is valid for `v`. -/
theorem deco_valid (s : Store) (v : CacheState.View) (d : DecoOp) (h : Valid s v) :
    Valid (s.deco d) v := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  unfold Store.deco
  split
  · exact ⟨hc, hd, ht, hi⟩
  · refine ⟨hc, fun n g x e => ?_, ht, hi⟩
    have := (hd n g x e).1
    exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp; omega)⟩

/-- For every store `s` valid for `v`, `s.decoClear` is valid for `v`. -/
theorem decoClear_valid (s : Store) (v : CacheState.View) (h : Valid s v) :
    Valid s.decoClear v := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  refine ⟨hc, fun n g x e => ?_, ht, hi⟩
  have := (hd n g x e).1
  exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp [Store.decoClear]; omega)⟩

/-- For every store `s` valid for `v` and pictures `ds`, `s.setImages ds` is valid for `v`. -/
theorem setImages_valid (s : Store) (v : CacheState.View) (ds : Array ImgOp) (h : Valid s v) :
    Valid (s.setImages ds) v := by
  obtain ⟨hc, hd, ht, hi⟩ := h
  refine ⟨hc, hd, ht, fun n g cg cl x e => ?_⟩
  obtain ⟨h1, h2, -⟩ := hi n g cg cl x e
  exact ⟨Nat.le_succ_of_le h1, h2, fun hn => absurd hn (by simp [Store.setImages]; omega)⟩

/-- For every store `s` valid for `v`, a store `t` with the same chrome ops, decorations, image
tabs, generations and caches of bytes as `s` is valid for `v`: a change of the tiles, the shift,
the clear color, the cursor, its color or the faces (as `withStore`, `Store.begin` and the backend
make) keeps a store valid. -/
theorem valid_of_layers (s t : Store) (v : CacheState.View) (h : Valid s v) (hops : t.ops = s.ops)
    (hgen : t.opsGen = s.opsGen) (hds : t.decos = s.decos) (hdg : t.decoGen = s.decoGen)
    (him : t.images = s.images) (hig : t.imgGen = s.imgGen)
    (hc : t.chromeMemo = s.chromeMemo) (hd : t.decoMemo = s.decoMemo)
    (ht : t.tileMemo = s.tileMemo) (hi : t.imageMemo = s.imageMemo) : Valid t v := by
  unfold Valid
  rw [hops, hgen, hds, hdg, him, hig, hc, hd, ht, hi]
  exact h

/-- For every store `s` valid for `v`, the store after `s.drawn` is valid for `v`. -/
theorem drawn_valid (s : Store) (v : CacheState.View) (h : Valid s v) : Valid s.drawn.2 v :=
  valid_of_layers s _ v h rfl rfl rfl rfl rfl rfl rfl rfl rfl rfl

/-- For every store `s`, geometry `g` and view `v` with `Valid s v`, the bytes of `s.frame g v`
are the bytes of a balanced list of primitives: `(s.frame g v).1 = encode ps` with
`balanced ps.toList`. -/
theorem frame_balanced (s : Store) (g : Geom) (v : CacheState.View) (h : Valid s v) :
    ∃ ps : Array Prim, (s.frame g v).1 = encode ps ∧ balanced ps.toList :=
  ⟨_, frame_bytes s g v h, parts_balanced ..⟩

/-- The hypothesis of `frame_bytes` can be met: a store with one op pushed, after one frame, is
valid, also for a view of a later generation. -/
example : Valid ((({} : Store).push (.rule 0 0 100 100 0)).frame {} {}).2 { gen := 1 } :=
  valid_of_gen_lt _ _ _ (frame_valid _ _ _ (push_valid _ _ _ (valid_empty _))) (by decide)

end IdeilProofs.Gui.Lower
