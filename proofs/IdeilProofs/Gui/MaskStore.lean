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

open IdeilGui.MaskStore Store

/-- A property that holds of the start and that each step keeps holds of a left fold. -/
private theorem foldl_inv {γ δ : Type} (P : δ → Prop) (g : δ → γ → δ) :
    ∀ (l : List γ) (d : δ), P d → (∀ d, ∀ p ∈ l, P d → P (g d p)) → P (l.foldl g d)
  | [], _, h, _ => h
  | p :: l, d, h, hf =>
    foldl_inv P g l _ (hf d p List.mem_cons_self h) fun d q hq => hf d q (List.mem_cons_of_mem _ hq)

/-- A map with a key is not empty. -/
private theorem size_pos_of_mem {m : Std.HashMap String Ent} {k : String} (h : k ∈ m) :
    0 < m.size := by
  have h1 : m.isEmpty = false := Std.HashMap.isEmpty_eq_false_iff_exists_mem.2 ⟨k, h⟩
  rw [Std.HashMap.isEmpty_eq_size_eq_zero] at h1
  simp at h1; omega

/-- The least recently used key of a map is a key of it. -/
private theorem lruOf_mem {ents : Std.HashMap String Ent} {k : String} (h : lruOf ents = some k) :
    k ∈ ents := by
  unfold lruOf at h
  rw [Std.HashMap.fold_eq_foldl_toList] at h
  obtain ⟨⟨k', t⟩, hd, hk⟩ := Option.map_eq_some_iff.1 h
  simp only at hk
  subst hk
  refine (foldl_inv (fun d : Option (String × Nat) => ∀ k t, d = some (k, t) → k ∈ ents) _
    ents.toList none (by simp) ?_) k' t hd
  intro d p hp ih k t hd
  have hpm : p.1 ∈ ents := by
    rw [Std.HashMap.mem_iff_isSome_getElem?, (Std.HashMap.mem_toList_iff_getElem?_eq_some).1 hp]
    rfl
  cases d with
  | none => simp only [Option.some.injEq, Prod.mk.injEq] at hd; exact hd.1 ▸ hpm
  | some b =>
    dsimp only at hd
    split at hd
    · simp only [Option.some.injEq, Prod.mk.injEq] at hd; exact hd.1 ▸ hpm
    · exact ih k t hd

/-- A map with a key has a least recently used key. -/
private theorem lruOf_isSome {ents : Std.HashMap String Ent} (h : 0 < ents.size) :
    (lruOf ents).isSome := by
  unfold lruOf
  rw [Std.HashMap.fold_eq_foldl_toList, Option.isSome_map]
  have hl : ents.toList ≠ [] := by
    intro he; have := Std.HashMap.length_toList (m := ents); rw [he] at this; simp at this; omega
  obtain ⟨p, l, hpl⟩ := List.exists_cons_of_ne_nil hl
  rw [hpl, List.foldl_cons]
  refine foldl_inv (fun d : Option (String × Nat) => d.isSome = true) _ l _ ?_ ?_
  · rfl
  · intro d q _ hd
    cases d with
    | none => rfl
    | some b => dsimp only; split <;> rfl

/-- `drop` keeps the caps. -/
private theorem drop_caps (st : Store) (k : String) :
    (st.drop k).maxBytes = st.maxBytes ∧ (st.drop k).maxEntries = st.maxEntries := by
  unfold drop; split <;> exact ⟨rfl, rfl⟩

/-- `drop` takes bytes and keys away only. -/
private theorem drop_le (st : Store) (k : String) :
    (st.drop k).bytes ≤ st.bytes ∧ (st.drop k).ents.size ≤ st.ents.size := by
  unfold drop; split
  · exact ⟨Nat.sub_le _ _, Std.HashMap.size_erase_le⟩
  · exact ⟨Nat.le_refl _, Nat.le_refl _⟩

/-- `drop` of a key of the store takes one key away. -/
private theorem drop_size_of_mem (st : Store) (k : String) (h : k ∈ st.ents) :
    (st.drop k).ents.size + 1 = st.ents.size := by
  have hs : 0 < st.ents.size := size_pos_of_mem h
  unfold drop; split
  · rw [Std.HashMap.size_erase]; simp only [h, ↓reduceIte]; omega
  · rename_i hn
    rw [Std.HashMap.mem_iff_isSome_getElem?, hn] at h; exact absurd h (by simp)

/-- `evictOne` keeps the caps. -/
private theorem evictOne_caps (st : Store) :
    st.evictOne.maxBytes = st.maxBytes ∧ st.evictOne.maxEntries = st.maxEntries := by
  unfold evictOne; split
  · exact drop_caps st _
  · exact ⟨rfl, rfl⟩

/-- `evictOne` takes bytes and keys away only. -/
private theorem evictOne_le (st : Store) :
    st.evictOne.bytes ≤ st.bytes ∧ st.evictOne.ents.size ≤ st.ents.size := by
  unfold evictOne; split
  · exact drop_le st _
  · exact ⟨Nat.zero_le _, Nat.le_refl _⟩

/-- `evictOne` of a store with a key takes one key away. -/
private theorem evictOne_size (st : Store) (h : 0 < st.ents.size) :
    st.evictOne.ents.size + 1 = st.ents.size := by
  obtain ⟨k, hk⟩ := Option.isSome_iff_exists.1 (lruOf_isSome h)
  unfold evictOne lru?; rw [hk]
  exact drop_size_of_mem st k (lruOf_mem hk)

