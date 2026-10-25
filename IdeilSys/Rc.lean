import IdeilSys.Alloc
/-!
# IdeilSys.Rc: reference-count drop and the deletion loop (WP-10, Step 3)

`decRefCold` is `lean_dec_ref_cold` from `object.cpp`, in the scalar subset. It is reached when
the inline `lean_dec_ref` sees `rc <= 1` (and `rc != 0`). A dying object goes onto an intrusive
worklist threaded through header bytes 0..5 (the same packing as `set_next`), so deleting a deep
structure uses no stack.

Supported kinds: constructors (tags 0..243, `m_other` object fields), closures (fixed args),
arrays (boxed elements), scalar arrays and strings (no children), thunks (value, closure), refs
(value). Tasks, promises, MPZ and external objects are *not* freed: they are counted
(`stat 6`) and leaked. Freeing them needs finalizers or GMP, which this slice does not reach.
-/
namespace IdeilSys.Rc
open IdeilSys.Mem IdeilSys.Object IdeilSys.Alloc

/-- Drop one reference to child `c`; returns the new worklist head. -/
@[inline] def decChild (t : Tok) (todo c : USize) : USize :=
  if c == 0 || isScalar c then todo else
  let r := rc t c
  if rcSharedSt r then val (setRc t c (r - 1)) todo
  else if r == 1 then val (setNext t c todo) c
  else if neverFreed r then todo
  else if atomicAdd32 t c 1 == 0xFFFFFFFF then val (setNext t c todo) c
  else todo

/-- Drop the `n` object pointers stored from `p` on. -/
partial def decFields (todo p n : USize) : USize :=
  if n == 0 then todo else
  -- The previous worklist head is the token for the next field: each load is ordered after the
  -- previous child's update, so two fields naming the same child see each other's decrement.
  decFields (decChild todo todo (loadW todo p)) (p + 8) (n - 1)

/-- Delete `o` (rc already 0): drop its children, free it. Returns the worklist head. -/
def delCore (t : Tok) (o todo : USize) : USize :=
  let s := state t
  let k := tag t o
  let t := bump t s cDeleted
  if k <= maxCtorTag then
    let todo := decFields (val t todo) (o + ctorObjs) (other t o).toUSize
    val (free todo o) todo
  else if k == tagArray then
    let todo := decFields (val t todo) (o + arrayData) (loadW t (o + arraySize))
    val (free todo o) todo
  else if k == tagScalarArray || k == tagString then
    val (free t o) todo
  else if k == tagClosure then
    let todo := decFields (val t todo) (o + closureObjs) (load16 t (o + closureNumFixed)).toUSize
    val (free todo o) todo
  else if k == tagThunk then
    let todo := decChild t todo (loadW t (o + thunkValue))
    let todo := decChild todo todo (loadW todo (o + thunkClosure))
    val (free todo o) todo
  else if k == tagRef then
    let todo := decChild t todo (loadW t (o + refValue))
    val (free todo o) todo
  else
    let m := s + cLeakedTags
    let t := store64 t m (load64 t m ||| ((1 : UInt64) <<< (k - 240).toUInt64))
    val (bump t s cLeaked) todo

/-- Drain the worklist. -/
partial def drain (t : Tok) (todo : USize) : USize :=
  if todo == 0 then t else
  let next := getNext t todo
  drain t (delCore t todo next)

/-- `lean_dec_ref_cold`. Returns a token (C ignores it). -/
@[export ideil_sys_dec_ref_cold]
def decRefCold (t : Tok) (o : USize) : USize :=
  let t := bump t (state t) cDecRefCold
  let r := rc t o
  if r != 1 then
    if neverFreed r then t
    else if atomicAdd32 t o 1 != 0xFFFFFFFF then t
    else drain t (delCore t o 0)
  else drain t (delCore t o 0)

end IdeilSys.Rc
