/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The composed window: the canvas holds a uniform cell grid; the window shows it tile by tile, each tile
 * a block of cells (canvas pixels) drawn at a window point (Lean's `PxLayout.tiles`); without tiles the
 * whole canvas at the origin. Also the text cursor at a point, the scripted window resize, and the
 * sub-point chrome ops (c/ideil_gui_pxplay.c kinds 10-12: rules, glyphs, canvas blocks) placed on device
 * pixels. Main thread. C: raylib's DrawTexturePro and DrawRectangleV take structs by value. */
#ifdef __APPLE__
#include <math.h>
#include "ideil_gui.h"
#define NTILES 64
static uint32_t g_tiles[NTILES][6];
static int g_ntiles = -1;  /* -1: no tiles, the whole canvas at (0, 0) */
static float g_cpx = -1, g_cpy = -1;
static float g_sx = 0, g_sy = 0;  /* every tile moved by, points (the test hook guiTileShift) */
static char g_face[32];  /* glyph faces 3-31 given a font file */
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
/* `a`: 6 words per tile: src col, row, cols, rows (cells), dst x, y (points); empty = none.
 * Written on the Lean thread: the store is only read by ideil_gui_end, which that thread runs via
 * MAIN (synchronously), so no draw is in progress here. */
LEAN_EXPORT lean_obj_res ideil_gui_tiles(b_lean_obj_arg a, lean_obj_arg w) {
  size_t n = lean_array_size(a) / 6;
  if (n > NTILES) n = NTILES;
  for (size_t i = 0; i < n; i++)
    for (int j = 0; j < 6; j++) g_tiles[i][j] = lean_unbox_uint32(lean_array_get_core(a, i * 6 + j));
  g_ntiles = lean_array_size(a) == 0 ? -1 : (int)n;
  return lean_io_result_mk_ok(lean_box(0));
}
/* The canvas cells (col, row, cols, rows) with their top-left at (x, y) window points, put on the
 * nearest device pixel (k = points per canvas pixel). The render texture is stored bottom up: the
 * source rows start at g_h - (row + rows) * ch, the height negative to flip it. */
void ideil_gui_blit_at(int col, int row, int cols, int rows, float x, float y, float k) {
  float sx = (float)(col * g_cw), sw = (float)(cols * g_cw), sh = (float)(rows * g_ch);
  float sy = (float)g_h - (float)(row * g_ch) - sh;
  if (sx + sw > g_w) sw = g_w - sx;
  if (sw <= 0 || sh <= 0 || sy < 0 || k <= 0) return;
  DrawTexturePro(g_canvas.texture, (Rectangle){sx, sy, sw, -sh},
    (Rectangle){roundf(x / k) * k, roundf(y / k) * k, sw * k, sh * k}, (Vector2){0, 0}, 0, WHITE);
}
/* Every tile moved by (dx, dy) hundredths of a point, signed (the test hook guiTileShift, set by Lean in the
 * test build only). */
LEAN_EXPORT lean_obj_res ideil_gui_tile_shift(uint32_t dx, uint32_t dy, lean_obj_arg w) {
  g_sx = (int32_t)dx / 100.0f; g_sy = (int32_t)dy / 100.0f; return lean_io_result_mk_ok(lean_box(0));
}
/* Draw the canvas: the stored tiles, each moved by the test shift, or the whole canvas at the origin. */
void ideil_gui_blit(float k) {
  if (g_ntiles < 0) {
    DrawTexturePro(g_canvas.texture, (Rectangle){0, 0, (float)g_w, (float)-g_h},
      (Rectangle){0, 0, g_w * k, g_h * k}, (Vector2){0, 0}, 0, WHITE);
    return;
  }
  for (int i = 0; i < g_ntiles; i++) { uint32_t *t = g_tiles[i];
    ideil_gui_blit_at((int)t[0], (int)t[1], (int)t[2], (int)t[3], t[4] + g_sx, t[5] + g_sy, k); }
}
/* A rule (kind 10) at (x, y, w, h) points: each edge on the nearest device pixel (`kp` per point), at
 * least one device pixel thick when not empty, as browsers draw borders. */
void ideil_gui_rule_sub(float x, float y, float w, float h, uint32_t rgba, float kp) {
  Color c = GetColor(rgba);
  if (w <= 0 || h <= 0) return;
  float x0 = roundf(x * kp), y0 = roundf(y * kp), x1 = roundf((x + w) * kp), y1 = roundf((y + h) * kp);
  if (x1 <= x0) x1 = x0 + 1;
  if (y1 <= y0) y1 = y0 + 1;
  DrawRectangleRec((Rectangle){x0 / kp, y0 / kp, (x1 - x0) / kp, (y1 - y0) / kp}, c);
}
/* Glyph `cp` (kind 11) of `face` at an em of `size` points from the CoreText atlas (c/ideil_gui_uitext.c), the em
 * rounded to whole device pixels (a quarter of one for a font-file face), its baseline origin at (x, y) points on the nearest device pixel; `mirror`: reflected in the
 * vertical through the origin. A face without a font file draws in the UI font (face 0). */
void ideil_gui_glyph_sub(int cp, float x, float y, float size, int face, int mirror, uint32_t rgba, float kp) {
  Color c = GetColor(rgba);
  int fid = face < 3 ? face : face < 32 && g_face[face] ? face : 0, px = (int)(size * kp * (fid >= 3 ? 4 : 1) + 0.5f);
  if (fid < 0 || px <= 0) return;
  IdeilGlyph *e = ideil_gui_glyph(cp, px, fid == 1 ? 1 : kp, 400, fid);  /* font 1's entries: k 1 */
  if (e->adv < 0 || e->page < 0) return;
  float o = roundf(x * kp), gx = mirror ? o - e->ox - e->w : o + e->ox, gy = roundf(y * kp) - e->oy;
  DrawTexturePro(ideil_gui_glyph_page(e->page), (Rectangle){e->x, e->y, mirror ? -e->w : e->w, e->h},
    (Rectangle){gx / kp, gy / kp, e->w / kp, e->h / kp}, (Vector2){0, 0}, 0, c);
}
/* Glyph face `face` (3-31) is the font file at `path` ("": none); the atlas is refilled. */
LEAN_EXPORT lean_obj_res ideil_gui_glyph_face(uint32_t face, b_lean_obj_arg path, lean_obj_arg w) {
  const char *p = lean_string_cstr(path);
  if (face >= 3 && face < 32) MAIN(ideil_ct_set_font((int)face, p); g_face[face] = p[0] != 0; ideil_gui_uitext_unload(););
  return lean_io_result_mk_ok(lean_box(0));
}
/* The text cursor of the next frame at (x, y) window points (drawn by ideil_gui_cursor_px). */
LEAN_EXPORT lean_obj_res ideil_gui_cursor_pt(uint32_t x, uint32_t y, lean_obj_arg w) {
  MAIN(g_cpx = (float)x; g_cpy = (float)y;); return lean_io_result_mk_ok(lean_box(0));
}
/* The cursor set this frame in points: 2 points wide (VS Code's 2 CSS px), then forgotten. */
void ideil_gui_cursor_px(float k) {
  if (g_cpx < 0) return;
  DrawRectangleV((Vector2){g_cpx, g_cpy}, (Vector2){2, g_ch * k}, GetColor(g_cursor));
  g_cpx = g_cpy = -1;
}
/* Resize the window to w x h points; the canvas is cleared (the caller repaints everything). */
LEAN_EXPORT lean_obj_res ideil_gui_set_window(uint32_t ww, uint32_t wh, lean_obj_arg w) {
  MAIN(SetWindowSize((int)ww, (int)wh);
    if (g_w) { BeginTextureMode(g_canvas); ClearBackground(GetColor(g_clear)); EndTextureMode(); });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
