/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI window's state: the shared globals of c/ideil_gui.h, cell size, render size, shots, and the cell
 * decorations (pane edges, tab boxes). Every raylib call runs on the main thread via MAIN; the decorations
 * are replayed inside ideil_gui_end's MAIN. C: raylib's RenderTexture2D, Vector2 and Color pass by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
RenderTexture2D g_canvas;
int g_cw = 10, g_ch = 20, g_fs = 16, g_w = 0, g_h = 0;
/* The clear colour (the theme's editor background) and the text cursor's colour. */
Color g_clear, g_cursor;  /* set by Lean (IdeilGui.Palette) before the first frame */
LEAN_EXPORT lean_obj_res ideil_gui_set_colors(uint32_t clear, uint32_t cursor, lean_obj_arg w) {  /* both, 0xRRGGBBAA */
  MAIN(g_clear = GetColor(clear); g_cursor = GetColor(cursor);); return lean_io_result_mk_ok(lean_box(0));
}
/* Set the cell size (canvas pixels). With cols > 0 the window is resized to cols x rows cells
 * (converted to window points) plus `band` points (the pixel status bar under the cells);
 * the canvas is cleared, the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_set_cell(uint32_t cw, uint32_t ch, uint32_t cols, uint32_t rows,
    uint32_t band, lean_obj_arg w) {
  g_cw = cw > 0 ? (int)cw : 1; g_ch = ch > 0 ? (int)ch : 1;
  MAIN(if (cols > 0) {
      float k = ideil_gui_dpi();
      SetWindowSize((int)(cols * g_cw / k + 0.5f), (int)(rows * g_ch / k + band + 0.5f));
    }
    if (g_w) { BeginTextureMode(g_canvas); ClearBackground(g_clear); EndTextureMode(); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The render size in device pixels; Lean divides it by the cell size. */
LEAN_EXPORT lean_obj_res ideil_gui_size(lean_obj_arg w) {
  __block int rw = 0, rh = 0; MAIN(rw = ideil_gui_render_w(); rh = ideil_gui_render_h(););
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(rw)); lean_ctor_set(pair, 1, lean_box_uint32(rh));
  return lean_io_result_mk_ok(pair);
}
/* canvas = 0 asks ideil_gui_end to save the window framebuffer of this frame (after the
 * decorations and the cursor, render resolution); 1 saves the canvas texture now (cells only). */
char g_shot[1024] = "";
LEAN_EXPORT lean_obj_res ideil_gui_shot(b_lean_obj_arg path, uint8_t canvas, lean_obj_arg w) {  /* a PNG shot, as above */
  MAIN(if (!canvas) snprintf(g_shot, sizeof g_shot, "%s", lean_string_cstr(path));
    else if (g_w) { Image im = LoadImageFromTexture(g_canvas.texture); ImageFlipVertical(&im);
      ExportImage(im, lean_string_cstr(path)); UnloadImage(im); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* Draw the PNG `over` into the PNG `base` at the pixel rect x y w h (scaled), saved in place: a web tab's
 * page snapshot over a window shot; with `same`, only over's own rect x y w h (the window shot put back
 * where a page has a hole: the window shows there). CPU images only, any thread. 1 = done. */
LEAN_EXPORT lean_obj_res ideil_gui_shot_overlay(b_lean_obj_arg base, b_lean_obj_arg over, uint8_t same,
    uint32_t x, uint32_t y, uint32_t w, uint32_t h, lean_obj_arg wo) {
  Image b = LoadImage(lean_string_cstr(base)), o = LoadImage(lean_string_cstr(over)); int ok = b.data && o.data;
  Rectangle d = {x, y, w, h};
  if (ok) { ImageDrawImagePro(&b, o, same ? d : (Rectangle){0, 0, o.width, o.height}, d, (Vector2){0, 0}, 0, WHITE);
    ok = ExportImage(b, lean_string_cstr(base)); }
  if (b.data) UnloadImage(b); if (o.data) UnloadImage(o);
  return lean_io_result_mk_ok(lean_box(ok));
}
/* Decorations (IdeilGui.Raylib packs `Deco`), in cells: kind 0 hline (a row, b col, c len, d edge),
 * 1 vline (a col, b row, c len, d edge), 2 box, 3 filled box (a col, b row, c w, d h; e radius in
 * points); edge 0 top 1 bottom 2 left 3 right; flags bit 0 thick, bit 1 top corners only. */
typedef struct { uint8_t kind, d, flags; uint16_t a, b, c, h, e; uint32_t color; } Deco;
static Deco g_decos[4096];
static int g_ndecos = 0;
LEAN_EXPORT lean_obj_res ideil_gui_deco_clear(lean_obj_arg w) {  /* the store emptied */
  MAIN(g_ndecos = 0;); return lean_io_result_mk_ok(lean_box(0));
}
/* Append one decoration (fields as above; at most 4096). */
LEAN_EXPORT lean_obj_res ideil_gui_deco(uint32_t kind, uint32_t a, uint32_t b, uint32_t c,
    uint32_t d, uint32_t e, uint32_t color, uint32_t flags, lean_obj_arg w) {
  MAIN(if (g_ndecos < 4096) g_decos[g_ndecos++] = (Deco){kind, kind < 2 ? d : 0, flags, a, b, c,
      kind < 2 ? 0 : d, e, color};);
  return lean_io_result_mk_ok(lean_box(0));
}
/* Draw the stored decorations in window points (k = points per canvas pixel), over the blit. */
void ideil_gui_replay_decos(float k) {
  float cw = g_cw * k, ch = g_ch * k;
  for (int i = 0; i < g_ndecos; i++) {
    Deco *p = &g_decos[i]; Color col = GetColor(p->color); float t = (p->flags & 1) ? 2 : 1;
    if (p->kind == 0) {
      float y = p->d == 0 ? p->a * ch + t / 2 : (p->a + 1) * ch - t / 2;
      DrawLineEx((Vector2){p->b * cw, y}, (Vector2){(p->b + p->c) * cw, y}, t, col);
    } else if (p->kind == 1) {
      float x = p->d == 2 ? p->a * cw + t / 2 : (p->a + 1) * cw - t / 2;
      DrawLineEx((Vector2){x, p->b * ch}, (Vector2){x, (p->b + p->c) * ch}, t, col);
    } else {
      Rectangle r = {p->a * cw, p->b * ch, p->c * cw, p->h * ch}, big = r;
      float m = r.width < r.height ? r.width : r.height, rd = m > 0 ? 2.0f * p->e / m : 0;
      if (rd > 1) rd = 1;
      if (p->kind == 3) { DrawRectangleRounded(r, rd, 6, col); continue; }
      int top = p->flags & 2;
      if (top) { big.height += 2 * p->e + 2; ideil_gui_scissor((int)r.x, (int)r.y, (int)r.width + 1, (int)r.height); }
      DrawRectangleRoundedLinesEx(big, rd, 6, t, col);
      if (top) EndScissorMode();
    }
  }
}
#endif
