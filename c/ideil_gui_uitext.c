/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * UI text from CoreText glyphs, drawn glyph by glyph on whole device pixels with the same advances that the
 * measurement uses (Lean's `UiMetrics` is exact). The glyphs come from the atlas that Lean keeps
 * (IdeilGui.Atlas): this file holds the table that Lean's commands fill (code point and key to its page's
 * texture id, rectangle, offsets and advance), and on a glyph it does not hold, rasterises it (c/ideil_gui_ct.m:
 * one coverage mask per code point, size and weight) and asks Lean to place it: the drawing code's asks to the
 * Lean thread, for a glyph or a picture (c/ideil_gui_image.c), and their answers carried out. The
 * editor's cells (c/ideil_gui_monotext.c), the icons (c/ideil_gui_icons.c) and the sub-point glyphs use it too.
 * Main thread only. C: the table is C memory that the drawing code reads. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_gui.h"
typedef struct { float adv, asc, desc; int w, h, ox, oy; unsigned char *mask; } IdeilCtGlyph;
int ideil_ct_glyph(int cp, float pt, float k, int weight, int fid, IdeilCtGlyph *g);
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc);
IdeilRTex *ideil_gui_tex(int id); void ideil_gui_tex_exec(const unsigned char *p, size_t n);  /* _imgmem.c */
int ideil_gui_ask(void (^b)(void)); void ideil_gui_live_register(void (*fn)(void));  /* c/ideil_gui_main.c */
static lean_object *g_fn;  /* Lean's answer (IdeilGui.Caches.answer), run on the Lean thread only */
LEAN_EXPORT lean_obj_res ideil_gui_cache_serve(lean_obj_arg f, lean_obj_arg w) {  /* the answer, and its thread */
  if (g_fn) lean_dec(g_fn);
  g_fn = f; ideil_gui_live_register(NULL); return lean_io_result_mk_ok(lean_box(0)); }
/* Main thread, inside a job: Lean's answer to request `kind` (`req`, n bytes) carried out; 0 when the Lean
 * thread was not asked in time or failed. */
int ideil_gui_cache_ask(uint32_t kind, const void *req, size_t n) {
  __block unsigned char *ans = NULL; __block size_t na = 0; if (!g_fn) return 0;
  int ok = ideil_gui_ask(^{  /* the Lean thread: the answer's bytes copied, its objects released there */
    lean_object *q = lean_alloc_sarray(1, n, n); if (n) memcpy(lean_sarray_cptr(q), req, n);
    lean_inc(g_fn); lean_object *r = lean_apply_3(g_fn, lean_box_uint32(kind), q, lean_io_mk_world());
    if (lean_io_result_is_ok(r)) { lean_object *v = lean_io_result_get_value(r);
      na = lean_sarray_size(v); if ((ans = malloc(na + 1))) memcpy(ans, lean_sarray_cptr(v), na); }
    lean_dec(r); });
  if (ok && ans) ideil_gui_tex_exec(ans, na);
  free(ans); return ok && ans != NULL; }
#define NSLOT 16384  /* twice the glyphs Lean keeps (IdeilGui.Atlas.maxGlyphs) */
static IdeilGlyph g_ent[NSLOT]; static char g_used[NSLOT];
static IdeilGlyph g_none = {0, 0, -1, 0, 0, 0, 0, 0, 0, -1};  /* a glyph not drawn: no font, or Lean not asked */
static unsigned slot(int cp, int key) {  /* the slot of (cp, key): its entry, or the free slot where it goes */
  unsigned h = ((unsigned)cp * 2654435761u ^ (unsigned)key * 40503u) % NSLOT;
  while (g_used[h] && (g_ent[h].cp != cp || g_ent[h].key != key)) h = (h + 1) % NSLOT;
  return h; }
/* Lean's entry (the command's words: cp, key, texture id or 0, x, y, w, h, ox, oy, the advance's bits). */
void ideil_gui_glyph_put(const uint32_t *v) {
  unsigned i = slot((int)v[0], (int)v[1]); IdeilGlyph *e = &g_ent[i]; g_used[i] = 1;
  *e = (IdeilGlyph){(int)v[0], (int)v[1], v[2] ? (int)v[2] : -1, (int)v[3], (int)v[4], (int)v[5], (int)v[6],
    (int)v[7], (int)v[8], 0};
  memcpy(&e->adv, &v[9], 4); }
