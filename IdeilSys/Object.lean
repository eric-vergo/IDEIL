import IdeilSys.Mem
/-!
# IdeilSys.Object: Lean object header layout (WP-10, Step 3)

Mirrors `lean_object` in the 4.35.0 `lean.h` on a 64-bit little-endian machine:

| offset | field     | width | meaning                                              |
|--------|-----------|-------|------------------------------------------------------|
| 0      | `m_rc`    | i32   | >0 single-threaded, <0 multi-threaded, 0 persistent  |
| 4      | `m_cs_sz` | u16   | small-object size (the allocator writes it)          |
| 6      | `m_other` | u8    | ctor: number of object fields; sarray: element size  |
| 7      | `m_tag`   | u8    | ctor tag (<= 243) or one of the kind tags below      |

While an object waits on the deletion worklist, bytes 0..5 hold the next pointer (48 bits), as
in `object.cpp` (`set_next`/`get_next`); bytes 6..7 (`m_other`, `m_tag`) are preserved.

All helpers are `@[inline]` so no closed constant or global is emitted for them.
-/
namespace IdeilSys.Object
open IdeilSys.Mem

@[inline] def maxCtorTag : UInt8 := 243
@[inline] def tagPromise : UInt8 := 244
@[inline] def tagClosure : UInt8 := 245
@[inline] def tagArray : UInt8 := 246
@[inline] def tagStructArray : UInt8 := 247
@[inline] def tagScalarArray : UInt8 := 248
@[inline] def tagString : UInt8 := 249
@[inline] def tagMPZ : UInt8 := 250
@[inline] def tagThunk : UInt8 := 251
@[inline] def tagTask : UInt8 := 252
@[inline] def tagRef : UInt8 := 253
@[inline] def tagExternal : UInt8 := 254

@[inline] def rc (t : Tok) (o : USize) : UInt32 := load32 t o
@[inline] def setRc (t : Tok) (o : USize) (v : UInt32) : Tok := store32 t o v
@[inline] def setCsSz (t : Tok) (o : USize) (v : UInt16) : Tok := store16 t (o + 4) v
@[inline] def other (t : Tok) (o : USize) : UInt8 := load8 t (o + 6)
@[inline] def tag (t : Tok) (o : USize) : UInt8 := load8 t (o + 7)

/-- Boxed scalars have the low bit set and are not heap objects. -/
@[inline] def isScalar (p : USize) : Bool := p &&& 1 == 1

/-- `rc > 1` read as a signed 32-bit count. -/
@[inline] def rcSharedSt (r : UInt32) : Bool := r > 1 && r < 0x80000000

/-- `lean_is_never_freed`: persistent (`rc == 0`) or in the sticky band
(`(unsigned)rc <= (unsigned)LEAN_RC_STICKY_DROP`, `LEAN_RC_STICKY_DROP = INT_MIN + 0x20000000`). -/
@[inline] def neverFreed (r : UInt32) : Bool := r <= 0xA0000000

/-- Worklist link: bytes 0..5 of the header. -/
@[inline] def getNext (t : Tok) (o : USize) : USize :=
  (load64 t o &&& 0x0000FFFFFFFFFFFF).toUSize

/-- `set_next`: keep bytes 6..7 (other, tag), overwrite bytes 0..5 with `n`. -/
@[inline] def setNext (t : Tok) (o : USize) (n : USize) : Tok :=
  let hi := load64 t o &&& 0xFFFF000000000000
  store64 t o (hi ||| n.toUInt64)

/-- Field layouts (byte offsets) used by the deletion loop. -/
@[inline] def ctorObjs : USize := 8          -- lean_ctor_obj_cptr
@[inline] def arraySize : USize := 8         -- m_size
@[inline] def arrayData : USize := 24        -- m_data
@[inline] def closureNumFixed : USize := 18  -- u16 m_num_fixed
@[inline] def closureObjs : USize := 24      -- m_objs
@[inline] def thunkValue : USize := 8
@[inline] def thunkClosure : USize := 16
@[inline] def refValue : USize := 8

end IdeilSys.Object
