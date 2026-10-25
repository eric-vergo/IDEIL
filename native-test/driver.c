/* WP-12 differential test driver (test code, not an IDE shim; see docs/PURITY.md, Step 4).
 * Calls each corpus function twice per argument tuple: c_fN (Lean's C backend, via
 * @[export c_fN]) and n_fN (ideil-native's arm64 code in corpus.o), and compares results.
 * Arguments: edge values (0, 1, 2^k-1, 2^k, 2^k+1, max) and a deterministic splitmix64 stream
 * scaled to random magnitudes. Bool arguments are masked to 0/1, the only values Lean passes. */
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>

#define U64 uint64_t
#define U32 uint32_t
#define U8 uint8_t
#define B uint8_t
#define USZ size_t
#define D(f, R, ...) R c_##f(__VA_ARGS__); R n_##f(__VA_ARGS__);
#define W1(f, A) static U64 w_##f(const U64 *a, int n) { \
  return n ? (U64)n_##f((A)a[0]) : (U64)c_##f((A)a[0]); }
#define W2(f, A, B2) static U64 w_##f(const U64 *a, int n) { \
  return n ? (U64)n_##f((A)a[0], (B2)a[1]) : (U64)c_##f((A)a[0], (B2)a[1]); }
#define W3(f, A, B2, C) static U64 w_##f(const U64 *a, int n) { \
  return n ? (U64)n_##f((A)a[0], (B2)a[1], (C)a[2]) : (U64)c_##f((A)a[0], (B2)a[1], (C)a[2]); }

D(f1, U64, U64, U64)  W2(f1, U64, U64)
D(f2, U64, U64)       W1(f2, U64)
D(f3, U64, U64)       W1(f3, U64)
D(f4, U64, U64)       W1(f4, U64)
D(f5, U64, U64, U64)  W2(f5, U64, U64)
D(f6, U64, U64, U64)  W2(f6, U64, U64)
D(f7, U64, U64, U64, U64) W3(f7, U64, U64, U64)
D(f8, U64, U64, U64, U64) W3(f8, U64, U64, U64)
D(f9, U64, U64, U64)  W2(f9, U64, U64)
D(f10, U64, U64)      W1(f10, U64)
D(f11, U64, U64, U64) W2(f11, U64, U64)
D(f12, U32, U32, U32) W2(f12, U32, U32)
D(f13, U8, U8, U8)    W2(f13, U8, U8)
D(f14, B, B, B, B)    W3(f14, B, B, B)
D(f15, U64, U64, U64) W2(f15, U64, U64)
D(f16, U64, U64, U64, U64) W3(f16, U64, U64, U64)
D(f17, U32, U32, U32) W2(f17, U32, U32)
D(f18, USZ, USZ, USZ) W2(f18, USZ, USZ)
D(f19, U64, U8, U64)  W2(f19, U8, U64)
D(f20, B, U64)        W1(f20, U64)

typedef struct { const char *name; U64 (*w)(const U64 *, int); int arity; U64 mask; } Fn;
static const Fn fns[] = {
  {"f1", w_f1, 2, ~0ull}, {"f2", w_f2, 1, ~0ull}, {"f3", w_f3, 1, ~0ull}, {"f4", w_f4, 1, ~0ull},
  {"f5", w_f5, 2, ~0ull}, {"f6", w_f6, 2, ~0ull}, {"f7", w_f7, 3, ~0ull}, {"f8", w_f8, 3, ~0ull},
  {"f9", w_f9, 2, ~0ull}, {"f10", w_f10, 1, ~0ull}, {"f11", w_f11, 2, ~0ull},
  {"f12", w_f12, 2, ~0ull}, {"f13", w_f13, 2, ~0ull}, {"f14", w_f14, 3, 1},
  {"f15", w_f15, 2, ~0ull}, {"f16", w_f16, 3, ~0ull}, {"f17", w_f17, 2, ~0ull},
  {"f18", w_f18, 2, ~0ull}, {"f19", w_f19, 2, ~0ull}, {"f20", w_f20, 1, ~0ull},
};

static U64 st = 0x9E3779B97F4A7C15ull;
static U64 rng(void) {  /* splitmix64 */
  U64 z = (st += 0x9E3779B97F4A7C15ull);
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
  return z ^ (z >> 31);
}

#define CASES 1000
int main(void) {
  U64 edge[32]; int ne = 0;
  edge[ne++] = 0; edge[ne++] = 1; edge[ne++] = 2; edge[ne++] = 3; edge[ne++] = 7; edge[ne++] = 10;
  int ks[] = {7, 8, 15, 16, 31, 32, 63};
  for (int i = 0; i < 7; i++) {
    U64 p = 1ull << ks[i];
    edge[ne++] = p - 1; edge[ne++] = p; edge[ne++] = p + 1;
  }
  edge[ne++] = ~0ull; edge[ne++] = ~0ull - 1;
  int nfn = (int)(sizeof fns / sizeof fns[0]), okc = 0;
  for (int f = 0; f < nfn; f++) {
    int bad = 0;
    for (int c = 0; c < CASES && !bad; c++) {
      U64 a[3];
      for (int j = 0; j < fns[f].arity; j++) {
        U64 v;
        /* first all edge pairs (args 0 and 1), then random mixes of edges and magnitudes */
        if (c < ne * ne && fns[f].arity >= 2 && j < 2) v = edge[j == 0 ? c / ne : c % ne];
        else if (c < ne) v = edge[c];
        else if (rng() % 4 == 0) v = edge[rng() % ne];
        else v = rng() >> (rng() % 64);
        a[j] = v & fns[f].mask;
      }
      U64 rc = fns[f].w(a, 0), rn = fns[f].w(a, 1);
      if (rc != rn) {
        printf("%s: MISMATCH at case %d args (", fns[f].name, c);
        for (int j = 0; j < fns[f].arity; j++) printf(j ? ", %llu" : "%llu", (unsigned long long)a[j]);
        printf("): c=%llu native=%llu\n", (unsigned long long)rc, (unsigned long long)rn);
        bad = 1;
      }
    }
    if (!bad) { printf("%s: ok (%d cases)\n", fns[f].name, CASES); okc++; }
  }
  printf("native: %d/%d functions match\n", okc, nfn);
  return okc == nfn ? 0 : 1;
}
