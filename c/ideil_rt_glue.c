/* WP-10 link glue: binds the runtime's allocator entry points to the Lean-written IdeilSys
   exports. Linked only into rt-test's override build (rt-test/run.sh), never into the IDE.
   No policy here: each function forwards to Lean (token 0) and adapts the C signature.

   Lean 4.35.0 is built with LEAN_MIMALLOC, so the symbols the plan names (lean_alloc_small,
   lean_free_small) do not exist. The real entry points, and who reaches them:
     lean_alloc_small_object_core  compiled code + runtime, small objects <= 1024 bytes
     mi_malloc                     inline lean_alloc_small_object for 1024 < sz <= 4096, mpz limbs
     mi_free, mi_free_size         inline lean_free_small_object, object.cpp lean_dealloc, mpz
     lean_alloc_object, lean_free_object, lean_dec_ref_cold   object.cpp (weakened in our copy)
   rt-test/run.sh renames these definitions inside mimalloc.cpp.o (so mimalloc stays
   self-consistent) and weakens them inside object.cpp.o (so object.cpp's own calls bind here). */
#include <lean/lean.h>
#include <stdio.h>
#include <stdlib.h>

_Thread_local uint64_t ideil_rt_root;
uint64_t ideil_rt_heaps;

size_t ideil_sys_alloc(size_t t, size_t sz);
size_t ideil_sys_free(size_t t, size_t p);
size_t ideil_sys_dec_ref_cold(size_t t, size_t o);
uint64_t ideil_sys_stat(size_t t, size_t i);

static void *oom(void *p) {
  if (p == 0) lean_internal_panic_out_of_memory();
  return p;
}

lean_object *lean_alloc_small_object_core(unsigned sz) {
  lean_object *o = oom((void *)ideil_sys_alloc(0, sz));
  o->m_cs_sz = (uint16_t)sz;
  return o;
}

void *mi_malloc(size_t sz) { return (void *)ideil_sys_alloc(0, sz); }
void mi_free(void *p) { ideil_sys_free(0, (size_t)p); }
void mi_free_size(void *p, size_t sz) { (void)sz; ideil_sys_free(0, (size_t)p); }

lean_object *lean_alloc_object(size_t sz) {
  lean_object *o = oom((void *)ideil_sys_alloc(0, sz));
  o->m_cs_sz = 0;
  return o;
}

void lean_free_object(lean_object *o) { ideil_sys_free(0, (size_t)o); }
void lean_dec_ref_cold(lean_object *o) { ideil_sys_dec_ref_cold(0, (size_t)o); }

/* Debug counters, printed at exit to stderr so stdout stays comparable with the stock run. */
__attribute__((destructor)) static void ideil_rt_report(void) {
  static const char *names[] = {"alloc_small", "alloc_large", "free_small", "free_large",
                                "dec_ref_cold", "deleted", "leaked_unsupported", "pages", "chunks", "heaps",
                                "leaked_tag_mask(bit=tag-240)"};
  fprintf(stderr, "ideil-rt counters (all threads):");
  for (size_t i = 0; i < 11; i++)
    fprintf(stderr, " %s=%llu", names[i], (unsigned long long)ideil_sys_stat(0, i));
  fprintf(stderr, "\n");
}