void ideil_gui_glyphs_clear(void) { memset(g_used, 0, sizeof g_used); }  /* every entry dropped */
/* The entry of `cp` in font `fid` (0 the UI font, 1 the editor's, 2 the Codicons, 3-31 glyph faces) at `size` device
 * pixels per em (quarter pixels for the glyph faces 3-31: a TeX formula's sizes) (`k` per point) and `weight`;
 * rasterised and placed by Lean on first use (the request: cp, key, found, the advance's bits, w, h, ox, oy, mask). */
IdeilGlyph *ideil_gui_glyph(int cp, int size, float k, int weight, int fid) {
  int key = (size * 4 + (weight >= 650 ? 2 : weight >= 500 ? 1 : 0)) * 32 + fid;
  unsigned i = slot(cp, key); if (g_used[i]) return &g_ent[i];
  IdeilCtGlyph c; int ok = ideil_ct_glyph(cp, (fid >= 3 ? size / 4.0f : size) / k, k, weight, fid, &c);
  size_t m = ok && c.mask ? (size_t)c.w * c.h : 0; uint32_t *q = malloc(32 + m);
  if (q) {
    q[0] = cp; q[1] = key; q[2] = ok; memcpy(&q[3], &c.adv, 4); q[4] = c.w; q[5] = c.h; q[6] = c.ox; q[7] = c.oy;
    if (m) memcpy(q + 8, c.mask, m);
    ideil_gui_cache_ask(1, q, 32 + m); }
  free(q); free(c.mask); i = slot(cp, key);
  return g_used[i] ? &g_ent[i] : &g_none; }
/* metrics: the line box and ascent at `size` and `weight` (8 cached; weight >= 1000: font 1, the editor's).
 * _uitext: draw (`draw`) or measure UTF-8 `s`, its line box's
 * top-left at (x, y) points, em `size` points, `kp` device pixels per point; the width in points. */
static void metrics(int size, int weight, float *box, float *asc) {
  static int ks[8], kw[8], n = 0; static float kb[8], ka[8];
  for (int i = 0; i < n; i++) if (ks[i] == size && kw[i] == weight) { *box = kb[i]; *asc = ka[i]; return; }
  ideil_ct_metrics((float)size, weight % 1000, weight >= 1000, box, asc);
  int i = n < 8 ? n++ : (size + weight) % 8; ks[i] = size; kw[i] = weight; kb[i] = *box; ka[i] = *asc;
}
float ideil_gui_uitext(const char *s, float x, float y, int size, int weight, uint32_t c, int draw, float kp) {
  float box, asc; metrics(size, weight, &box, &asc);
  /* weight + 1000 is the editor font (font 1) on a fixed advance (its `M`), the line box centred in a
   * line of round(1.5 em) from y, as in the cells; a glyph no font has advances by that (UI font: 0) */
  int fid = weight >= 1000, wt = weight % 1000, px = (int)(size * kp + 0.5f); int sz;
  float x0 = x, base = fid ? y + ((int)(size * 1.5f + 0.5f) - box) / 2 + asc : y + asc;
  float m = fid ? ideil_gui_glyph('M', px, 1, wt, 1)->adv / kp : 0;  /* font 1's entries: the cells' (k 1) */
  for (; *s; s += sz) {
    int cp = ideil_utf8_next(s, &sz); IdeilGlyph *e = ideil_gui_glyph(cp, px, fid ? 1 : kp, wt, fid);
    if (e->adv < 0) { x += m; continue; }
    if (draw && e->page >= 0) {
      float gx = (float)(int)((x + (fid ? (m - e->adv / kp) / 2 : 0)) * kp + 0.5f) + e->ox, gy = (float)(int)(base * kp + 0.5f) - e->oy;
      ideil_r_quad(ideil_gui_tex(e->page), (IdeilRRect){e->x, e->y, e->w, e->h},
        (IdeilRRect){gx / kp, gy / kp, e->w / kp, e->h / kp}, c);
    }
    x += fid ? m : e->adv;
  }
  return x - x0;
}
float ideil_gui_uitext_box(int size, int weight) { float box, asc; metrics(size, weight, &box, &asc); return box; }  /* the line box in points */
void ideil_gui_uitext_unload(void) { ideil_gui_cache_ask(2, NULL, 0); }  /* Lean drops the atlas, its pages freed */
IdeilRTex *ideil_gui_glyph_page(int page) { return ideil_gui_tex(page); }  /* an entry's page: its texture id's */
#endif
