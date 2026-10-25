# WP-10: how the Lean allocator replaces the runtime's (link-time override)

**Outcome: the override works.** The plan's fallback (a standalone binary that calls our
allocator directly) was not needed. One compiled `rt-test` object is linked twice, and in the
second binary every allocation and every `lean_dec_ref_cold` goes through `IdeilSys`.

## 1. The plan's symbol names do not exist in 4.35.0

The toolchain's `include/lean/config.h` defines `LEAN_MIMALLOC`. With it, `lean.h` has no
`lean_alloc_small` and no `lean_free_small`. The real entry points are listed below, read from
`lean.h`, `src/runtime/object.cpp` and `src/runtime/mimalloc.cpp` at tag v4.35.0, and from
`nm` on `libleanrt.a`:

| Symbol | Defined in | Reached from |
|---|---|---|
| `lean_alloc_small_object_core(unsigned)` | `mimalloc.cpp.o` | inline `lean_alloc_small_object` (sizes up to `MI_SMALL_SIZE_MAX`, 1024 bytes): every ctor, thunk, ref and external object, in compiled code and in the runtime |
| `mi_malloc(size_t)` | `mimalloc.cpp.o` | inline `lean_alloc_small_object` for 1024 < size <= 4096; `object.cpp` `lean_alloc_object`; `mpz.cpp` limbs |
| `mi_free(void*)` | `mimalloc.cpp.o` | inline `lean_free_small_object`, everywhere |
| `mi_free_size(void*, size_t)` | `mimalloc.cpp.o` | `object.cpp` `lean_dealloc` (arrays, strings, closures, sarrays); `mpz.cpp` |
| `lean_alloc_object`, `lean_free_object`, `lean_dec_ref_cold` | `object.cpp.o` | compiled code (`lean_alloc_array`, `lean_alloc_string`, `lean_free_object` on failed reuse, inline `lean_dec_ref`) and `object.cpp` itself |

We override all seven. Covering the five names in the plan would not be enough: compiled code
frees small objects with an inline `mi_free`, and those blocks would then go to a free list
other than the one they came from.

## 2. Lake links executables statically on macOS

`.lake/build/bin/rt-test.rsp` shows that Lake links with `-fuse-ld=lld` against the static
`libleanrt.a`, `libInit.a` and the other toolchain archives, not against `libleanshared.dylib`
(`otool -L` lists only libc++ and libSystem). So dyld interposition is not needed. The
static-archive route works:

1. `llvm-ar x` the toolchain's `libleanrt.a` into `.lake/build/rt-test/rt/`.
2. In `mimalloc.cpp.o`, run `llvm-objcopy --redefine-sym` to rename
   `lean_alloc_small_object_core`, `mi_malloc`, `mi_free` and `mi_free_size` to `*_stock`.
   This renames both the definitions and mimalloc's internal references, so mimalloc stays
   self-consistent for its own bookkeeping. The member still has to be linked because it
   defines `lean_g_tls`, which the heartbeat code uses.
3. In `object.cpp.o`, run `llvm-objcopy --weaken-symbol` on `lean_alloc_object`,
   `lean_free_object` and `lean_dec_ref_cold`. We weaken here instead of renaming because
   `object.cpp` calls `lean_dec_ref_cold` itself (50 relocations, from `otool -rv`). A weak
   definition loses to our strong one, so those internal calls bind to the glue as well. If
   we renamed the symbol, they would go to the stock deletion loop.
4. Re-archive with `llvm-ar rcs` into `.lake/build/rt-test/libleanrt.a`, and link with our
   `-L` ahead of the toolchain's. The other flags are Lake's (from the `.rsp` file).

`c/ideil_rt_glue.c` (58 lines) defines the seven symbols. Each one forwards to an
`ideil_sys_*` export with token 0.

Tool: `llvm-objcopy` comes from Homebrew LLVM (`/opt/homebrew/opt/llvm/bin`, already on PATH
through `scripts/env.sh` for WP-12). The toolchain ships `llvm-ar` but no `llvm-objcopy`.
`run.sh` stops with a clear message if it is missing.

## 3. Evidence that the call sites go through our code

- **Linker:** `nm` on the override binary is printed by `run.sh`. `*_stock` definitions that
  nothing references are dead-stripped (`-Wl,-dead_strip`): `lean_alloc_small_object_core_stock`,
  `mi_malloc_stock` and `mi_free_size_stock` are absent. `mi_free_stock` survives only because
  mimalloc's own code (realloc, heap teardown) references it, and nothing outside mimalloc can
  name it. Each overridden name has exactly one definition in the binary, and it is ours.
- **Counters:** Lean-side counters, summed over every thread's heap, are printed at exit. For
  the default workload they are 2.94M small allocations, 2.94M small frees, 358 large
  allocations and 358 large frees, 1.07M `lean_dec_ref_cold` calls and 2.74M objects deleted
  by the Lean loop. That is millions of calls, so the hot path really goes through our code.
  The roughly 3k blocks still live at exit are persistent and closed-term objects plus
  whatever is live when `main` returns.
- **Output:** stdout is byte-identical to the stock run at workload scales 1, 2 and 4.

## 4. Deviations inside the glue

- The heartbeat increment that the stock `lean_alloc_small_object_core` performs
  (`lean_g_tls.heartbeat++`) is dropped. Heartbeats only matter for elaboration
  `maxHeartbeats` limits. A full runtime would need an intrinsic for it.
- `mi_free_size` ignores its size argument. The page header gives the size.
- MPZ, Task, Promise and External objects reaching the Lean deletion loop are counted and
  leaked, not freed (see `IdeilSys/Rc.lean`). In the workload this is 4–5 MPZ objects
  (`leaked_tag_mask` = bit 10, i.e. tag 250).
