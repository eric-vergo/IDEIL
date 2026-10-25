# Purity ledger

Everything IDEIL writes is Lean, except the C shims listed here. Each shim file must stay under 100 lines. Add a row when you add a function; remove it when a Lean replacement lands.

| File | Function | Why C | Lean caller | Replaceable by |
|---|---|---|---|---|
| c/ideil_term.c | ideil_term_enable_raw | tcsetattr has no Lean binding | Ideil.Term.Raw.enableRaw | step 3 syscall intrinsics |
| c/ideil_term.c | ideil_term_disable_raw | tcsetattr | Ideil.Term.Raw.disableRaw | same |
| c/ideil_term.c | ideil_term_win_size | ioctl TIOCGWINSZ | Ideil.Term.Raw.winSize | same |

Non-Lean components we depend on but did not write (accepted tradeoffs, see docs/research section 10): the Lean 4.35.0 toolchain's C++ runtime, kernel and IR interpreter; mimalloc; GMP; the bundled clang; the terminal emulator; con-leche/con-ron/nanoda binaries bundled with the toolchain.

## Step 3: IdeilSys

WP-10 runtime slice: a Lean allocator and `lean_dec_ref_cold` in the scalar subset (`IdeilSys/`). It is linked only into `rt-test`'s override build and never into the IDE. Line counts are total lines, with code lines (no comments, no blanks) in parentheses.

| File | Lines | Contents | Why C | Replaceable by |
|---|---|---|---|---|
| c/ideil_mem.h | 72 (47) | 18 `static inline` intrinsics: load/store of u8/u16/u32/u64, `atomic_add32`, `cas64`, `mmap`, `munmap`, `memcpy`, the token joins `seq`/`val`, and the addresses of the two state words | a raw memory access or syscall has no Lean binding | step 4 native backend emitting `ldr`/`str`/`svc` directly |
| c/ideil_rt_glue.c | 58 (37) | defines `ideil_rt_root` (thread-local) and `ideil_rt_heaps` (global); binds `lean_alloc_small_object_core`, `mi_malloc`, `mi_free`, `mi_free_size`, `lean_alloc_object`, `lean_free_object`, `lean_dec_ref_cold` to the `ideil_sys_*` exports (signature adapters with no logic, apart from the OOM panic and `m_cs_sz`); prints the debug counters at exit | the `lean.h`/mimalloc prototypes (`void*`, `unsigned`) cannot be declared from Lean's `@[export]` in a C file that includes `lean.h` | `@[export]` with exact C types (a Lean change), or the native backend |

What is Lean: all of the policy. Size classes, page carving, free lists, large objects, the thread-local heap registry (its CAS retry loop included), header decoding, the rc decrement and the worklist deletion loop are 212 code lines in `IdeilSys/{Mem,Object,Alloc,Rc}.lean`. The slice is **72% Lean by code lines** (212 of 296). The C is only intrinsics and adapters: the only branches are the OOM check and the counter print loop.

`scripts/sys-purity.sh` greps the emitted `.lake/build/ir/IdeilSys/*.c`. A function body may name only scalar primitives (`lean_{uint8,uint16,uint32,uint64,usize,bool}_*`). It denies `lean_alloc`, `lean_free`, `lean_inc`, `lean_dec`, `lean_box`, `lean_unbox`, `lean_mk_string`, `lean_nat_`, `lean_ctor_`, `lean_int_`, `lean_apply`, `lean_closure`, `lean_array`, `lean_string`, `lean_sarray`, `lean_io_`, `lean_mark_persistent` and once-cells. **Whitelisted:** the `*___boxed` wrappers, which Lean emits for every declaration for closures and the interpreter and which the glue never calls, and `initialize_IdeilSys*` module init, which the override binary never runs. `--self-test` checks that a planted violation is caught.

Still C++ under the slice: mimalloc itself (linked, but no Lean object passes through it), the rest of `libleanrt` (`object.cpp` array/string primitives, which now allocate through us; GMP; tasks; IO), and the finalizers for MPZ, Task, Promise and External objects, which the Lean deletion loop leaks instead of running.
