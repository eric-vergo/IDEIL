/* IDEiL GUI pixel chrome (round 5 V1, docs/decisions/WP5-V1-pixel-chrome.md), linked only into
 * ideil-gui. Under 100 lines; see docs/PURITY.md. A store of drawing ops in window points (Lean's
 * `ChromeOp`, packed by IdeilGui.Raylib): filled / stroked (rounded) rectangles, lines, UI text
 * (c/ideil_gui_ui.c), Codicons (c/ideil_gui_icons.c), clip rectangles (a stack, each intersected
 * with the one below). Like the decorations (c/ideil_gui_win.c) the store is replaced when Lean's
 * ops change and replayed every frame inside ideil_gui_end's MAIN, after the cells, decorations
 * and images, before the cursor. Colours are 0xRRGGBBAA: alpha blends. Round 5 V4: rounded shapes
 * are anti-aliased (c/ideil_gui_shape.c). */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
/* kind 0 fill (a x, b y, c w, d h, e radius), 1 stroke (+ f thickness), 2 line (a b -> c d, e
 * thickness), 3 text (a x, b y, c size, d weight, s pool offset), 4 icon (a x, b y, c size, s code
 * point), 5 clip (a b c d), 6 unclip, 7 the tiles' place, 8 a shadow (a b c d, e radius, f blur), 9 an
 * image (a b c d, s pool offset of its path; round 6 A1b, c/ideil_gui_image.c). */
typedef struct { uint8_t kind; uint16_t a, b, c, d, e, f; uint32_t color, s; } Op;
#define NOPS 4096
#define NPOOL 65536
static Op g_ops[NOPS]; static int g_nops = 0;
static char g_pool[NPOOL]; static int g_npool = 0;
LEAN_EXPORT lean_obj_res ideil_gui_px_clear(lean_obj_arg w) {
  MAIN(g_nops = 0; g_npool = 0;); return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_px_op(uint32_t kind, uint32_t a, uint32_t b, uint32_t c, uint32_t d,
    uint32_t e, uint32_t f, uint32_t color, uint32_t s, lean_obj_arg w) {
  MAIN(if (g_nops < NOPS) g_ops[g_nops++] = (Op){kind, a, b, c, d, e, f, color, s};);
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_px_text(uint32_t x, uint32_t y, b_lean_obj_arg text, uint32_t size,
    uint32_t weight, uint32_t color, lean_obj_arg w) {
  const char *t = lean_string_cstr(text); size_t n = strlen(t);
  MAIN(if (g_nops < NOPS && g_npool + (int)n + 1 <= NPOOL) {
      memcpy(g_pool + g_npool, t, n + 1);
      g_ops[g_nops++] = (Op){3, x, y, size, weight, 0, 0, color, (uint32_t)g_npool}; g_npool += (int)n + 1; });
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_px_image(b_lean_obj_arg path, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, lean_obj_arg wo) {  /* round 6 A1b */
  const char *t = lean_string_cstr(path); size_t n = strlen(t);
  MAIN(if (g_nops < NOPS && g_npool + (int)n + 1 <= NPOOL) {
      memcpy(g_pool + g_npool, t, n + 1);
      g_ops[g_nops++] = (Op){9, x, y, w, h, 0, 0, 0, (uint32_t)g_npool}; g_npool += (int)n + 1; });
  return lean_io_result_mk_ok(lean_box(0));
}
static Rectangle meet(Rectangle a, Rectangle b) {
  float x0 = a.x > b.x ? a.x : b.x, y0 = a.y > b.y ? a.y : b.y;
  float x1 = a.x + a.width < b.x + b.width ? a.x + a.width : b.x + b.width;
  float y1 = a.y + a.height < b.y + b.height ? a.y + a.height : b.y + b.height;
  return (Rectangle){x0, y0, x1 > x0 ? x1 - x0 : 0, y1 > y0 ? y1 - y0 : 0};
}
static void scissor(Rectangle r) {
  ideil_gui_scissor((int)r.x, (int)r.y, (int)r.width, (int)r.height);
}
/* Replay ops [from, to) in window points; `k` = points per canvas pixel (as for the decorations).
 * Round 5 V3: an op of kind 7 marks where the canvas tiles go: the ops before it are drawn under the
 * tiles (ideil_gui_replay_px_under), the rest over them (all of them without a marker). */
static int marker(void) { for (int i = 0; i < g_nops; i++) if (g_ops[i].kind == 7) return i; return -1; }
static void replay(float k, int from, int to) {
  Rectangle stack[8]; int depth = 0; float kp = k > 0 ? 1 / k : 1;
  for (int i = from; i < to; i++) {
    Op *p = &g_ops[i]; Color col = GetColor(p->color);
    Rectangle r = {p->a, p->b, p->c, p->d};
    switch (p->kind) {
    case 0: if (p->e) ideil_gui_shape(r, p->e, 0, col, kp); else DrawRectangleRec(r, col); break;
    case 1: if (p->e) ideil_gui_shape(r, p->e, p->f, col, kp); else DrawRectangleLinesEx(r, p->f, col); break;
    case 2: DrawLineEx((Vector2){p->a, p->b}, (Vector2){p->c, p->d}, p->e ? p->e : 1, col); break;
    case 3: ideil_gui_ui_text(g_pool + p->s, p->a, p->b, p->c, p->d, col, 1, kp); break;
    case 4: ideil_gui_icon_draw((int)p->s, p->a, p->b, p->c, col, kp); break;
    case 5: if (depth > 0) r = meet(r, stack[depth - 1]);
            if (depth < 8) stack[depth++] = r;
            scissor(r); break;
    case 8: ideil_gui_shape(r, p->e, -(float)p->f, col, kp); break;  /* V4: a shadow, blur f */
    case 9: ideil_gui_image_px(g_pool + p->s, r); break;  /* round 6 A1b */
    case 6: if (depth > 0) depth--;
            if (depth > 0) scissor(stack[depth - 1]); else EndScissorMode(); break;
    }
  }
  if (depth > 0) EndScissorMode();
}
void ideil_gui_replay_px_under(float k) { int m = marker(); if (m > 0) replay(k, 0, m); }
void ideil_gui_replay_px(float k) { replay(k, marker() + 1, g_nops); }
#endif