/-- `evictFor` keeps the caps. -/
private theorem evictFor_caps (st : Store) (n fuel : Nat) :
    (st.evictFor n fuel).maxBytes = st.maxBytes ∧
      (st.evictFor n fuel).maxEntries = st.maxEntries := by
  induction fuel generalizing st with
  | zero => exact ⟨rfl, rfl⟩
  | succ f ih =>
    unfold evictFor; split
    · exact ⟨rfl, rfl⟩
    · rw [(ih _).1, (ih _).2]; exact evictOne_caps st

/-- `evictFor` takes keys away only. -/
private theorem evictFor_size_le (st : Store) (n fuel : Nat) :
    (st.evictFor n fuel).ents.size ≤ st.ents.size := by
  induction fuel generalizing st with
  | zero => exact Nat.le_refl _
  | succ f ih =>
    unfold evictFor; split
    · exact Nat.le_refl _
    · exact Nat.le_trans (ih _) (evictOne_le st).2

/-- `evictFor` returns a store that has room for `n` more bytes unchanged. -/
private theorem evictFor_of_fits (st : Store) (n fuel : Nat) (h : st.bytes + n ≤ st.maxBytes) :
    st.evictFor n fuel = st := by
  cases fuel with
  | zero => rfl
  | succ f => unfold evictFor; simp only [h, ↓reduceIte]

/-- With a round more than the store has keys, `evictFor` makes room for `n ≤ maxBytes` bytes. -/
private theorem evictFor_fits (st : Store) (n fuel : Nat) (hn : n ≤ st.maxBytes)
    (hf : st.ents.size + 1 ≤ fuel) : (st.evictFor n fuel).bytes + n ≤ st.maxBytes := by
  induction fuel generalizing st with
  | zero => omega
  | succ f ih =>
    unfold evictFor; split
    · assumption
    · rename_i hb
      have hc := evictOne_caps st
      by_cases hs : 0 < st.ents.size
      · have := evictOne_size st hs
        rw [← hc.1]; exact ih _ (by rw [hc.1]; exact hn) (by omega)
      · have h0 : st.lru? = none := by
          unfold lru?; cases hl : lruOf st.ents with
          | none => rfl
          | some k => exact absurd (size_pos_of_mem (lruOf_mem hl)) hs
        have hz : st.evictOne.bytes = 0 := by unfold evictOne; rw [h0]
        rw [evictFor_of_fits _ _ _ (by rw [hz, hc.1]; omega), hz]; omega

/-- A put keeps the store within its byte cap: when `st.bytes ≤ st.maxBytes` and
`st.maxOne ≤ st.maxBytes`, then `(st.put key n px tex).bytes ≤ st.maxBytes`. -/
theorem put_bytes_le (st : Store) (key : String) (n : Nat) (px : Bool) (tex : UInt32)
    (hb : st.bytes ≤ st.maxBytes) (hone : st.maxOne ≤ st.maxBytes) :
    (st.put key n px tex).bytes ≤ st.maxBytes := by
  unfold put
  split
  · exact hb
  · rename_i hc
    have hn : n ≤ st.maxOne := by simp at hc; omega
    have h1 := drop_caps st key
    have h2 := evictFor_fits (st.drop key) n ((st.drop key).ents.size + 1) (by omega)
      (Nat.le_refl _)
    have h3 := evictFor_caps (st.drop key) n ((st.drop key).ents.size + 1)
    dsimp only
    split
    · omega
    · have := (evictOne_le ((st.drop key).evictFor n ((st.drop key).ents.size + 1))).1
      omega

/-- A put keeps the store within its count cap: when `st.ents.size ≤ st.maxEntries` and
`0 < st.maxEntries`, then `(st.put key n px tex).ents.size ≤ st.maxEntries`. -/
theorem put_size_le (st : Store) (key : String) (n : Nat) (px : Bool) (tex : UInt32)
    (hs : st.ents.size ≤ st.maxEntries) (h0 : 0 < st.maxEntries) :
    (st.put key n px tex).ents.size ≤ st.maxEntries := by
  unfold put
  split
  · exact hs
  · have h1 := drop_caps st key
    have h1' := (drop_le st key).2
    have h2 := evictFor_size_le (st.drop key) n ((st.drop key).ents.size + 1)
    have h3 := evictFor_caps (st.drop key) n ((st.drop key).ents.size + 1)
    dsimp only
    split
    · rename_i hlt
      exact Nat.le_trans Std.HashMap.size_insert_le (by omega)
    · rename_i hge
      have := evictOne_size ((st.drop key).evictFor n ((st.drop key).ents.size + 1)) (by omega)
      exact Nat.le_trans Std.HashMap.size_insert_le (by omega)

/-- The hypotheses of both theorems can be met: by the empty mask store and the empty picture
store, and so by every store that puts reach from them. -/
example : ({} : Store).bytes ≤ ({} : Store).maxBytes ∧
    ({} : Store).maxOne ≤ ({} : Store).maxBytes ∧ 0 < ({} : Store).maxEntries ∧
    pictures.bytes ≤ pictures.maxBytes ∧
    pictures.maxOne ≤ pictures.maxBytes ∧ 0 < pictures.maxEntries := by decide

end IdeilProofs.Gui.MaskStore
