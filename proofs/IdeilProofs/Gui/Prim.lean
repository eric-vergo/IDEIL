/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Prim

/-!
# The encoding of the frame's primitives

These are properties of `IdeilGui.encode`, the bytes of a frame's primitives that the GUI sends to
the C side, of `IdeilGui.decode`, which reads them back in Lean, and of `IdeilGui.balanced`, the
rule that a list of primitives pops every clip that it pushes.

The encoder writes the bytes that the spec `Prim.bytes` gives, one primitive after the other. The
decoder gives back the primitives of those bytes, when every primitive has fewer than 2³² bytes of
its own (a count of them must fit in a word). It is not proved that the C side
(`c/ideil_gui_pxplay.c`) reads the bytes as `decode` does. This agreement is read from the source.

## Main statements

* `IdeilProofs.Gui.Prim.encode_data`: the bytes of `encode` are those of `Prim.bytes`, in order.
* `IdeilProofs.Gui.Prim.decode_encode`: `decode` gives back the primitives that `encode` wrote.
* `IdeilProofs.Gui.Prim.balanced_append`: two balanced lists one after the other are balanced.
-/

namespace IdeilProofs.Gui.Prim

open IdeilGui

/-- `readWord` reads back the word whose bytes `wordBytes` gives, and leaves the bytes after them. -/
private theorem readWord_wordBytes (w : UInt32) (r : List UInt8) :
    readWord (wordBytes w ++ r) = some (w, r) := by
  have hn : w.toNat < 2 ^ 32 := w.toNat_lt
  simp only [wordBytes, List.cons_append, List.nil_append, readWord, UInt32.toNat_toUInt8,
    UInt32.toNat_shiftRight, Nat.shiftRight_eq_div_pow]
  congr 2
  apply UInt32.toNat_inj.mp
  simp only [UInt32.toNat_ofNat', UInt32.reduceToNat, Nat.reduceMod, Nat.reducePow]
  omega

/-- `readWords` reads back as many words as were written. -/
private theorem readWords_flatMap (ws : List UInt32) (r : List UInt8) :
    readWords ws.length (ws.flatMap wordBytes ++ r) = some (ws, r) := by
  induction ws with
  | nil => rfl
  | cons w ws ih => simp [readWords, readWord_wordBytes, ih]

/-- `Prim.ofArgs` makes a primitive again from its code, its field words and its bytes. -/
private theorem ofArgs_spec (p : Prim) :
    Prim.ofArgs p.code p.args (if hasBytes p.code then p.str else #[]) = some p := by
  cases p <;> rfl

/-- A primitive has as many field words as its code's arity. -/
private theorem args_length (p : Prim) : p.args.length = arity p.code := by
  cases p <;> rfl

/-- `decodeOne` reads back one primitive whose bytes have fewer than 2³² bytes of its own. -/
private theorem decodeOne_bytes (p : Prim) (r : List UInt8) (h : p.str.size < 2 ^ 32) :
    decodeOne (p.bytes ++ r) = some (p, r) := by
  have hs : p.str.size.toUInt32.toNat = p.str.size := by
    simp only [Nat.toUInt32, UInt32.toNat_ofNat']; omega
  have key := ofArgs_spec p
  have rw' := readWords_flatMap p.args
  rw [args_length p] at rw'
  by_cases hb : hasBytes p.code
  · simp only [hb, ite_true] at key
    simp [decodeOne, Prim.bytes, hb, readWord_wordBytes, rw', readBytes, hs, key]
  · simp only [hb, ite_false, Bool.false_eq_true] at key
    simp [decodeOne, Prim.bytes, hb, readWord_wordBytes, rw', key]

/-- `putWord` appends the bytes of `wordBytes`. -/
private theorem putWord_data (b : ByteArray) (w : UInt32) :
    (putWord b w).data.toList = b.data.toList ++ wordBytes w := by
  simp [putWord, wordBytes]

/-- `putWord` over a list of words appends their bytes in order. -/
private theorem foldl_putWord (l : List UInt32) (b : ByteArray) :
    (l.foldl putWord b).data.toList = b.data.toList ++ l.flatMap wordBytes := by
  induction l generalizing b with
  | nil => simp
  | cons w l ih => simp [ih, putWord_data]

/-- `Prim.put` appends the bytes of `Prim.bytes`. -/
private theorem put_data (b : ByteArray) (p : Prim) :
    (p.put b).data.toList = b.data.toList ++ p.bytes := by
  unfold Prim.put Prim.bytes
  by_cases hb : hasBytes p.code
  · simp [hb, foldl_putWord, putWord_data]
  · simp [hb, foldl_putWord, putWord_data]

/-- `Prim.put` over a list of primitives appends their bytes in order. -/
private theorem foldl_put (l : List Prim) (b : ByteArray) :
    (l.foldl Prim.put b).data.toList = b.data.toList ++ l.flatMap Prim.bytes := by
  induction l generalizing b with
  | nil => simp
  | cons p l ih => simp [ih, put_data]

/-- The bytes of `encode ps` are the bytes `Prim.bytes` of each primitive of `ps`, in order:
`(encode ps).data.toList = ps.toList.flatMap Prim.bytes`. -/
theorem encode_data (ps : Array Prim) :
    (encode ps).data.toList = ps.toList.flatMap Prim.bytes := by
  rw [encode, ← Array.foldl_toList, foldl_put]
  simp [ByteArray.emptyWithCapacity]
  rfl

/-- The bytes of a primitive are not empty (its code comes first). -/
private theorem bytes_ne_nil (p : Prim) : ∃ x xs, p.bytes = x :: xs := by
  unfold Prim.bytes wordBytes
  exact ⟨_, _, rfl⟩

/-- `decodeList` reads back the primitives of their bytes with enough fuel. -/
private theorem decodeList_flatMap (ps : List Prim) (fuel : Nat) (hf : ps.length ≤ fuel)
    (h : ∀ p ∈ ps, p.str.size < 2 ^ 32) :
    decodeList fuel (ps.flatMap Prim.bytes) = some ps := by
  induction ps generalizing fuel with
  | nil => cases fuel <;> rfl
  | cons p ps ih =>
    obtain ⟨f, rfl⟩ : ∃ f, fuel = f + 1 := ⟨fuel - 1, by simp at hf; omega⟩
    obtain ⟨x, xs, hx⟩ := bytes_ne_nil p
    have hp : p.str.size < 2 ^ 32 := h p (by simp)
    have e : decodeList (f + 1) ((p :: ps).flatMap Prim.bytes) =
        (do
          let (q, r) ← decodeOne (p.bytes ++ ps.flatMap Prim.bytes)
          let qs ← decodeList f r
          return q :: qs) := by
      rw [List.flatMap_cons, hx]; rfl
    rw [e, decodeOne_bytes p _ hp]
    simp [ih f (by simp at hf; omega) (fun q hq => h q (by simp [hq]))]

/-- The bytes of a list of primitives are at least as many as the primitives. -/
private theorem length_le_flatMap (ps : List Prim) :
    ps.length ≤ (ps.flatMap Prim.bytes).length := by
  induction ps with
  | nil => simp
  | cons p ps ih =>
    obtain ⟨x, xs, hx⟩ := bytes_ne_nil p
    rw [List.flatMap_cons, List.length_append, hx, List.length_cons, List.length_cons]
    omega

/-- When each primitive of `ps` has fewer than 2³² bytes of its own (`p.str.size < 2 ^ 32`),
`decode (encode ps) = some ps`. -/
theorem decode_encode (ps : Array Prim) (h : ∀ p ∈ ps, p.str.size < 2 ^ 32) :
    decode (encode ps) = some ps := by
  have hs : (encode ps).size = (encode ps).data.toList.length := by
    rw [Array.length_toList]; rfl
  unfold decode
  rw [hs, encode_data, decodeList_flatMap ps.toList _ (length_le_flatMap _)
    (fun p hp => h p (by simpa using hp))]
  simp

/-- A list with text, a clip and a pop meets the hypothesis of `decode_encode`. -/
example : decode (encode #[.clipPush ⟨0, 0, 1, 1⟩, .text 0 0 13 400 0 0 #[65, 0], .clipPop]) =
    some #[.clipPush ⟨0, 0, 1, 1⟩, .text 0 0 13 400 0 0 #[65, 0], .clipPop] :=
  decode_encode _ (by decide)

/-- If `a` and `b` are balanced (`balanced a`, `balanced b`), then `balanced (a ++ b)`. -/
theorem balanced_append {a b : List Prim} (ha : balanced a) (hb : balanced b) :
    balanced (a ++ b) := by
  unfold balanced depthAfter at *
  rw [List.foldl_append, ha, hb]

end IdeilProofs.Gui.Prim
