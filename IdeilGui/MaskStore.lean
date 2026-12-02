/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.TreeMap

/-!
# The texture stores

Pure (other than `last`). The GUI keeps the path masks of the formulas, and the pictures of the
image tabs and of the chrome, as native textures. A store of this module decides which of them are
kept. It holds the bytes and the last use of each texture by key, and the id of its texture
(`IdeilGui.TexCmd`). These are its rules:

* a texture is put under its key; an older texture under the same key is dropped;
* the least recently used textures are evicted when the store would hold more than `maxBytes`
  bytes or `maxEntries` textures;
* a texture larger than `maxOne` bytes is refused, and so is one without pixels or with a key
  longer than `maxKey` bytes.

The store of the masks has the sizes `entries`, `capBytes`, `maskMaxBytes` and `keyMax`. The store
of the pictures (`pictures`) holds at most `pictureEntries` pictures and does not count their
bytes. A put, a test (`has`) and a draw (`touch`) are uses. The ids of the textures of the dropped
entries collect in `freed`, and the code that keeps the store frees them (`IdeilGui.Caches`). The
stub backend keeps its masks in a store of this module too, so the suites see eviction as the app
does.

## Main definitions

* `Store`, `Store.put`, `Store.has`, `Store.touch`: a store and its operations.
* `entries`, `capBytes`, `maskMaxBytes`, `keyMax`, `pictures`: the sizes.
* `last`: the mask store of the backend as last read (the `masks` of the probe).

## Implementation notes

Each put returns. A refused texture changes nothing other than the count. The eviction loop drops
the least recently used texture in each round, and it has one round more than there are textures.
A store without textures holds no bytes. Thus, when a texture fits the byte cap of the store, the
store holds at most `maxBytes` bytes after its put (`IdeilProofs.Gui.MaskStore`).

The textures and their order of use are balanced trees. The stores live in a reference that threads
share, where every change copies what it changes: a use (a put, a test or a draw) copies one path
of each tree, and the least recently used texture is the first key of `order`, so no operation
reads every texture.
-/

namespace IdeilGui.MaskStore

/-- The most masks the store holds. -/
def entries : Nat := 2048

/-- The most bytes the mask store holds (64 MiB). -/
def capBytes : Nat := 67108864

/-- The largest mask the store takes, in bytes (16 MiB: 4 bytes a pixel). -/
def maskMaxBytes : Nat := 16777216

/-- The longest key of a mask, in bytes. -/
def keyMax : Nat := 63

/-- The most pictures the picture store holds. -/
def pictureEntries : Nat := 8

/-- One texture of a store: its bytes, the clock at its last use, and its texture id (0: none). -/
structure Ent where
  /-- The bytes that the texture counts. -/
  bytes : Nat
  /-- The clock at its last put, test or draw. -/
  tick : Nat
  /-- The texture id (`IdeilGui.TexCmd.Ids`); 0 when it has none. -/
  tex : UInt32 := 0
deriving Inhabited

/-- A store: its sizes, its textures by key, their keys in the order of their last use, the bytes
in total and the use clock. It also has the textures evicted and refused after the start, and the
ids and keys of the dropped textures that are not freed yet. -/
structure Store where
  /-- The most textures. -/
  maxEntries : Nat := entries
  /-- The most bytes. -/
  maxBytes : Nat := capBytes
  /-- The largest texture, in bytes. -/
  maxOne : Nat := maskMaxBytes
  /-- The longest key, in bytes. -/
  maxKey : Nat := keyMax
  /-- Key ↦ its texture. -/
  ents : Std.TreeMap String Ent := {}
  /-- The clock at a texture's last use ↦ its key: the least recently used texture first. -/
  order : Std.TreeMap Nat String := {}
  /-- The bytes of the textures held. -/
  bytes : Nat := 0
  /-- The use clock. -/
  tick : Nat := 0
  /-- Textures evicted to make room. -/
  evicted : Nat := 0
  /-- Textures refused. -/
  refused : Nat := 0
  /-- The ids and keys of the dropped textures, which the code that keeps the store frees. -/
  freed : Array (UInt32 × String) := #[]
deriving Inhabited

