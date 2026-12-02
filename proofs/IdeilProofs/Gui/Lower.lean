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
pops them. Thus the whole frame is balanced (`parts_balanced`).

The app does not send `parts` itself. It sends the bytes of `Store.frame`, which joins the bytes of
the parts that it kept from the last frame (`Memo`) with the bytes of the parts that it lowered
again. `frame_bytes` says that these bytes are the bytes of `Store.parts`, the parts of the
store's current layers, for every store that the backend can make (`Valid`: each kept value was
lowered from the layers that its key names). `frame_balanced` joins the two results: the bytes that
the app sends are the bytes of a balanced list of primitives. These properties are about the list
of primitives. They do not say what the C side's stack of eight clips draws.

## Main statements

* `IdeilProofs.Gui.Lower.snap_mono`: snapping is monotone.
* `IdeilProofs.Gui.Lower.snap_mul`: a multiple of the divisor snaps to its quotient.
* `IdeilProofs.Gui.Lower.snapH_mono`: the device pixel of a coordinate is monotone in it.
* `IdeilProofs.Gui.Lower.lowerChrome_balanced`: both parts of the lowered chrome are balanced.
* `IdeilProofs.Gui.Lower.parts_balanced`: the primitives of a lowered frame are balanced.
* `IdeilProofs.Gui.Lower.frame_bytes`: the bytes that `Store.frame` gives are the bytes of the
  store's parts.
* `IdeilProofs.Gui.Lower.frame_balanced`: the bytes that `Store.frame` gives are the bytes of a
  balanced list of primitives.
* `IdeilProofs.Gui.Lower.valid_empty`, `frame_valid`, `push_valid`, `chromeClear_valid`,
  `deco_valid`, `decoClear_valid`, `valid_of_layers`: every store that the backend makes keeps its
  cache valid.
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

/-! ### The bytes that the app sends -/

/-- The cache of `s` is valid: each value that it keeps is the bytes of the part lowered from the
layers that its key names. A kept chrome or decoration value has a generation at most that of its
layers, and when the generations are equal it is the bytes of those layers lowered. A kept canvas
value is the bytes of the tiles in its key lowered. -/
def Valid (s : Store) : Prop :=
  (∀ n g f v, s.chromeMemo.entry = some ((n, g, f), v) → n ≤ s.opsGen ∧
    (n = s.opsGen → v = (encode (lowerChrome g f s.ops).1, encode (lowerChrome g f s.ops).2))) ∧
  (∀ n g v, s.decoMemo.entry = some ((n, g), v) → n ≤ s.decoGen ∧
    (n = s.decoGen → v = encode (lowerDecos g s.decos))) ∧
  (∀ ts sh g v, s.tileMemo.entry = some ((ts, sh, g), v) → v = encode (lowerTiles g ts sh.1 sh.2))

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
  rcases m with ⟨_ | ⟨k, v⟩⟩
  · simp [Memo.get]
  · by_cases hk : (k == key) = true
    · have := eq_of_beq hk; subst this; simp [Memo.get]
    · simp [Memo.get, hk]

/-- The empty store is valid. -/
theorem valid_empty : Valid {} := by
  refine ⟨?_, ?_, ?_⟩ <;> intros <;> simp_all

/-- In a valid store, the chrome, decorations and canvas that `Store.frame` takes from its cache
or lowers are the bytes of the store's layers lowered. -/
private theorem frame_parts (s : Store) (g : Geom) (h : Valid s) :
    let c := s.chromeMemo.get (s.opsGen, g, s.faces) fun _ =>
      (encode (lowerChrome g s.faces s.ops).1, encode (lowerChrome g s.faces s.ops).2)
    c.1 = (encode (lowerChrome g s.faces s.ops).1, encode (lowerChrome g s.faces s.ops).2) ∧
      (s.decoMemo.get (s.decoGen, g) fun _ => encode (lowerDecos g s.decos)).1 =
        encode (lowerDecos g s.decos) ∧
      (s.tileMemo.get (s.tiles, s.shift, g) fun _ =>
        encode (lowerTiles g s.tiles s.shift.1 s.shift.2)).1 =
        encode (lowerTiles g s.tiles s.shift.1 s.shift.2) := by
  intro c
  obtain ⟨hc, hd, ht⟩ := h
  refine ⟨?_, ?_, ?_⟩
  · rcases (get_spec s.chromeMemo _ _).2 with e | e
    · exact e
    · exact (hc _ _ _ _ e).2 rfl
  · rcases (get_spec s.decoMemo _ _).2 with e | e
    · exact e
    · exact (hd _ _ _ e).2 rfl
  · rcases (get_spec s.tileMemo _ _).2 with e | e
    · exact e
    · exact ht _ _ _ _ e

/-- For every valid store `s` and geometry `g`, the bytes of `s.frame g` are the bytes of the
store's parts: `(s.frame g).1 = encode (s.parts g).prims`. -/
theorem frame_bytes (s : Store) (g : Geom) (h : Valid s) :
    (s.frame g).1 = encode (s.parts g).prims := by
  obtain ⟨hc, hd, ht⟩ := frame_parts s g h
  simp only [Store.frame, Store.parts, parts, Parts.prims, hc, hd, ht, encode_append]

