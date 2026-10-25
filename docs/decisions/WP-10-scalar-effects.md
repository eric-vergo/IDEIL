# WP-10: writing memory effects in Lean's scalar subset (tokens, no closed terms)

## Problem

Lean's compiler treats every `@[extern]` function as pure. With bare `store64 : USize → UInt64 → Unit`:
- a store whose result is unused gets dead-code-eliminated;
- two `load64 a` calls with the same argument get CSE'd into one, even with a store between them;
- a `let` can float into a later `match` branch, which moves a load past a store.

We also found a fourth problem. A call whose arguments are all constants is hoisted into a
*closed term*: a `static` cell that a `lean_*_once(...)` call fills on first use. A first
version passed `let t : Tok := 0` inside `decRefCold`, and the emitted C cached
`ideil_mem_root(0)` and the first `load64` of the heap state in once-cells. That is a correctness
bug, because the cached load never sees later stores.

## Decision

- **Tokens.** Every intrinsic takes a token `t : USize`, and effects return a token. Code
  threads it, and a function's result carries its effects through `val t v` (an intrinsic that
  returns `v`, data-dependent on `t`). `seq t v` makes a token depend on a loaded value, and
  `register` uses it on its retry path. In the deletion loop the worklist head doubles as the
  token for the next field load, so two fields that name the same child see each other's
  decrement.
- **The token comes from C.** Every exported entry point takes the token as a parameter
  (`ideil_sys_alloc(t, sz)`), and the glue passes 0. No call has all-constant arguments, so
  nothing is hoisted. `scripts/sys-purity.sh` denies `*_once(` in function bodies so this
  regression cannot come back silently.
- **Constants are `@[inline]` literals.** Masks such as `0xFFFFFFFFFFFF0000` are written out.
  `~~~(kPage - 1)` became a once-cell in a probe.
- **Intrinsics are `static inline` in `c/ideil_mem.h`, force-included** (`moreLeancArgs :=
  #["-include", …]`) into the IdeilSys C. Lean's emitted declaration `uint64_t
  ideil_mem_load64(size_t, size_t);` comes after the static definition and inherits internal
  linkage (C11 6.2.2p5), so clang inlines each intrinsic into one instruction. A disassembly of
  `ideil_sys_alloc` shows plain `ldr`/`str`, a `casal` for the heap registry, and one TLS
  thunk call.
- **No libc headers.** Lean's bundled clang compiles with `-nostdinc` and a sysroot without libc
  headers, so the header declares `mmap`/`munmap` itself and uses `__builtin_memcpy`.

## Cost

The token parameters disappear after inlining (they are unused in C). The C compiler orders the
real memory operations itself, and the tokens only stop Lean's optimiser from reordering them.
