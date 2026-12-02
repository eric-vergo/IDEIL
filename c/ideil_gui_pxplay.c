/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The pixel chrome's op store (c/ideil_gui_px.c) replayed into the frame through the drawing interface
 * (c/ideil_r.h), in window points: filled / stroked / anti-aliased rounded rectangles (the interface's boxes),
 * lines, UI text, Codicons, images, clip rectangles (the interface's stack: each met with the one below), the
 * sub-point ops; and the advance of a glyph op's character. Main thread, inside ideil_gui_end's MAIN. C: the
 * store is C memory (c/ideil_gui_px.c). */
#ifdef __APPLE__
#include "ideil_gui.h"
/* kind 0 fill (a x, b y, c w, d h, e radius), 1 stroke (+ f thickness), 2 line (a b -> c d, e
 * thickness), 3 text (a x, b y, c size, d weight, s pool offset), 4 icon (a x, b y, c size, s code
 * point), 5 clip (a b c d), 6 unclip, 7 the tiles' place, 8 a shadow (a b c d, e radius, f blur), 9 an
 * image (a b c d, s pool offset of its path; c/ideil_gui_image.c); in hundredths of a point, signed
 * (c/ideil_gui_tiles.c draws them): 10 a rule (a b c d), 11 glyph s (a b baseline origin, c em, d face,
 * e 1: mirrored), 12 canvas cells (a b c d) at (e, f), 13 the next op moved by (a, b), 14 a stored mask (s pool
 * offset of its key) tinted, top-left (a, b) (c/ideil_gui_imgmem.c). */
typedef IdeilPxOp Op;
static Op *g_ops; static int g_nops; static const char *g_pool;  /* the store as this replay reads it */
/* The outline of `r`, `t` thick inside it, as four rectangles (top, bottom, left, right), `t` at most half
 * the shorter side; nothing for a thickness of 0. The rectangles and their arithmetic are raylib's
 * DrawRectangleLinesEx's, which drew this op. */
void ideil_gui_outline(IdeilRRect r, float t, uint32_t c) {
  if (t > r.w / 2 || t > r.h / 2) t = r.w >= r.h ? r.h / 2 : r.w / 2;
  if (t <= 0) return;
  ideil_r_rect((IdeilRRect){r.x, r.y, r.w, t}, c);
  ideil_r_rect((IdeilRRect){r.x, r.y - t + r.h, r.w, t}, c);
  ideil_r_rect((IdeilRRect){r.x, r.y + t, t, r.h - t * 2}, c);
  ideil_r_rect((IdeilRRect){r.x - t + r.w, r.y + t, t, r.h - t * 2}, c);
}
/* marker: the op of kind 7 that marks where the canvas tiles go (-1 if none): the ops before it are drawn
 * under the tiles, the rest over them. replay: ops [from, to) in window points; `k` = points per canvas
 * pixel. */
static int marker(void) { for (int i = 0; i < g_nops; i++) if (g_ops[i].kind == 7) return i; return -1; }
static void replay(float k, int from, int to) {
  float kp = k > 0 ? 1 / k : 1, ox = 0, oy = 0, h = 100;  /* ox oy: kind 13's */
  for (int i = from; i < to; i++, ox = oy = 0) {
    Op *p = &g_ops[i];
    if (p->kind == 13) { ox = p->a / h; oy = p->b / h; i++; if (i >= to) break; p = &g_ops[i]; }
    IdeilRRect box = {p->a + ox, p->b + oy, p->c, p->d};
    switch (p->kind) {
    case 0: if (p->e) ideil_r_sdf(box, p->e, 0, p->color, kp); else ideil_r_rect(box, p->color); break;
    case 1: if (p->e) ideil_r_sdf(box, p->e, p->f, p->color, kp); else ideil_gui_outline(box, p->f, p->color); break;
    case 2: ideil_r_line(box.x, box.y, p->c + ox, p->d + oy, p->e ? p->e : 1, p->color); break;
    case 3: ideil_gui_uitext(g_pool + p->s, box.x, box.y, p->c, p->d, p->color, 1, kp); break;
    case 4: ideil_gui_icon_draw((int)p->s, box.x, box.y, p->c, p->color, kp); break;
    case 10: ideil_gui_rule_sub(p->a / h, p->b / h, p->c / h, p->d / h, p->color, kp); break;
    case 11: ideil_gui_glyph_sub((int)p->s, p->a / h, p->b / h, p->c / h, p->d, p->e, p->color, kp); break;
    case 12: ideil_gui_blit_at(p->a, p->b, p->c, p->d, p->e / h, p->f / h, k); break;
    case 14: ideil_imgmem_draw_sub(g_pool + p->s, p->a / h, p->b / h, p->color, kp); break;
    case 5: ideil_r_clip_push(box); break;  /* met with the clip below (c/ideil_r.h's stack) */
    case 8: ideil_r_sdf(box, p->e, -(float)p->f, p->color, kp); break;  /* a shadow, blur f */
    case 9: ideil_gui_image_px(g_pool + p->s, box); break;
    case 6: ideil_r_clip_pop(); break;
    }
  }
  ideil_r_sdf_end();
  ideil_r_clip_reset();
}
/* The advance of code point `cp` as kind 11 draws it in glyph face `face` (3-31: its font, or the font CoreText's
 * cascade picks for a character the font lacks), measured at 16 points, in 1/100000 em; all ones when no font has
 * it (Lean's TeX layout takes it for a character KaTeX's faces lack). */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_advance(uint32_t face, uint32_t cp, lean_obj_arg w) {
  __block uint32_t r = 0xFFFFFFFFu;
  MAIN(float k = ideil_gui_dpi(); IdeilGlyph *e = ideil_gui_glyph((int)cp, (int)(64 * k + 0.5f), k, 400, (int)face);
       if (e->adv >= 0) r = (uint32_t)(e->adv / 16.0f * 100000 + 0.5f););
  return lean_io_result_mk_ok(lean_box_uint32(r));
}
void ideil_gui_replay_px_under(float k) {  /* the ops under the tiles */
  g_ops = ideil_gui_px_store(&g_nops, &g_pool); int m = marker(); if (m > 0) replay(k, 0, m);
}
void ideil_gui_replay_px(float k) {  /* the ops over the tiles (all, without a marker) */
  g_ops = ideil_gui_px_store(&g_nops, &g_pool); replay(k, marker() + 1, g_nops);
}
#endif
