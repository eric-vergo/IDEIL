/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Glyphs and text metrics from CoreText (c/ideil_gui_ct.m) for Lean's atlas (IdeilGui.Atlas,
 * IdeilGui.Caches): a list of glyphs rasterised to coverage masks, and the line box and ascent of the UI
 * text at a list of sizes and weights. Lean decides which glyphs it needs, where each goes and how it is
 * drawn; nothing here keeps a glyph. Main thread (one hand-off for each list). C: CoreText is called
 * through c/ideil_gui_ct.m's C functions. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
typedef struct { float adv, asc, desc; int w, h, ox, oy; unsigned char *mask; } IdeilCtGlyph;
int ideil_ct_glyph(int cp, float pt, float k, int weight, int fid, IdeilCtGlyph *g);
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc);
static uint32_t W(const uint8_t *p) { uint32_t v; memcpy(&v, p, 4); return v; }  /* a word of the request */
static float F(uint32_t v) { float f; memcpy(&f, &v, 4); return f; }  /* the float of its bits */
/* Each glyph of `req` (five words: code point, em in points, device pixels per point (float bits), weight,
 * font) rasterised: whether a font has it, the advance's bits, w, h, the offsets, the mask's byte count
 * (w * h, 0 when blank), the mask and zeros to a whole word (IdeilGui.CacheState.State.glyphs). */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_raster(b_lean_obj_arg req, lean_obj_arg w) {
  const uint8_t *q = lean_sarray_cptr(req); size_t n = lean_sarray_size(req) / 20;
  __block IdeilCtGlyph *gs = calloc(n ? n : 1, sizeof *gs); __block int *ok = calloc(n ? n : 1, sizeof *ok);
  if (!gs || !ok) { free(gs); free(ok); return lean_io_result_mk_ok(lean_alloc_sarray(1, 0, 0)); }
  MAIN(for (size_t i = 0; i < n; i++) { const uint8_t *r = q + 20 * i;
         ok[i] = ideil_ct_glyph((int)W(r), F(W(r + 4)), F(W(r + 8)), (int)W(r + 12), (int)W(r + 16), &gs[i]); });
  size_t sz = 0;
  for (size_t i = 0; i < n; i++) sz += 28 + (gs[i].mask ? ((size_t)gs[i].w * gs[i].h + 3) / 4 * 4 : 0);
  lean_object *a = lean_alloc_sarray(1, sz, sz); uint8_t *o = lean_sarray_cptr(a); memset(o, 0, sz);
  for (size_t i = 0; i < n; i++) {
    IdeilCtGlyph *g = &gs[i]; uint32_t m = g->mask ? (uint32_t)(g->w * g->h) : 0, adv; memcpy(&adv, &g->adv, 4);
    uint32_t h[7] = {(uint32_t)ok[i], adv, (uint32_t)g->w, (uint32_t)g->h, (uint32_t)g->ox, (uint32_t)g->oy, m};
    memcpy(o, h, 28); o += 28; if (m) memcpy(o, g->mask, m);
    o += (m + 3) / 4 * 4; free(g->mask);
  }
  free(gs); free(ok); return lean_io_result_mk_ok(a);
}
/* For each (em in points, weight) of `req` (two words; a weight of 1000 or more: the editor font, font 1):
 * the line box and the ascent in points (float bits). */
LEAN_EXPORT lean_obj_res ideil_gui_text_metrics(b_lean_obj_arg req, lean_obj_arg w) {
  const uint8_t *q = lean_sarray_cptr(req); size_t n = lean_sarray_size(req) / 8;
  lean_object *a = lean_alloc_sarray(1, 8 * n, 8 * n); __block float *o = (float *)lean_sarray_cptr(a);
  MAIN(for (size_t i = 0; i < n; i++) { int size = (int)W(q + 8 * i), wt = (int)W(q + 8 * i + 4);
         ideil_ct_metrics((float)size, wt % 1000, wt >= 1000, &o[2 * i], &o[2 * i + 1]); });
  return lean_io_result_mk_ok(a);
}
/* Pixels per point of the window (`ideil_gui_dpi`), as float bits. */
LEAN_EXPORT lean_obj_res ideil_gui_dpi_bits(lean_obj_arg w) {
  __block float k = 1; MAIN(k = ideil_gui_dpi();); uint32_t v; memcpy(&v, &k, 4);
  return lean_io_result_mk_ok(lean_box_uint32(v));
}
#endif
