/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The primitives of c/ideil_r.h on Metal as vertices, recorded by c/ideil_r_metal_rec.c: the vertices the
 * raylib backend (c/ideil_r_raylib*.c) makes for the same call. DrawTexturePro's texture coordinates and
 * mirroring (a negative source width or height mirrors over [x, x + |w|]; a target's rows are stored from
 * the top here, so no flip), DrawRectangleRec's white quad, DrawLineEx's quadrilateral, the rounded box's
 * offset from its centre and its shape packed in z. No snapping, no layout, no caching: what the caller
 * sends is drawn. Colours become the vertex's RGBA bytes. Main thread. C: plain arithmetic. */
#ifdef __APPLE__
#include "ideil_r_metal.h"
#include <math.h>
/* Corners a (top-left), b (bottom-left), c (bottom-right), d (top-right) as two triangles a b c, a c d. */
static void quad4(IdeilRTex *t, const IdeilMVert *a, const IdeilMVert *b, const IdeilMVert *c, const IdeilMVert *d) {
  IdeilMVert v[6] = {*a, *b, *c, *a, *c, *d}; ideil_m_emit(t, v, 6);
}
#define V(px, py, tu, tv) ((IdeilMVert){px, py, tu, tv, 0, 0, 1, c})
/* DrawTexturePro without origin or rotation: a negative width or height mirrors over [x, x + |w|]. */
void ideil_r_quad(IdeilRTex *t, IdeilRRect s, IdeilRRect d, uint32_t rgba) {
  if (!t) return;
  uint32_t c = __builtin_bswap32(rgba); float W = (float)t->w, H = (float)t->h, sw = s.w, sy = s.y, sh = s.h;
  int fx = sw < 0; if (fx) sw = -sw;
  if (sh < 0) sy -= sh;
  float dw = fabsf(d.w), dh = fabsf(d.h), u0 = (fx ? s.x + sw : s.x) / W, u1 = (fx ? s.x : s.x + sw) / W;
  float v0 = sy / H, v1 = (sy + sh) / H;
  IdeilMVert a = V(d.x, d.y, u0, v0), b = V(d.x, d.y + dh, u0, v1), e = V(d.x + dw, d.y + dh, u1, v1),
    f = V(d.x + dw, d.y, u1, v0);
  quad4(t, &a, &b, &e, &f);
}
void ideil_r_rect(IdeilRRect r, uint32_t rgba) {  /* the white texture times the colour */
  uint32_t c = __builtin_bswap32(rgba);
  IdeilMVert a = V(r.x, r.y, 0, 0), b = V(r.x, r.y + r.h, 0, 1), e = V(r.x + r.w, r.y + r.h, 1, 1), f = V(r.x + r.w, r.y, 1, 0);
  quad4(NULL, &a, &b, &e, &f);
}
/* DrawLineEx: the segment widened by thick / 2 on each side (nothing for a zero length or width). */
void ideil_r_line(float x0, float y0, float x1, float y1, float thick, uint32_t rgba) {
  float dx = x1 - x0, dy = y1 - y0, len = sqrtf(dx * dx + dy * dy); uint32_t c = __builtin_bswap32(rgba);
  if (!(len > 0 && thick > 0)) return;
  float s = thick / (2 * len), rx = -s * dy, ry = s * dx;
  IdeilMVert a = V(x0 - rx, y0 - ry, 0, 0), b = V(x0 + rx, y0 + ry, 0, 0), e = V(x1 + rx, y1 + ry, 0, 0), f = V(x1 - rx, y1 - ry, 0, 0);
  quad4(NULL, &a, &b, &e, &f);
}
static int qd(float v, int hi) { int n = (int)(v * 4 + 0.5f); return n < 0 ? 0 : n > hi ? hi : n; }  /* quarter pixels, clamped to [0, hi] */
/* The rounded box of c/ideil_r_raylib_sdf.c, the same four vertices (the shape packed in z). */
void ideil_r_sdf(IdeilRRect r, float rad, float thick, uint32_t rgba, float kp) {
  uint32_t c = __builtin_bswap32(rgba); float m = (r.w < r.h ? r.w : r.h) / 2;
  if (rad > m) rad = m;
  float t = (thick < 0 ? thick / 2 : thick) * kp, z = (float)(qd(rad * kp, 16383) + 16384 * qd(t + 128, 1022) + 2);
  float m2 = thick < 0 ? -thick * 1.5f : 0, x0 = r.x - m2, y0 = r.y - m2, x1 = r.x + r.w + m2, y1 = r.y + r.h + m2;
  float cx = r.x + r.w / 2, cy = r.y + r.h / 2, hx = r.w * kp / 2, hy = r.h * kp / 2;
#define B(px, py) ((IdeilMVert){px, py, ((px) - cx) * kp, ((py) - cy) * kp, hx, hy, z, c})
  IdeilMVert a = B(x0, y0), b = B(x0, y1), e = B(x1, y1), f = B(x1, y0);
  quad4(NULL, &a, &b, &e, &f);
}
void ideil_r_sdf_end(void) {}  /* one pipeline draws boxes and the rest: nothing to unbind */
#endif
