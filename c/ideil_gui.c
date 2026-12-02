/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's frame: window, cell canvas, composition onto the window, the keys' drain. The window and its
 * input are raylib's; the canvas and the frame are drawn through c/ideil_r.h. Every call runs on the main
 * thread via MAIN (c/ideil_gui_main.c). The canvas and the cells are in render (device) pixels; the window's
 * coordinates are points. C: raylib's window calls are C API. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <raylib.h>
static int g_cx = -1, g_cy = -1;
void ideil_gui_stamp_begin(void); void ideil_gui_end_frame(void);  /* c/ideil_gui_trace.c */
/* Window of cols x rows cells of cw x ch points; the editor font `font` at fs points x the DPI scale.
 * Lean then reads the font's numbers and sets the real cell size (c/ideil_gui_monotext.c, c/ideil_gui_win.c). */
LEAN_EXPORT lean_obj_res ideil_gui_init(uint32_t cols, uint32_t rows, uint32_t cw, uint32_t ch,
    uint32_t fs, b_lean_obj_arg title, b_lean_obj_arg font, lean_obj_arg w) {
  const char *sc = getenv("IDEIL_GUI_SCALE"); int hi = !(sc && sc[0] == '1' && !sc[1]);  /* =1: a 1x backing store */
  MAIN(SetConfigFlags(FLAG_WINDOW_RESIZABLE | FLAG_VSYNC_HINT | (hi ? FLAG_WINDOW_HIGHDPI : 0));
    SetTraceLogLevel(LOG_ERROR); InitWindow(cols * cw, rows * ch, lean_string_cstr(title));
    SetExitKey(KEY_NULL);  /* no SetTargetFPS: the pace is c/ideil_gui_pace.c's */
    ideil_gui_hook_keys(); SetWindowMinSize(640, 420);  /* points */
    ideil_r_init();  /* the drawing backend (c/ideil_r.h) */
    ideil_gui_cocoa_activate();  /* Dock app, frontmost (c/ideil_gui_menu.m) */
    ideil_gui_title_unify();  /* one title row (c/ideil_gui_titlebar.m) */
    float k = ideil_gui_dpi();
    g_cw = (int)(cw * k); g_ch = (int)(ch * k);
    ideil_gui_mono_font(lean_string_cstr(font), (int)(fs * k + 0.5f)););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Returns true when the canvas was (re)created: the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_begin(lean_obj_arg w) {
  __block int lost = 0;
  MAIN(ideil_gui_stamp_begin(); int sw = ideil_gui_render_w(), sh = ideil_gui_render_h();  /* 2x offscreen under IDEIL_GUI_SCALE=2 */
    if (ideil_gui_live_taken()) lost = 1;  /* a live frame drew */
    if (sw != g_w || sh != g_h) {
      if (g_w) ideil_r_texture_free(g_canvas);
      g_canvas = ideil_r_target_new(sw, sh); g_w = sw; g_h = sh; lost = 1;
    }
    ideil_r_target(g_canvas, 1); if (lost) ideil_r_clear(g_clear););
  g_cx = g_cy = -1;
  return lean_io_result_mk_ok(lean_box(lost));
}
/* The cell runs (ideil_gui_run): c/ideil_gui_runq.c. */
LEAN_EXPORT lean_obj_res ideil_gui_cursor(uint32_t col, uint32_t row, lean_obj_arg w) { g_cx = col; g_cy = row; return lean_io_result_mk_ok(lean_box(0)); }  /* the cell cursor, drawn by compose */
/* The canvas, the stored layers and the cursor onto the window (main thread, not swapped yet); also
 * the live-resize frame's (ideil_gui_present_only in c/ideil_gui_live.m). */
void ideil_gui_compose(void) {
  ideil_r_frame_begin(); ideil_r_clear(g_clear); ideil_gui_target_begin();  /* the 2x target, if any */
  int sw, sh; ideil_r_window_points(&sw, &sh);
  float k = g_w ? (float)sw / g_w : 1;  /* canvas pixels -> window points */
  ideil_gui_replay_px_under(k); ideil_gui_blit(k);  /* cards, then the tiles */
  ideil_gui_replay_decos(k);  /* pane edges, tab boxes over the cells */
  ideil_gui_replay_images(k);  /* image tabs (c/ideil_gui_image.c) */
  ideil_gui_replay_px(k);  /* pixel chrome (c/ideil_gui_px.c) */
  if (g_cx >= 0) ideil_r_rect((IdeilRRect){g_cx * g_cw * k, g_cy * g_ch * k, k < 1 ? 1 : 2, g_ch * k}, g_cursor);
  else ideil_gui_cursor_px(k);  /* the cursor at a point (c/ideil_gui_tiles.c) */
  ideil_gui_live_mark();  /* the size probe (IDEIL_GUI_LIVE_MARK=1) */
  if (!ideil_gui_target_end() && g_shot[0]) {  /* the whole window as drawn, before the swap */
    ideil_r_flush(); IdeilRImage im;
    if (ideil_r_readback(NULL, &im)) { ideil_r_png_save(g_shot, &im, 0); ideil_r_image_free(&im); }
    g_shot[0] = 0; }
}
/* Compose, swap and wait to the display's pace (EndDrawing's steps less the event poll, stamped:
 * c/ideil_gui_trace.c); the poll is the next step's first call (ideil_gui_poll_events). */
LEAN_EXPORT lean_obj_res ideil_gui_end(lean_obj_arg w) {
  MAIN(ideil_gui_compose(); ideil_gui_end_frame(););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Events packed as in IdeilGui.Keys: bit 30 char, bit 24 ctrl/cmd, bit 25 shift, 26 alt, 27 cmd. */
LEAN_EXPORT lean_obj_res ideil_gui_poll(lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array();
  MAIN(uint32_t mods = (IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL) ||
      IsKeyDown(KEY_LEFT_SUPER) || IsKeyDown(KEY_RIGHT_SUPER) ? 1u << 24 : 0) |
      (IsKeyDown(KEY_LEFT_SHIFT) || IsKeyDown(KEY_RIGHT_SHIFT) ? 1u << 25 : 0) | (IsKeyDown(KEY_LEFT_ALT) || IsKeyDown(KEY_RIGHT_ALT) ? 1u << 26 : 0) |
      (IsKeyDown(KEY_LEFT_SUPER) || IsKeyDown(KEY_RIGHT_SUPER) ? 1u << 27 : 0);
    a = ideil_gui_drain_keys(a, mods););  /* keys and chars in arrival order (c/ideil_gui_keys.c) */
  return lean_io_result_mk_ok(a);
}
LEAN_EXPORT lean_obj_res ideil_gui_should_close(lean_obj_arg w) {  /* the window's close button was pressed */
  __block int c = 0; MAIN(c = WindowShouldClose();); return lean_io_result_mk_ok(lean_box(c ? 1 : 0));
}
LEAN_EXPORT lean_obj_res ideil_gui_close(lean_obj_arg w) {  /* every texture unloaded, the window closed */
  MAIN(if (g_w) ideil_r_texture_free(g_canvas);
    ideil_gui_images_unload(); ideil_gui_uitext_unload(); ideil_r_shutdown(); ideil_gui_target_unload(); CloseWindow(););
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
