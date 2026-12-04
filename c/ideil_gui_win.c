/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI window's state: the shared globals of c/ideil_gui.h, cell size, render size, window size and
 * shots, through c/ideil_r.h. Every drawing call runs on the main thread via MAIN. C: the globals are C
 * memory the frame reads. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <string.h>
IdeilRTex *g_canvas;
int g_cw = 10, g_ch = 20, g_w = 0, g_h = 0;
/* The clear colour (the theme's editor background), 0xRRGGBBAA; the cursor's is Lean's (IdeilGui.Lower). */
uint32_t g_clear;  /* set by Lean (IdeilGui.Palette) before the first frame */
LEAN_EXPORT lean_obj_res ideil_gui_set_colors(uint32_t clear, lean_obj_arg w) {  /* the clear colour */
  MAIN(g_clear = clear;); return lean_io_result_mk_ok(lean_box(0));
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
/* A shot (IdeilGui.Shot writes the PNG): canvas = 0 asks ideil_gui_end to read back the window of this frame
 * (after the decorations and the cursor, render resolution); 1 reads back the canvas texture now (cells only).
 * The pixels wait in g_kept until ideil_gui_shot_take. */
int g_shot; static IdeilRImage g_kept; static int g_kept_rgb;
void ideil_gui_shot_keep(IdeilRImage *im, int rgb) {  /* main thread: the shot's pixels kept (the older ones freed) */
  ideil_r_image_free(&g_kept); g_kept = *im; g_kept_rgb = rgb; *im = (IdeilRImage){0};
}
LEAN_EXPORT lean_obj_res ideil_gui_shot(uint8_t canvas, lean_obj_arg w) {  /* a shot, as above */
  MAIN(if (!canvas) g_shot = 1;
    else if (g_w) { IdeilRImage im; if (ideil_r_readback(g_canvas, &im)) ideil_gui_shot_keep(&im, 0); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The kept shot as width, height and 1 when its alpha is to be dropped (32-bit little-endian each), then its
 * RGBA rows from the top; empty when there is none. It is no longer kept. */
LEAN_EXPORT lean_obj_res ideil_gui_shot_take(lean_obj_arg w) {
  __block IdeilRImage im = {0}; __block int rgb = 0;
  MAIN(im = g_kept; rgb = g_kept_rgb; g_kept = (IdeilRImage){0};);
  size_t n = im.px ? (size_t)im.w * im.h * 4 : 0; lean_object *b = lean_alloc_sarray(1, n ? n + 12 : 0, n ? n + 12 : 0);
  if (n) { uint32_t hd[3] = {(uint32_t)im.w, (uint32_t)im.h, (uint32_t)rgb};
    memcpy(lean_sarray_cptr(b), hd, 12); memcpy(lean_sarray_cptr(b) + 12, im.px, n); ideil_r_image_free(&im); }
  return lean_io_result_mk_ok(b);
}
/* Resize the window to w x h points; the canvas is cleared (the caller repaints everything). */
LEAN_EXPORT lean_obj_res ideil_gui_set_window(uint32_t ww, uint32_t wh, lean_obj_arg w) {
  MAIN(ideil_gui_window_resize((int)ww, (int)wh);
    if (g_w) { ideil_r_target(g_canvas, 1); ideil_r_clear(g_clear); ideil_r_target(NULL, 1); });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
