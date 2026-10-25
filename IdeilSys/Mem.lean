/-!
# IdeilSys.Mem: memory intrinsics (WP-10, Step 3)

`@[extern]` bindings to the `static inline` intrinsics in `c/ideil_mem.h`, which Lake
force-includes into the C emitted for every `IdeilSys` module, so each call inlines to a single
load or store.

Every intrinsic takes a token `t : USize` and effectful ones return it. Lean's compiler treats
`@[extern]` functions as pure: an unused store result would be dropped and two loads with the
same arguments merged, and a call whose arguments are all constants is hoisted into a
once-initialised closed term (a cached `mmap` or load). So every exported entry point takes the
token as a parameter from its C caller (which passes 0), and threading the token through every effect stops both. Where a later
store must stay ordered after an earlier load of the same address and the store does not already
depend on the loaded value, `seq` joins the value into the token.
-/
namespace IdeilSys.Mem

/-- Token type: a plain machine word that carries effect ordering only. -/
abbrev Tok := USize

@[extern "ideil_mem_root"] opaque root (t : Tok) : USize
@[extern "ideil_mem_heaps"] opaque heaps (t : Tok) : USize
@[extern "ideil_mem_cas64"] opaque cas64 (t : Tok) (a : USize) (expect v : UInt64) : UInt64
@[extern "ideil_mem_load8"] opaque load8 (t : Tok) (a : USize) : UInt8
@[extern "ideil_mem_load16"] opaque load16 (t : Tok) (a : USize) : UInt16
@[extern "ideil_mem_load32"] opaque load32 (t : Tok) (a : USize) : UInt32
@[extern "ideil_mem_load64"] opaque load64 (t : Tok) (a : USize) : UInt64
@[extern "ideil_mem_store8"] opaque store8 (t : Tok) (a : USize) (v : UInt8) : Tok
@[extern "ideil_mem_store16"] opaque store16 (t : Tok) (a : USize) (v : UInt16) : Tok
@[extern "ideil_mem_store32"] opaque store32 (t : Tok) (a : USize) (v : UInt32) : Tok
@[extern "ideil_mem_store64"] opaque store64 (t : Tok) (a : USize) (v : UInt64) : Tok
@[extern "ideil_mem_atomic_add32"] opaque atomicAdd32 (t : Tok) (a : USize) (v : UInt32) : UInt32
@[extern "ideil_mem_mmap"] opaque mmap (t : Tok) (len : USize) : USize
@[extern "ideil_mem_munmap"] opaque munmap (t : Tok) (a : USize) (len : USize) : Tok
@[extern "ideil_mem_memcpy"] opaque memcpy (t : Tok) (dst src n : USize) : Tok
@[extern "ideil_mem_seq"] opaque seq (t : Tok) (v : UInt64) : Tok
/-- Returns `v`, keeping every effect behind `t` alive (a function's result must carry them). -/
@[extern "ideil_mem_val"] opaque val (t : Tok) (v : USize) : USize

/-- Word load as an address. -/
@[inline] def loadW (t : Tok) (a : USize) : USize := (load64 t a).toUSize
/-- Word store of an address. -/
@[inline] def storeW (t : Tok) (a : USize) (v : USize) : Tok := store64 t a v.toUInt64

end IdeilSys.Mem
