/* IDEIL GUI window state (WP2-P8; _shot and _size moved from c/ideil_gui.c), linked only into
 * ideil-gui. Under 100 lines; see docs/PURITY.md. Owns the shared globals of c/ideil_gui.h.
 * Every raylib call runs on the main thread via MAIN (c/ideil_gui_main.c). */
#ifdef __APPLE__
#include "ideil_gui.h"
RenderTexture2D g_canvas;
int g_cw = 10, g_ch = 20, g_fs = 16, g_w = 0, g_h = 0;
/* Set the cell size (canvas pixels). With cols > 0 the window is resized to cols x rows cells
 * (converted to window points); the canvas is cleared, the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_set_cell(uint32_t cw, uint32_t ch, uint32_t cols, uint32_t rows,
    lean_obj_arg w) {
  g_cw = cw > 0 ? (int)cw : 1; g_ch = ch > 0 ? (int)ch : 1;
  MAIN(if (cols > 0) {
      Vector2 s = GetWindowScaleDPI(); float k = s.x > 0 ? s.x : 1.0f;
      SetWindowSize((int)(cols * g_cw / k + 0.5f), (int)(rows * g_ch / k + 0.5f));
    }
    if (g_w) { BeginTextureMode(g_canvas); ClearBackground((Color){30, 30, 30, 255}); EndTextureMode(); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* (cols, rows): the render size (HiDPI: physical pixels) over the cell size. */
LEAN_EXPORT lean_obj_res ideil_gui_size(lean_obj_arg w) {
  __block int rw = 0, rh = 0; MAIN(rw = GetRenderWidth(); rh = GetRenderHeight(););
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(rw / g_cw)); lean_ctor_set(pair, 1, lean_box_uint32(rh / g_ch));
  return lean_io_result_mk_ok(pair);
}
/* Save the canvas (no cursor) as a PNG: evidence when screencapture has no permission. */
LEAN_EXPORT lean_obj_res ideil_gui_shot(b_lean_obj_arg path, lean_obj_arg w) {
  MAIN(if (g_w) { Image im = LoadImageFromTexture(g_canvas.texture); ImageFlipVertical(&im);
    ExportImage(im, lean_string_cstr(path)); UnloadImage(im); });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
