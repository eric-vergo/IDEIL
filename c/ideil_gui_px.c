/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Pixel chrome: a store of drawing ops in window points (Lean's `ChromeOp`, packed by IdeilGui.Raylib):
 * filled / stroked / anti-aliased rounded rectangles (c/ideil_gui_shape.c), lines, UI text, Codicons, images,
 * clip rectangles (a stack, each intersected with the one below). Replaced when Lean's ops change, replayed
 * every frame inside ideil_gui_end's MAIN. Colours are 0xRRGGBBAA. The store is written by the Lean thread
 * with no hand-off and read on the main thread only inside a job that thread waits for (compose), so the
 * two never meet. C: raylib's Rectangle, Vector2 and Color pass by value. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
/* kind 0 fill (a x, b y, c w, d h, e radius), 1 stroke (+ f thickness), 2 line (a b -> c d, e
 * thickness), 3 text (a x, b y, c size, d weight, s pool offset), 4 icon (a x, b y, c size, s code
 * point), 5 clip (a b c d), 6 unclip, 7 the tiles' place, 8 a shadow (a b c d, e radius, f blur), 9 an
 * image (a b c d, s pool offset of its path; c/ideil_gui_image.c); in hundredths of a point, signed
 * (c/ideil_gui_tiles.c draws them): 10 a rule (a b c d), 11 glyph s (a b baseline origin, c em, d face,
 * e 1: mirrored), 12 canvas cells (a b c d) at (e, f), 13 the next op moved by (a, b), 14 a stored mask (s pool
 * offset of its key) tinted, top-left (a, b) (c/ideil_gui_imgmem.c). */
typedef struct { uint8_t kind; int32_t a, b, c, d, e, f; uint32_t color, s; } Op;
#define NOPS 4096
#define NPOOL 65536
static Op g_ops[NOPS]; static int g_nops = 0;
static char g_pool[NPOOL]; static int g_npool = 0;
LEAN_EXPORT lean_obj_res ideil_gui_px_clear(lean_obj_arg w) {  /* empty the store and the text pool */
  g_nops = 0; g_npool = 0; return lean_io_result_mk_ok(lean_box(0));
}
/* Append one op (fields as above; dropped when the store is full). */
LEAN_EXPORT lean_obj_res ideil_gui_px_op(uint32_t kind, uint32_t a, uint32_t b, uint32_t c, uint32_t d,
    uint32_t e, uint32_t f, uint32_t color, uint32_t s, lean_obj_arg w) {
  if (g_nops < NOPS) g_ops[g_nops++] = (Op){(uint8_t)kind, (int32_t)a, (int32_t)b, (int32_t)c, (int32_t)d,
    (int32_t)e, (int32_t)f, color, s};
  return lean_io_result_mk_ok(lean_box(0));
}
/* Append a text op: the UTF-8 text into the 64 KiB pool, at (x, y) points, size in points, weight. */
LEAN_EXPORT lean_obj_res ideil_gui_px_text(uint32_t x, uint32_t y, b_lean_obj_arg text, uint32_t size,
    uint32_t weight, uint32_t color, lean_obj_arg w) {
  const char *t = lean_string_cstr(text); size_t n = strlen(t);
  if (g_nops < NOPS && g_npool + (int)n + 1 <= NPOOL) {
    memcpy(g_pool + g_npool, t, n + 1);
    g_ops[g_nops++] = (Op){3, x, y, size, weight, 0, 0, color, (uint32_t)g_npool}; g_npool += (int)n + 1; }
  return lean_io_result_mk_ok(lean_box(0));
}
/* Append an op naming a string (into the pool): kind 9, the image file `path` stretched into (x, y, w, h)
 * points; kind 14, the mask keyed `path` at (x, y) hundredths of a point, tinted `color`. */
LEAN_EXPORT lean_obj_res ideil_gui_px_image(b_lean_obj_arg path, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, uint32_t kind, uint32_t color, lean_obj_arg wo) {
  const char *t = lean_string_cstr(path); size_t n = strlen(t);
  if (g_nops < NOPS && g_npool + (int)n + 1 <= NPOOL) {
    memcpy(g_pool + g_npool, t, n + 1);
    g_ops[g_nops++] = (Op){(uint8_t)kind, x, y, w, h, 0, 0, color, (uint32_t)g_npool}; g_npool += (int)n + 1; }
  return lean_io_result_mk_ok(lean_box(0));
}
static Rectangle meet(Rectangle a, Rectangle b) {  /* the intersection of two rectangles */
  float x0 = a.x > b.x ? a.x : b.x, y0 = a.y > b.y ? a.y : b.y;
  float x1 = a.x + a.width < b.x + b.width ? a.x + a.width : b.x + b.width;
  float y1 = a.y + a.height < b.y + b.height ? a.y + a.height : b.y + b.height;
  return (Rectangle){x0, y0, x1 > x0 ? x1 - x0 : 0, y1 > y0 ? y1 - y0 : 0};
}
static void scissor(Rectangle r) {  /* clip to r (window points) */
  ideil_gui_scissor((int)r.x, (int)r.y, (int)r.width, (int)r.height);
}
/* marker: the op of kind 7 that marks where the canvas tiles go (-1 if none): the ops before it are drawn
 * under the tiles, the rest over them. replay: ops [from, to) in window points; `k` = points per canvas
 * pixel. */
static int marker(void) { for (int i = 0; i < g_nops; i++) if (g_ops[i].kind == 7) return i; return -1; }
static void replay(float k, int from, int to) {
  Rectangle stack[8]; int depth = 0; float kp = k > 0 ? 1 / k : 1, ox = 0, oy = 0, h = 100;  /* ox oy: kind 13's */
  for (int i = from; i < to; i++, ox = oy = 0) {
    Op *p = &g_ops[i]; Color col = GetColor(p->color);
    if (p->kind == 13) { ox = p->a / h; oy = p->b / h; i++; if (i >= to) break; p = &g_ops[i]; col = GetColor(p->color); }
    Rectangle r = {p->a + ox, p->b + oy, p->c, p->d};
    switch (p->kind) {
    case 0: if (p->e) ideil_gui_shape(r, p->e, 0, col, kp); else DrawRectangleRec(r, col); break;
    case 1: if (p->e) ideil_gui_shape(r, p->e, p->f, col, kp); else DrawRectangleLinesEx(r, p->f, col); break;
    case 2: DrawLineEx((Vector2){r.x, r.y}, (Vector2){p->c + ox, p->d + oy}, p->e ? p->e : 1, col); break;
    case 3: ideil_gui_ui_text(g_pool + p->s, r.x, r.y, p->c, p->d, col, 1, kp); break;
    case 4: ideil_gui_icon_draw((int)p->s, r.x, r.y, p->c, col, kp); break;
    case 10: ideil_gui_rule_sub(p->a / h, p->b / h, p->c / h, p->d / h, col, kp); break;
    case 11: ideil_gui_glyph_sub((int)p->s, p->a / h, p->b / h, p->c / h, p->d, p->e, col, kp); break;
    case 12: ideil_gui_blit_at(p->a, p->b, p->c, p->d, p->e / h, p->f / h, k); break;
    case 14: ideil_imgmem_draw_sub(g_pool + p->s, p->a / h, p->b / h, col, kp); break;
    case 5: if (depth > 0) r = meet(r, stack[depth - 1]);
            if (depth < 8) stack[depth++] = r;
            scissor(r); break;
    case 8: ideil_gui_shape(r, p->e, -(float)p->f, col, kp); break;  /* a shadow, blur f */
    case 9: ideil_gui_image_px(g_pool + p->s, r); break;
    case 6: if (depth > 0) depth--;
            if (depth > 0) scissor(stack[depth - 1]); else EndScissorMode(); break;
    }
  }
  if (depth > 0) EndScissorMode();
}
void ideil_gui_replay_px_under(float k) { int m = marker(); if (m > 0) replay(k, 0, m); }  /* the ops under the tiles */
void ideil_gui_replay_px(float k) { replay(k, marker() + 1, g_nops); }  /* the ops over them (all, without a marker) */
#endif
