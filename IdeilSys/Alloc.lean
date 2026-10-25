import IdeilSys.Object
/-!
# IdeilSys.Alloc: size-class small-object allocator (WP-10, Step 3)

**Concurrency choice: thread-local heaps, no lock.** Each thread's heap state hangs off one
thread-local word (`ideil_rt_root`, the only C state). A free pushes the block onto the *freeing*
thread's list for its class. That is race-free because a list is only touched by its owner and a
page's header (its size class) is written once, when the page is carved, before any block of it
is handed out. Memory can migrate between threads and is never returned to the OS (except large
objects); a full runtime would add remote-free queues.

**Layout.**
* Pages are 64 KiB, aligned to 64 KiB, carved from 4 MiB `mmap` chunks. Word 0 of a page is the
  block size of its class (a multiple of 8, never 0). Blocks start at page + 64.
* Size classes are every multiple of 8 up to 4096 (512 classes). Lean's small objects are
  multiples of 8 (`LEAN_OBJECT_SIZE_DELTA`), so a request is never rounded up by more than 7.
* Objects above 4096 bytes get their own `mmap` with a 64-byte header at a 64 KiB-aligned base:
  word 0 is 0 (the "large" marker), word 1 the raw mapping, word 2 its length.
* `free p` finds the header at `p &&& ~0xFFFF`; no size argument is needed (as for `mi_free`).

**Heap state** (one 64 KiB `mmap`, zero-filled by the kernel), offsets in bytes:
`0` chunk cursor, `8` chunk end, `16..` counters (see `stat`), `96` next heap in the global
list, `128 + 24*c` class `c`: free-list head, bump cursor, bump end.

Each new heap is pushed (CAS) onto a global list (`ideil_rt_heaps`) so `stat` can sum the
counters of every thread; nothing else reads another thread's heap.
-/
namespace IdeilSys.Alloc
open IdeilSys.Mem

@[inline] def pageMask : USize := 0xFFFFFFFFFFFF0000
@[inline] def pageSize : USize := 65536
@[inline] def chunkSize : USize := 4194304
@[inline] def maxSmall : USize := 4096

-- Counter offsets.
@[inline] def cAllocSmall : USize := 16
@[inline] def cAllocLarge : USize := 24
@[inline] def cFreeSmall : USize := 32
@[inline] def cFreeLarge : USize := 40
@[inline] def cDecRefCold : USize := 48
@[inline] def cDeleted : USize := 56
@[inline] def cLeaked : USize := 64
@[inline] def cPages : USize := 72
@[inline] def cChunks : USize := 80
@[inline] def cLeakedTags : USize := 88  -- bit (tag - 240) set per leaked kind

@[inline] def bump (t : Tok) (s off : USize) : Tok :=
  store64 t (s + off) (load64 t (s + off) + 1)

/-- Push heap `s` onto the global heap list (CAS retry loop). -/
partial def register (t : Tok) (s : USize) : Tok :=
  let g := heaps t
  let old := load64 t g
  let t := store64 t (s + 96) old
  if cas64 t g old s.toUInt64 == old then t else register (seq t old) s

def newState (t : Tok) (r : USize) : USize :=
  let s := mmap t pageSize
  let t := register t s
  val (storeW t r s) s

/-- This thread's heap state, created on first use. -/
@[inline] def state (t : Tok) : USize :=
  let r := root t
  let s := loadW t r
  if s != 0 then s else newState t r

/-- A fresh 64 KiB page, from the current chunk or a new one. -/
def takePage (t : Tok) (s : USize) : USize :=
  let cur := loadW t s
  let fin := loadW t (s + 8)
  if cur != 0 && cur + pageSize <= fin then
    let t := bump t s cPages
    val (storeW t s (cur + pageSize)) cur
  else
    let raw := mmap t (chunkSize + pageSize)
    let base := (raw + 65535) &&& pageMask
    let t := bump t s cChunks
    let t := bump t s cPages
    let t := storeW t s (base + pageSize)
    val (storeW t (s + 8) (base + chunkSize)) base

def allocLarge (t : Tok) (s sz : USize) : USize :=
  let len := (sz + 64 + pageSize + 65535) &&& pageMask
  let raw := mmap t len
  let base := (raw + 65535) &&& pageMask
  let t := store64 t base 0
  let t := storeW t (base + 8) raw
  let t := storeW t (base + 16) len
  let t := bump t s cAllocLarge
  val t (base + 64)

/-- Allocate `sz` bytes (8-byte aligned; 16-byte aligned for blocks whose size is a multiple of 16). -/
@[export ideil_sys_alloc]
def alloc (t : Tok) (sz : USize) : USize :=
  let s := state t
  let sz := if sz == 0 then 8 else (sz + 7) &&& 0xFFFFFFFFFFFFFFF8
  if sz > maxSmall then allocLarge t s sz else
  let c := s + 128 + (sz >>> (3 : USize)) * (24 : USize)
  let head := loadW t c
  let t := bump t s cAllocSmall
  if head != 0 then
    val (storeW t c (loadW t head)) head
  else
    let cur := loadW t (c + 8)
    if cur != 0 && cur + sz <= loadW t (c + 16) then
      val (storeW t (c + 8) (cur + sz)) cur
    else
      let page := takePage t s
      let t := store64 t page sz.toUInt64
      let t := storeW t (c + 8) (page + 64 + sz)
      val (storeW t (c + 16) (page + pageSize)) (page + 64)

/-- Free a block from `alloc`. Returns a token (C ignores it). -/
@[export ideil_sys_free]
def free (t : Tok) (p : USize) : USize :=
  if p == 0 then t else
  let s := state t
  let base := p &&& pageMask
  let sz := loadW t base
  if sz == 0 then
    let t := bump t s cFreeLarge
    munmap t (loadW t (base + 8)) (loadW t (base + 16))
  else
    let c := s + 128 + (sz >>> (3 : USize)) * (24 : USize)
    let t := storeW t p (loadW t c)
    let t := storeW t c p
    bump t s cFreeSmall

partial def sumStat (t : Tok) (h off : USize) (acc : UInt64) : UInt64 :=
  if h == 0 then acc else sumStat t (loadW t (h + 96)) off (acc + load64 t (h + off))

partial def orStat (t : Tok) (h off : USize) (acc : UInt64) : UInt64 :=
  if h == 0 then acc else orStat t (loadW t (h + 96)) off (acc ||| load64 t (h + off))

partial def countHeaps (t : Tok) (h : USize) (acc : UInt64) : UInt64 :=
  if h == 0 then acc else countHeaps t (loadW t (h + 96)) (acc + 1)

/-- Counter `i` summed over all threads' heaps (0 alloc small, 1 alloc large, 2 free small,
3 free large, 4 dec_ref_cold calls, 5 objects deleted, 6 objects leaked (unsupported tag),
7 pages, 8 chunks, 9 heaps, 10 leaked-kind mask: bit `tag - 240` per leaked tag, OR-ed).
Not synchronised with running threads: call it at exit. -/
@[export ideil_sys_stat]
def stat (t : Tok) (i : USize) : UInt64 :=
  let h := loadW t (heaps t)
  if i == 9 then countHeaps t h 0 else
  if i == 10 then orStat t h cLeakedTags 0 else sumStat t h ((16 : USize) + i * (8 : USize)) 0

end IdeilSys.Alloc
