/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap

/-!
# The mask store, modeled

Pure (other than `last`). The GUI keeps the path masks of the formulas in a store in C
(`c/ideil_gui_imgmem.c`). These are the rules of that store:

* a mask is put under its key;
* the least recently used masks are evicted when the store holds more than `capBytes` bytes or
  `entries` masks;
* a mask larger than `maskMaxBytes` is refused, and so is a mask without pixels or with a key
  longer than `keyMax` bytes.

This module is that store as a Lean model, read off the C source. The stub backend keeps its masks
in it, so the suites see eviction as the app does. The sizes are checked against the `#define`s of
the C file (`NENT`, `CAP`, `MASKMAX`).

## Main definitions

* `Store`, `Store.put`, `Store.has`: the store and its two operations.
* `entries`, `capBytes`, `maskMaxBytes`, `keyMax`: its sizes.
* `last`: the store of the backend as last read (the `masks` of the probe).

## Implementation notes

Each put returns. A refused mask changes nothing other than the count. The eviction loop drops one
used mask in each round. Thus it runs at most as many rounds as there are masks. After that, the
store is empty, and any mask in `maskMaxBytes` (below `capBytes`) fits.
-/

namespace IdeilGui.MaskStore

/-- The most masks the store holds (`NENT`). -/
def entries : Nat := 2048

/-- The most bytes the store holds (`CAP`, 64 MiB). -/
def capBytes : Nat := 67108864

/-- The largest mask the store takes, in bytes (`MASKMAX`, 16 MiB: 4 bytes a pixel). -/
def maskMaxBytes : Nat := 16777216

/-- The longest key the store takes, in bytes (an entry's key field holds 63 and the end). -/
def keyMax : Nat := 63

/-- The store: the bytes and last use of each mask, the bytes in total and the use clock. It also
has the masks evicted and refused after the start. -/
structure Store where
  /-- Key ↦ (bytes, the clock at its last put, test or draw). -/
  ents : Std.HashMap String (Nat × Nat) := {}
  /-- The bytes of the masks held. -/
  bytes : Nat := 0
  /-- The use clock. -/
  tick : Nat := 0
  /-- Masks evicted to make room. -/
  evicted : Nat := 0
  /-- Masks refused. -/
  refused : Nat := 0
deriving Inhabited

namespace Store

/-- The least recently used mask, if any. -/
def lru? (st : Store) : Option String :=
  (st.ents.fold (init := none) fun best k (_, t) => match best with
    | some (_, tb) => if t < tb then some (k, t) else best
    | none => some (k, t)).map (·.1)

/-- `st` without mask `k`. -/
def drop (st : Store) (k : String) : Store :=
  match st.ents[k]? with
  | some (n, _) => { st with ents := st.ents.erase k, bytes := st.bytes - n }
  | none => st

/-- The least recently used masks that are evicted when `n` more bytes go past `capBytes`, at most
`fuel` of them. -/
def evictFor (st : Store) (n : Nat) : (fuel : Nat) → Store
  | 0 => st
  | fuel + 1 =>
    if st.bytes + n ≤ capBytes then st else
    match st.lru? with
    | some k => evictFor { st.drop k with evicted := st.evicted + 1 } n fuel
    | none => st

/-- `st` after a put of `n` bytes under `key` (`px`: it has pixels). The put is refused (and
counted) without pixels, over `maskMaxBytes`, or with a key over `keyMax` bytes. Else the old mask
of that key is dropped. Then the least recently used masks are evicted until the mask fits both
caps, and the mask is stored. -/
def put (st : Store) (key : String) (n : Nat) (px : Bool := true) : Store :=
  if !px || n > maskMaxBytes || key.utf8ByteSize > keyMax then { st with refused := st.refused + 1 }
  else
    let st := (st.drop key).evictFor n st.ents.size
    let st := if st.ents.size < entries then st else
      match st.lru? with
      | some k => { st.drop k with evicted := st.evicted + 1 }
      | none => st
    { st with ents := st.ents.insert key (n, st.tick + 1), bytes := st.bytes + n,
              tick := st.tick + 1 }

/-- A flag that is true if mask `key` is held, and the store with its use noted when it is. -/
def has (st : Store) (key : String) : Bool × Store :=
  match st.ents[key]? with
  | some (n, _) =>
    (true, { st with ents := st.ents.insert key (n, st.tick + 1), tick := st.tick + 1 })
  | none => (false, st)

/-- The masks held, their bytes, and the masks evicted and refused (`Backend.memStats`). -/
def stats (st : Store) : Nat × Nat × Nat × Nat := (st.ents.size, st.bytes, st.evicted, st.refused)

end Store

/-- The mask store of the backend as last read (`Backend.memStats`: masks, bytes, evicted, refused).
The mask fill of the frame and the script step `masks` read it. These are the `masks` of the
probe. -/
initialize last : IO.Ref (Nat × Nat × Nat × Nat) ← IO.mkRef (0, 0, 0, 0)

end IdeilGui.MaskStore