/-- The empty store of pictures: at most `pictureEntries` pictures, their bytes not counted, any
size, a key of at most 1023 bytes. -/
def pictures : Store :=
  { maxEntries := pictureEntries, maxBytes := 2 ^ 63, maxOne := 2 ^ 63, maxKey := 1023 }

namespace Store

/-- The least recently used texture, if any: the first key of `order`. When `order` does not name
a texture that the store holds, the first key of `ents` (the store's operations never make this
case). -/
def lru? (st : Store) : Option String :=
  match st.order.minKey? with
  | some t =>
    match st.order[t]? with
    | some k => if st.ents.contains k then some k else st.ents.minKey?
    | none => st.ents.minKey?
  | none => st.ents.minKey?

/-- `st` without texture `k` (its id and key added to `freed`). -/
def drop (st : Store) (k : String) : Store :=
  match st.ents[k]? with
  | some e =>
    { st with ents := st.ents.erase k, order := st.order.erase e.tick, bytes := st.bytes - e.bytes,
              freed := if e.tex == 0 then st.freed else st.freed.push (e.tex, k) }
  | none => st

/-- `st` after the least recently used texture is evicted. A store without textures holds no
bytes. -/
def evictOne (st : Store) : Store :=
  match st.lru? with
  | some k => { st.drop k with evicted := st.evicted + 1 }
  | none => { st with bytes := 0 }

/-- The least recently used textures evicted until `n` more bytes fit `maxBytes`, in at most `fuel`
rounds. -/
def evictFor (st : Store) (n : Nat) : (fuel : Nat) → Store
  | 0 => st
  | fuel + 1 => if st.bytes + n ≤ st.maxBytes then st else evictFor st.evictOne n fuel

/-- `st` after a put of `n` bytes under `key`, with texture id `tex` (`px`: it has pixels). The
put is refused (and counted) without pixels, over `maxOne`, or with a key over `maxKey` bytes.
Else the old texture of that key is dropped. Then the least recently used textures are evicted
until the new one fits both caps, and it is stored. -/
def put (st : Store) (key : String) (n : Nat) (px : Bool := true) (tex : UInt32 := 0) : Store :=
  if !px || n > st.maxOne || key.utf8ByteSize > st.maxKey then
    { st with refused := st.refused + 1 }
  else
    let st := st.drop key
    let st := st.evictFor n (st.ents.size + 1)
    let st := if st.ents.size < st.maxEntries then st else st.evictOne
    { st with ents := st.ents.insert key ⟨n, st.tick + 1, tex⟩,
              order := st.order.insert (st.tick + 1) key, bytes := st.bytes + n,
              tick := st.tick + 1 }

/-- A flag that is true if texture `key` is held, and the store with its use noted when it is. -/
def has (st : Store) (key : String) : Bool × Store :=
  match st.ents[key]? with
  | some e => (true, { st with ents := st.ents.insert key { e with tick := st.tick + 1 },
                               order := (st.order.erase e.tick).insert (st.tick + 1) key,
                               tick := st.tick + 1 })
  | none => (false, st)

/-- The store with a use of texture `key` noted (a draw), when it is held. -/
def touch (st : Store) (key : String) : Store := (st.has key).2

/-- The store with the bytes of `key` no longer counted: its texture could not be made. -/
def noBytes (st : Store) (key : String) : Store :=
  match st.ents[key]? with
  | some e =>
    { st with ents := st.ents.insert key { e with bytes := 0 }, bytes := st.bytes - e.bytes }
  | none => st

/-- The store with `freed` emptied, and the ids and keys that were in it. -/
def takeFreed (st : Store) : Array (UInt32 × String) × Store :=
  (st.freed, { st with freed := #[] })

/-- The textures held, their bytes, and the textures evicted and refused (`Backend.memStats`). -/
def stats (st : Store) : Nat × Nat × Nat × Nat := (st.ents.size, st.bytes, st.evicted, st.refused)

end Store

/-- The mask store of the backend as last read (`Backend.memStats`: masks, bytes, evicted, refused).
The mask fill of the frame and the script step `masks` read it. These are the `masks` of the
probe. -/
initialize last : IO.Ref (Nat × Nat × Nat × Nat) ← IO.mkRef (0, 0, 0, 0)

end IdeilGui.MaskStore
