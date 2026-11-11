/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * The composed window: the canvas holds a uniform cell grid; the window shows it tile by tile, each tile
 * a block of cells (canvas pixels) drawn at a window point (Lean's `PxLayout.tiles`); without tiles the
 * whole canvas at the origin. Also the text cursor at a point and the scripted window resize. Main thread.
 * C: raylib's DrawTexturePro and DrawRectangleV take structs by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
#define NTILES 64
static uint32_t g_tiles[NTILES][6];
static int g_ntiles = -1;  /* -1: no tiles, the whole canvas at (0, 0) */
static float g_cpx = -1, g_cpy = -1;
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
/* Draw the canvas (k = points per canvas pixel). The render texture is stored bottom up: a tile's
 * source rows start at g_h - (row + rows) * ch, its height negative to flip it. */
void ideil_gui_blit(float k) {
  if (g_ntiles < 0) {
    DrawTexturePro(g_canvas.texture, (Rectangle){0, 0, (float)g_w, (float)-g_h},
      (Rectangle){0, 0, g_w * k, g_h * k}, (Vector2){0, 0}, 0, WHITE);
    return;
  }
  for (int i = 0; i < g_ntiles; i++) {
    uint32_t *t = g_tiles[i];
    float sx = (float)(t[0] * g_cw), sw = (float)(t[2] * g_cw), sh = (float)(t[3] * g_ch);
    float sy = (float)g_h - (float)(t[1] * g_ch) - sh;
    if (sx + sw > g_w) sw = g_w - sx;
    if (sw <= 0 || sh <= 0 || sy < 0) continue;
    DrawTexturePro(g_canvas.texture, (Rectangle){sx, sy, sw, -sh},
      (Rectangle){(float)t[4], (float)t[5], sw * k, sh * k}, (Vector2){0, 0}, 0, WHITE);
  }
}
/* The text cursor of the next frame at (x, y) window points (drawn by ideil_gui_cursor_px). */
LEAN_EXPORT lean_obj_res ideil_gui_cursor_pt(uint32_t x, uint32_t y, lean_obj_arg w) {
  MAIN(g_cpx = (float)x; g_cpy = (float)y;); return lean_io_result_mk_ok(lean_box(0));
}
/* The cursor set this frame in points: 2 points wide (VS Code's 2 CSS px), then forgotten. */
void ideil_gui_cursor_px(float k) {
  if (g_cpx < 0) return;
  DrawRectangleV((Vector2){g_cpx, g_cpy}, (Vector2){2, g_ch * k}, g_cursor);
  g_cpx = g_cpy = -1;
}
/* Resize the window to w x h points; the canvas is cleared (the caller repaints everything). */
LEAN_EXPORT lean_obj_res ideil_gui_set_window(uint32_t ww, uint32_t wh, lean_obj_arg w) {
  MAIN(SetWindowSize((int)ww, (int)wh);
    if (g_w) { BeginTextureMode(g_canvas); ClearBackground(g_clear); EndTextureMode(); });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
