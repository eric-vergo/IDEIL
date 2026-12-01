/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap

/-!
# The mask store, modelled

Pure (but for `last`). The GUI keeps the formulas' path masks in a store in C
(`c/ideil_gui_imgmem.c`): a mask is put under its key, the least recently used masks are evicted
while the store would hold more than `capBytes` bytes or `entries` masks, and a mask larger than
`maskMaxBytes` (or without pixels, or with a key longer than `keyMax` bytes) is refused. This is
that store as a Lean model read off the C source; the stub backend keeps its masks in it, so the
suites see eviction as the app does, and the sizes are checked against the C file's `#define`s
(`NENT`, `CAP`, `MASKMAX`).

## Main definitions

* `Store`, `Store.put`, `Store.has`: the store and its two operations.
* `entries`, `capBytes`, `maskMaxBytes`, `keyMax`: its sizes.
* `last`: the backend's store as last read (the probe's `masks`).

## Implementation notes

Every put returns: a refused mask changes nothing but the count, and the eviction loop drops one
used mask a round, so it runs at most as many rounds as there are masks, after which the store is
empty and any mask within `maskMaxBytes` (below `capBytes`) fits.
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

/-- The store: each mask's bytes and last use, the bytes in all, the use clock, and the masks
evicted and refused since the start. -/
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

/-- The least recently used masks evicted while `n` more bytes would pass `capBytes`, at most
`fuel` of them. -/
def evictFor (st : Store) (n : Nat) : (fuel : Nat) → Store
  | 0 => st
  | fuel + 1 =>
    if st.bytes + n ≤ capBytes then st else
    match st.lru? with
    | some k => evictFor { st.drop k with evicted := st.evicted + 1 } n fuel
    | none => st

/-- `st` after a put of `n` bytes under `key` (`px`: it has pixels): refused (counted) without
pixels, over `maskMaxBytes` or with a key over `keyMax` bytes; else the old mask of that key
dropped, the least recently used ones evicted until it fits both caps, and stored. -/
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

/-- Whether mask `key` is held, and the store with its use noted when it is. -/
def has (st : Store) (key : String) : Bool × Store :=
  match st.ents[key]? with
  | some (n, _) =>
    (true, { st with ents := st.ents.insert key (n, st.tick + 1), tick := st.tick + 1 })
  | none => (false, st)

/-- The masks held, their bytes, and the masks evicted and refused (`Backend.memStats`). -/
def stats (st : Store) : Nat × Nat × Nat × Nat := (st.ents.size, st.bytes, st.evicted, st.refused)

end Store

/-- The backend's mask store as last read (`Backend.memStats`: masks, bytes, evicted, refused), by
the frame's mask fill and the script step `masks`; the probe's `masks`. -/
initialize last : IO.Ref (Nat × Nat × Nat × Nat) ← IO.mkRef (0, 0, 0, 0)

end IdeilGui.MaskStore
