/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Pixel chrome: a store of drawing ops in window points (Lean's `ChromeOp`, packed by IdeilGui.Raylib; the
 * kinds and their replay in c/ideil_gui_pxplay.c), replaced when Lean's ops change and replayed every frame
 * inside ideil_gui_end's MAIN. Colours are 0xRRGGBBAA. The store and its text pool start at NOPS
 * ops and NPOOL bytes and double as a frame needs, up to MAXOPS and MAXPOOL (Lean's `Draw.opMax`, which a
 * composed frame stays within); an op that finds no room is dropped and counted (ideil_gui_px_stats). The
 * store is written by the Lean thread with no hand-off and read on the main thread only inside a job that
 * thread waits for (compose), so the two never meet. C: raylib's Rectangle, Vector2 and Color pass by value. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_gui.h"
typedef IdeilPxOp Op;
#define NOPS 4096
#define NPOOL 65536
#define MAXOPS 262144
#define MAXPOOL 16777216
static Op *g_ops; static int g_nops = 0, g_cap = 0, g_dropped = 0;
static char *g_pool; static int g_npool = 0, g_pcap = 0;
LEAN_EXPORT lean_obj_res ideil_gui_px_clear(lean_obj_arg w) {  /* empty the store, its pool and the count */
  g_nops = 0; g_npool = 0; g_dropped = 0; return lean_io_result_mk_ok(lean_box(0));
}
/* Room for one more op and `n` pool bytes, the store and the pool doubled as needed; 0 (the op counted as
 * dropped) past MAXOPS or MAXPOOL or when memory runs out. */
static int room(int n) {
  if (g_nops == g_cap) { Op *p = g_cap < MAXOPS ? realloc(g_ops, sizeof(Op) * (g_cap ? 2 * g_cap : NOPS)) : NULL;
    if (!p) return ++g_dropped, 0;
    g_ops = p; g_cap = g_cap ? 2 * g_cap : NOPS; }
  while (g_npool + n > g_pcap) { char *p = g_pcap < MAXPOOL ? realloc(g_pool, g_pcap ? 2 * g_pcap : NPOOL) : NULL;
    if (!p) return ++g_dropped, 0;
    g_pool = p; g_pcap = g_pcap ? 2 * g_pcap : NPOOL; }
  return 1;
}
/* The store for its replay: the ops (`*n` of them) and the pool. */
Op *ideil_gui_px_store(int *n, const char **pool) { *n = g_nops; *pool = g_pool; return g_ops; }
/* The store's ops, its pool bytes and the ops dropped since it was last cleared. */
LEAN_EXPORT lean_obj_res ideil_gui_px_stats(lean_obj_arg w) {
  lean_object *a = lean_array_push(lean_mk_empty_array(), lean_box_uint32((uint32_t)g_nops));
  a = lean_array_push(a, lean_box_uint32((uint32_t)g_npool));
  return lean_io_result_mk_ok(lean_array_push(a, lean_box_uint32((uint32_t)g_dropped)));
}
/* Append one op (fields as above). */
LEAN_EXPORT lean_obj_res ideil_gui_px_op(uint32_t kind, uint32_t a, uint32_t b, uint32_t c, uint32_t d,
    uint32_t e, uint32_t f, uint32_t color, uint32_t s, lean_obj_arg w) {
  if (room(0)) g_ops[g_nops++] = (Op){(uint8_t)kind, (int32_t)a, (int32_t)b, (int32_t)c, (int32_t)d,
    (int32_t)e, (int32_t)f, color, s};
  return lean_io_result_mk_ok(lean_box(0));
}
/* Append op `o` naming string `t`, copied into the pool (its offset in `s`); a string the pool could never
 * hold is dropped and counted before its length is taken as an int. */
static lean_obj_res named(Op o, b_lean_obj_arg str) {
  const char *t = lean_string_cstr(str); size_t n = strlen(t);
  if (n >= MAXPOOL) ++g_dropped;
  else if (room((int)n + 1)) { memcpy(g_pool + g_npool, t, n + 1); o.s = (uint32_t)g_npool; g_ops[g_nops++] = o;
    g_npool += (int)n + 1; }
  return lean_io_result_mk_ok(lean_box(0));
}
/* Append a text op: the UTF-8 text at (x, y) points, size in points, weight. */
LEAN_EXPORT lean_obj_res ideil_gui_px_text(uint32_t x, uint32_t y, b_lean_obj_arg text, uint32_t size,
    uint32_t weight, uint32_t color, lean_obj_arg w) { return named((Op){3, x, y, size, weight, 0, 0, color, 0}, text); }
/* Append an op naming a string: kind 9, the image file `path` stretched into (x, y, w, h) points; kind 14,
 * the mask keyed `path` at (x, y) hundredths of a point, tinted `color`. */
LEAN_EXPORT lean_obj_res ideil_gui_px_image(b_lean_obj_arg path, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, uint32_t kind, uint32_t color, lean_obj_arg wo) {
  return named((Op){(uint8_t)kind, x, y, w, h, 0, 0, color, 0}, path);
}
#endif