/-- For every valid store `s` and geometry `g`, the store after `s.frame g` is valid. -/
theorem frame_valid (s : Store) (g : Geom) (h : Valid s) : Valid (s.frame g).2 := by
  obtain ⟨hc, hd, ht⟩ := frame_parts s g h
  have ec := (get_spec s.chromeMemo (s.opsGen, g, s.faces) fun _ =>
    (encode (lowerChrome g s.faces s.ops).1, encode (lowerChrome g s.faces s.ops).2)).1
  have ed := (get_spec s.decoMemo (s.decoGen, g) fun _ => encode (lowerDecos g s.decos)).1
  have et := (get_spec s.tileMemo (s.tiles, s.shift, g) fun _ =>
    encode (lowerTiles g s.tiles s.shift.1 s.shift.2)).1
  refine ⟨?_, ?_, ?_⟩
  · intro n g' f v e
    simp only [Store.frame, ec, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl, rfl⟩, rfl⟩ := e
    exact ⟨Nat.le_refl _, fun _ => hc⟩
  · intro n g' v e
    simp only [Store.frame, ed, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl⟩, rfl⟩ := e
    exact ⟨Nat.le_refl _, fun _ => hd⟩
  · intro ts sh g' v e
    simp only [Store.frame, et, Option.some.injEq, Prod.mk.injEq] at e
    obtain ⟨⟨rfl, rfl, rfl⟩, rfl⟩ := e
    exact ht

/-- For every valid store `s` and op `op`, `s.push op` is valid. -/
theorem push_valid (s : Store) (op : PxOp) (h : Valid s) : Valid (s.push op) := by
  obtain ⟨hc, hd, ht⟩ := h
  unfold Store.push
  dsimp only
  split
  · exact ⟨hc, hd, ht⟩
  · refine ⟨fun n g f v e => ?_, hd, ht⟩
    have := (hc n g f v e).1
    exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp; omega)⟩

/-- For every valid store `s`, `s.chromeClear` is valid. -/
theorem chromeClear_valid (s : Store) (h : Valid s) : Valid s.chromeClear := by
  obtain ⟨hc, hd, ht⟩ := h
  refine ⟨fun n g f v e => ?_, hd, ht⟩
  have := (hc n g f v e).1
  exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp [Store.chromeClear]; omega)⟩

/-- For every valid store `s` and decoration `d`, `s.deco d` is valid. -/
theorem deco_valid (s : Store) (d : DecoOp) (h : Valid s) : Valid (s.deco d) := by
  obtain ⟨hc, hd, ht⟩ := h
  unfold Store.deco
  split
  · exact ⟨hc, hd, ht⟩
  · refine ⟨hc, fun n g v e => ?_, ht⟩
    have := (hd n g v e).1
    exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp; omega)⟩

/-- For every valid store `s`, `s.decoClear` is valid. -/
theorem decoClear_valid (s : Store) (h : Valid s) : Valid s.decoClear := by
  obtain ⟨hc, hd, ht⟩ := h
  refine ⟨hc, fun n g v e => ?_, ht⟩
  have := (hd n g v e).1
  exact ⟨Nat.le_succ_of_le this, fun hn => absurd hn (by simp [Store.decoClear]; omega)⟩

/-- For every valid store `s`, a store `t` with the same chrome ops, decorations, generations and
caches as `s` is valid: a change of the tiles, the shift, the cursor, its color or the faces (as
`withStore`, `Store.begin` and the backend make) keeps a store valid. -/
theorem valid_of_layers (s t : Store) (h : Valid s) (hops : t.ops = s.ops)
    (hgen : t.opsGen = s.opsGen) (hds : t.decos = s.decos) (hdg : t.decoGen = s.decoGen)
    (hc : t.chromeMemo = s.chromeMemo) (hd : t.decoMemo = s.decoMemo)
    (ht : t.tileMemo = s.tileMemo) : Valid t := by
  unfold Valid
  rw [hops, hgen, hds, hdg, hc, hd, ht]
  exact h

/-- For every valid store `s` and geometry `g`, the bytes of `s.frame g` are the bytes of a
balanced list of primitives: `(s.frame g).1 = encode ps` with `balanced ps.toList`. -/
theorem frame_balanced (s : Store) (g : Geom) (h : Valid s) :
    ∃ ps : Array Prim, (s.frame g).1 = encode ps ∧ balanced ps.toList :=
  ⟨_, frame_bytes s g h, parts_balanced ..⟩

/-- The hypothesis of `frame_bytes` can be met: a store with one op pushed, after one frame, is
valid. -/
example : Valid ((({} : Store).push (.rule 0 0 100 100 0)).frame {}).2 :=
  frame_valid _ _ (push_valid _ _ valid_empty)

end IdeilProofs.Gui.Lower
