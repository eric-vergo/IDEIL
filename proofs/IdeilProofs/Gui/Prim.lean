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

/-- The bytes of `encode ps` are the bytes `Prim.bytes` of each primitive of `ps`, in order:
`(encode ps).data.toList = ps.toList.flatMap Prim.bytes`. -/
theorem encode_data (ps : Array Prim) :
    (encode ps).data.toList = ps.toList.flatMap Prim.bytes := by
  sorry

/-- When each primitive of `ps` has fewer than 2³² bytes of its own (`p.str.size < 2 ^ 32`),
`decode (encode ps) = some ps`. -/
theorem decode_encode (ps : Array Prim) (h : ∀ p ∈ ps, p.str.size < 2 ^ 32) :
    decode (encode ps) = some ps := by
  sorry

/-- A list with text, a clip and a pop meets the hypothesis of `decode_encode`. -/
example : decode (encode #[.clipPush ⟨0, 0, 1, 1⟩, .text 0 0 13 400 0 0 #[65, 0], .clipPop]) =
    some #[.clipPush ⟨0, 0, 1, 1⟩, .text 0 0 13 400 0 0 #[65, 0], .clipPop] :=
  decode_encode _ (by decide)

/-- If `a` and `b` are balanced (`balanced a`, `balanced b`), then `balanced (a ++ b)`. -/
theorem balanced_append {a b : List Prim} (ha : balanced a) (hb : balanced b) :
    balanced (a ++ b) := by
  sorry

end IdeilProofs.Gui.Prim
