/* IDEiL Step 3 memory intrinsics (WP-10). Force-included (-include) into the C that Lean emits
   for the IdeilSys modules, so each `@[extern]` declaration Lean writes binds to the static inline
   definition here and clang inlines it. Intrinsics only: no allocation policy lives in C.
   Every intrinsic takes and (for effects) returns a `size_t` token. Lean code threads the token
   so its compiler can neither drop a store (unused result) nor merge two loads (CSE). */
#pragma once
#include <stdint.h>
#include <stddef.h>
/* Lean's bundled clang compiles the emitted C with -nostdinc and no libc headers, so the two
   libc entry points are declared here (off_t is 64-bit on both targets). */
void *mmap(void *, size_t, int, int, int, int64_t);
int munmap(void *, size_t);
#define IDEIL_PROT_RW 3 /* PROT_READ | PROT_WRITE */
#ifdef __APPLE__
#define IDEIL_MAP_ANON_PRIVATE 0x1002 /* MAP_ANON | MAP_PRIVATE */
#else
#define IDEIL_MAP_ANON_PRIVATE 0x22
#endif

/* Two words defined in c/ideil_rt_glue.c: this thread's heap state, and the head of the global
   list of all heap states (for counters; pushed with CAS). */
extern _Thread_local uint64_t ideil_rt_root;
extern uint64_t ideil_rt_heaps;

static inline size_t ideil_mem_root(size_t t) { (void)t; return (size_t)&ideil_rt_root; }
static inline size_t ideil_mem_heaps(size_t t) { (void)t; return (size_t)&ideil_rt_heaps; }

static inline uint8_t ideil_mem_load8(size_t t, size_t a) { (void)t; return *(uint8_t *)a; }
static inline uint32_t ideil_mem_load32(size_t t, size_t a) { (void)t; return *(uint32_t *)a; }
static inline uint64_t ideil_mem_load64(size_t t, size_t a) { (void)t; return *(uint64_t *)a; }
static inline uint16_t ideil_mem_load16(size_t t, size_t a) { (void)t; return *(uint16_t *)a; }

static inline size_t ideil_mem_store8(size_t t, size_t a, uint8_t v) { *(uint8_t *)a = v; return t; }
static inline size_t ideil_mem_store16(size_t t, size_t a, uint16_t v) { *(uint16_t *)a = v; return t; }
static inline size_t ideil_mem_store32(size_t t, size_t a, uint32_t v) { *(uint32_t *)a = v; return t; }
static inline size_t ideil_mem_store64(size_t t, size_t a, uint64_t v) { *(uint64_t *)a = v; return t; }

/* Atomic fetch-add on a 32-bit word (acq_rel); returns the old value. Used for multi-threaded rc. */
static inline uint32_t ideil_mem_atomic_add32(size_t t, size_t a, uint32_t v) {
  (void)t;
  return __atomic_fetch_add((uint32_t *)a, v, __ATOMIC_ACQ_REL);
}

/* Compare-and-swap on a 64-bit word (acq_rel); returns the value seen before. */
static inline uint64_t ideil_mem_cas64(size_t t, size_t a, uint64_t expect, uint64_t v) {
  (void)t;
  __atomic_compare_exchange_n((uint64_t *)a, &expect, v, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
  return expect;
}

/* Fresh anonymous read/write pages; returns 0 on failure. */
static inline size_t ideil_mem_mmap(size_t t, size_t len) {
  (void)t;
  void *p = mmap(0, len, IDEIL_PROT_RW, IDEIL_MAP_ANON_PRIVATE, -1, 0);
  return p == (void *)-1 ? 0 : (size_t)p;
}

static inline size_t ideil_mem_munmap(size_t t, size_t a, size_t len) {
  munmap((void *)a, len);
  return t;
}

static inline size_t ideil_mem_memcpy(size_t t, size_t dst, size_t src, size_t n) {
  __builtin_memcpy((void *)dst, (const void *)src, n);
  return t;
}

/* Joins a value into the token: the result depends on `v`, so any later store that consumes the
   token is ordered after the load that produced `v`. */
static inline size_t ideil_mem_seq(size_t t, uint64_t v) { (void)v; return t; }
/* The reverse join: returns `v` with a dependency on `t`, so effects behind `t` stay live. */
static inline size_t ideil_mem_val(size_t t, size_t v) { (void)t; return v; }
