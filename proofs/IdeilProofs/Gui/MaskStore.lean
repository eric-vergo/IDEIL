/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.MaskStore

/-!
# The texture stores' caps

These are properties of `IdeilGui.MaskStore.Store.put`, the put of the least-recently-used stores
that keep the masks of the formulas and the pictures of the window (`IdeilGui.Caches`). A put
evicts the least recently used textures until the new one fits, then stores it.

* When the store holds at most `maxBytes` bytes before a put, and a texture of at most `maxOne`
  bytes fits `maxBytes`, it holds at most `maxBytes` bytes after the put, whatever the size of the
  texture put (a larger one is refused).
* When the store holds at most `maxEntries` textures before a put, and `maxEntries` is not zero, it
  holds at most `maxEntries` textures after the put.

The bytes are the store's count (`bytes`); a put adds the size of the texture to it, and an
eviction takes the size of the evicted texture off it.

## Main statements

* `IdeilProofs.Gui.MaskStore.put_bytes_le`: a put keeps the store within its byte cap.
* `IdeilProofs.Gui.MaskStore.put_size_le`: a put keeps the store within its count cap.
-/

namespace IdeilProofs.Gui.MaskStore

open IdeilGui.MaskStore

/-- A put keeps the store within its byte cap: when `st.bytes ≤ st.maxBytes` and
`st.maxOne ≤ st.maxBytes`, then `(st.put key n px tex).bytes ≤ st.maxBytes`. -/
theorem put_bytes_le (st : Store) (key : String) (n : Nat) (px : Bool) (tex : UInt32)
    (hb : st.bytes ≤ st.maxBytes) (hone : st.maxOne ≤ st.maxBytes) :
    (st.put key n px tex).bytes ≤ st.maxBytes := by
  sorry

/-- A put keeps the store within its count cap: when `st.ents.size ≤ st.maxEntries` and
`0 < st.maxEntries`, then `(st.put key n px tex).ents.size ≤ st.maxEntries`. -/
theorem put_size_le (st : Store) (key : String) (n : Nat) (px : Bool) (tex : UInt32)
    (hs : st.ents.size ≤ st.maxEntries) (h0 : 0 < st.maxEntries) :
    (st.put key n px tex).ents.size ≤ st.maxEntries := by
  sorry

/-- The hypotheses of both theorems can be met: by the empty mask store and the empty picture
store, and so by every store that puts reach from them. -/
example : ({} : Store).bytes ≤ ({} : Store).maxBytes ∧ ({} : Store).maxOne ≤ ({} : Store).maxBytes ∧
    0 < ({} : Store).maxEntries ∧ pictures.bytes ≤ pictures.maxBytes ∧
    pictures.maxOne ≤ pictures.maxBytes ∧ 0 < pictures.maxEntries := by decide

end IdeilProofs.Gui.MaskStore
