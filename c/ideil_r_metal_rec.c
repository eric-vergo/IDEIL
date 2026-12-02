/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The drawing calls of c/ideil_r.h on Metal, recorded: each primitive becomes vertices (two triangles a
 * quad) in one array, grouped into draws (one texture, sampler and scissor) and passes (one target); the
 * flush (c/ideil_r_metal_enc.m) copies the array into one vertex buffer and encodes the passes; the
 * primitives' vertices are c/ideil_r_metal_prim.c's. The clip stack, its meet, its cut to
 * whole units and its depth of eight are the raylib backend's too; its scissor is in device pixels (units
 * times the pass's pixels per unit, as raylib's BeginScissorMode on a Retina window). Main thread. C: plain
 * arrays, no Metal object is touched here. */
#ifdef __APPLE__
#include "ideil_r_metal.h"
#include <stdlib.h>
#include <string.h>
IdeilMVert *ideil_m_verts; unsigned ideil_m_nverts; IdeilMDraw *ideil_m_draws; unsigned ideil_m_ndraws;
IdeilMPass *ideil_m_passes; unsigned ideil_m_npasses;
static unsigned g_cv, g_cd, g_cp;  /* the arrays' capacities */
static void *g_tex; static int g_tw, g_th; static float g_k = 1;  /* the current target, pixels per unit */
static IdeilRRect g_clip[8], g_cur; static int g_depth, g_on;  /* the clip stack (c/ideil_r.h), the scissor */
/* Room for n more elements in array *a of capacity *c (elements of `sz` bytes); 0 when memory ran out. */
static int room(void **a, unsigned *c, unsigned used, unsigned n, size_t sz) {
  if (used + n <= *c) return 1;
  unsigned m = *c ? *c * 2 : 1024; while (m < used + n) m *= 2;
  void *b = realloc(*a, m * sz); if (!b) return 0;
  *a = b; *c = m; return 1;
}
static void pass(int clear, uint32_t rgba) {  /* a new pass on the current target */
  if (!g_tex || !room((void **)&ideil_m_passes, &g_cp, ideil_m_npasses, 1, sizeof(IdeilMPass))) return;
  ideil_m_passes[ideil_m_npasses++] = (IdeilMPass){g_tex, clear, rgba, 2 * g_k / g_tw, 2 * g_k / g_th, ideil_m_ndraws, 0};
}
/* After a flush: the record emptied, drawing goes on in a new pass on the same target. */
void ideil_m_record_reset(void) { ideil_m_nverts = ideil_m_ndraws = ideil_m_npasses = 0; pass(0, 0); }
/* Drawing goes to the window (`t` NULL, its pixels per point) or to target t at `scale` pixels per unit. */
void ideil_r_target(IdeilRTex *t, float scale) {
  if (t) { g_tex = t->mtl; g_tw = t->w; g_th = t->h; g_k = scale; }
  else { int w, h; g_tex = ideil_m_window_texture(&g_tw, &g_th); ideil_r_window_points(&w, &h);
    g_k = w > 0 ? (float)g_tw / w : 1; }
  pass(0, 0);
}
/* The target cleared: the current pass clears first when it drew nothing yet, else a new pass does. */
void ideil_r_clear(uint32_t rgba) {
  IdeilMPass *p = ideil_m_npasses ? &ideil_m_passes[ideil_m_npasses - 1] : NULL;
  if (p && p->tex == g_tex && !p->count) { p->clear = 1; p->rgba = rgba; } else pass(1, rgba);
}
/* n vertices with texture t (NULL: white) under the current clip; dropped when the clip is empty. */
void ideil_m_emit(IdeilRTex *t, const IdeilMVert *v, unsigned n) {
  if (!ideil_m_npasses) return;
  int sx = 0, sy = 0, sw = -1, sh = -1;
  if (g_on) { IdeilRRect r = g_cur; float k = g_k;  /* whole units toward zero, then pixels */
    sx = (int)((int)r.x * k); sy = (int)((int)r.y * k); sw = (int)((int)r.w * k); sh = (int)((int)r.h * k);
    if (sx < 0) { sw += sx; sx = 0; }
    if (sy < 0) { sh += sy; sy = 0; }
    if (sx + sw > g_tw) sw = g_tw - sx;
    if (sy + sh > g_th) sh = g_th - sy;
    if (sw <= 0 || sh <= 0) return; }
  if (!t) t = ideil_m_white();
  int smp = t->filter * 2 + t->clamp;
  if (!room((void **)&ideil_m_verts, &g_cv, ideil_m_nverts, n, sizeof *v) ||
      !room((void **)&ideil_m_draws, &g_cd, ideil_m_ndraws, 1, sizeof(IdeilMDraw))) return;
  memcpy(ideil_m_verts + ideil_m_nverts, v, n * sizeof *v);
  IdeilMPass *p = &ideil_m_passes[ideil_m_npasses - 1]; IdeilMDraw *d = &ideil_m_draws[ideil_m_ndraws - 1];
  if (p->count && d->tex == t->mtl && d->sampler == smp && d->sx == sx && d->sy == sy && d->sw == sw && d->sh == sh)
    d->count += n;
  else { ideil_m_draws[ideil_m_ndraws++] = (IdeilMDraw){t->mtl, smp, sx, sy, sw, sh, ideil_m_nverts, n}; p->count++; }
  ideil_m_nverts += n;
}
static IdeilRRect meet(IdeilRRect a, IdeilRRect b) {  /* the intersection of two rectangles */
  float x0 = a.x > b.x ? a.x : b.x, y0 = a.y > b.y ? a.y : b.y;
  float x1 = a.x + a.w < b.x + b.w ? a.x + a.w : b.x + b.w, y1 = a.y + a.h < b.y + b.h ? a.y + a.h : b.y + b.h;
  return (IdeilRRect){x0, y0, x1 > x0 ? x1 - x0 : 0, y1 > y0 ? y1 - y0 : 0};
}
/* The scissor follows each call as on raylib: a push clips to r met with the top (kept when fewer than
 * eight are); a pop returns to the one below the top, or to none. */
void ideil_r_clip_push(IdeilRRect r) {
  if (g_depth > 0) r = meet(r, g_clip[g_depth - 1]);
  if (g_depth < 8) g_clip[g_depth++] = r;
  g_cur = r; g_on = 1;
}
void ideil_r_clip_pop(void) {  /* the top dropped, see above */
  if (g_depth > 0) g_depth--;
  g_on = g_depth > 0; if (g_on) g_cur = g_clip[g_depth - 1];
}
void ideil_r_clip_reset(void) { g_depth = 0; g_on = 0; }  /* every clip dropped */
#endif
