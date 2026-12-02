/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI window's state: the shared globals of c/ideil_gui.h, cell size, render size, window size and
 * shots, through c/ideil_r.h. Every drawing call runs on the main thread via MAIN. C: the globals are C
 * memory the frame reads. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
IdeilRTex *g_canvas;
int g_cw = 10, g_ch = 20, g_w = 0, g_h = 0;
/* The clear colour (the theme's editor background) and the text cursor's colour, 0xRRGGBBAA. */
uint32_t g_clear, g_cursor;  /* set by Lean (IdeilGui.Palette) before the first frame */
LEAN_EXPORT lean_obj_res ideil_gui_set_colors(uint32_t clear, uint32_t cursor, lean_obj_arg w) {  /* both, 0xRRGGBBAA */
  MAIN(g_clear = clear; g_cursor = cursor;); return lean_io_result_mk_ok(lean_box(0));
}
/* Set the cell size (canvas pixels). With cols > 0 the window is resized to cols x rows cells
 * (converted to window points) plus `band` points (the pixel status bar under the cells);
 * the canvas is cleared, the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_set_cell(uint32_t cw, uint32_t ch, uint32_t cols, uint32_t rows,
    uint32_t band, lean_obj_arg w) {
  g_cw = cw > 0 ? (int)cw : 1; g_ch = ch > 0 ? (int)ch : 1;
  MAIN(if (cols > 0) {
      float k = ideil_gui_dpi();
      ideil_gui_window_resize((int)(cols * g_cw / k + 0.5f), (int)(rows * g_ch / k + band + 0.5f));
    }
    if (g_w) { ideil_r_target(g_canvas, 1); ideil_r_clear(g_clear); ideil_r_target(NULL, 1); });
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
    else if (g_w) { IdeilRImage im;
      if (ideil_r_readback(g_canvas, &im)) { ideil_r_png_save(lean_string_cstr(path), &im, 0); ideil_r_image_free(&im); } });
  return lean_io_result_mk_ok(lean_box(0));
}
/* Draw the PNG `over` into the PNG `base` at the pixel rect x y w h (scaled), saved in place: a web tab's
 * page snapshot over a window shot; with `same`, only over's own rect x y w h (the window shot put back
 * where a page has a hole: the window shows there). CPU images only, any thread. 1 = done. */
LEAN_EXPORT lean_obj_res ideil_gui_shot_overlay(b_lean_obj_arg base, b_lean_obj_arg over, uint8_t same,
    uint32_t x, uint32_t y, uint32_t w, uint32_t h, lean_obj_arg wo) {
  int ok = ideil_r_png_overlay(lean_string_cstr(base), lean_string_cstr(over), same, (int)x, (int)y, (int)w, (int)h);
  return lean_io_result_mk_ok(lean_box(ok));
}
/* Resize the window to w x h points; the canvas is cleared (the caller repaints everything). */
LEAN_EXPORT lean_obj_res ideil_gui_set_window(uint32_t ww, uint32_t wh, lean_obj_arg w) {
  MAIN(ideil_gui_window_resize((int)ww, (int)wh);
    if (g_w) { ideil_r_target(g_canvas, 1); ideil_r_clear(g_clear); ideil_r_target(NULL, 1); });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
