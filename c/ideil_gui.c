/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's frame: window, cell canvas, text runs, composition onto the window, keyboard poll. Every raylib
 * call runs on the main thread via MAIN (c/ideil_gui_main.c). The canvas and the cells are in render
 * (device) pixels; the window's coordinates are points. C: raylib takes structs by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <rlgl.h>
static int g_cx = -1, g_cy = -1;
/* Window of cols x rows cells of cw x ch points; the font at fs points x the DPI scale.
 * Lean then reads the metrics and sets the real cell size (c/ideil_gui_win.c). */
LEAN_EXPORT lean_obj_res ideil_gui_init(uint32_t cols, uint32_t rows, uint32_t cw, uint32_t ch,
    uint32_t fs, b_lean_obj_arg title, b_lean_obj_arg font, lean_obj_arg w) {
  const char *sc = getenv("IDEIL_GUI_SCALE"); int hi = !(sc && sc[0] == '1' && !sc[1]);  /* =1: a 1x backing store */
  MAIN(SetConfigFlags(FLAG_WINDOW_RESIZABLE | FLAG_VSYNC_HINT | (hi ? FLAG_WINDOW_HIGHDPI : 0));
    SetTraceLogLevel(LOG_ERROR); InitWindow(cols * cw, rows * ch, lean_string_cstr(title));
    SetTargetFPS(60); SetExitKey(KEY_NULL); ideil_gui_hook_keys(); SetWindowMinSize(640, 420);  /* points */
    ideil_gui_batch_init();  /* c/ideil_gui_shape.c */
    ideil_gui_cocoa_activate();  /* Dock app, frontmost (c/ideil_gui_menu.m) */
    ideil_gui_title_unify();  /* one title row (c/ideil_gui_titlebar.m) */
    float k = ideil_gui_dpi();
    g_cw = (int)(cw * k); g_ch = (int)(ch * k);
    ideil_gui_load_font(lean_string_cstr(font), (int)(fs * k + 0.5f)););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Returns true when the canvas was (re)created: the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_begin(lean_obj_arg w) {
  __block int lost = 0;
  MAIN(int sw = ideil_gui_render_w(), sh = ideil_gui_render_h();  /* 2x offscreen under IDEIL_GUI_SCALE=2 */
    if (ideil_gui_dyn_reload() | ideil_gui_live_taken()) lost = 1;  /* new glyph fonts; a live frame drew */
    if (sw != g_w || sh != g_h) {
      if (g_w) UnloadRenderTexture(g_canvas);
      g_canvas = LoadRenderTexture(sw, sh); g_w = sw; g_h = sh; lost = 1;
    }
    BeginTextureMode(g_canvas); if (lost) ClearBackground(g_clear););
  g_cx = g_cy = -1;
  return lean_io_result_mk_ok(lean_box(lost));
}
/* A run of cells at (col, row) on the canvas: background bg, text fg (0xRRGGBBAA); flags 1 bold, 2 underline,
 * 8 one wide character over two cells. Glyphs from the CoreText atlas, else the raylib fonts. */
LEAN_EXPORT lean_obj_res ideil_gui_run(uint32_t col, uint32_t row, b_lean_obj_arg text,
    uint32_t fg, uint32_t bg, uint32_t flags, lean_obj_arg w) {
  MAIN(const char *p = lean_string_cstr(text); int x = col * g_cw, y = row * g_ch, n = 0, sz;
    for (const char *q = p; *q; q += sz) { GetCodepointNext(q, &sz); n++; }
    Color f = GetColor(fg);
    DrawRectangle(x, y, n * g_cw, g_ch, GetColor(bg));
    for (int i = 0; *p; p += sz, i++) {
      int cp = GetCodepointNext(p, &sz);
      if (cp == ' ') continue;
      int cells = flags & 8 ? 2 : 1;  /* a lone wide (CJK) character spans two cells */
      if (ideil_gui_mono_draw(cp, (float)(x + i * g_cw), (float)y, f, cells, flags & 1)) continue;
      ideil_gui_draw_cp(cp, (float)(x + i * g_cw), (float)y, f, cells);
      if (flags & 1) ideil_gui_draw_cp(cp, (float)(x + i * g_cw + 1), (float)y, f, cells);
    }
    if (flags & 2) DrawRectangle(x, y + g_ch - 2, n * g_cw, 1, f););
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_cursor(uint32_t col, uint32_t row, lean_obj_arg w) { g_cx = col; g_cy = row; return lean_io_result_mk_ok(lean_box(0)); }  /* the cell cursor, drawn by compose */
/* The canvas, the stored layers and the cursor onto the window (main thread, not swapped yet); also
 * the live-resize frame's (ideil_gui_present_only in c/ideil_gui_live.m). */
void ideil_gui_compose(void) {
  EndTextureMode(); BeginDrawing(); ClearBackground(g_clear); ideil_gui_target_begin();  /* the 2x target, if any */
  float k = g_w ? (float)GetScreenWidth() / g_w : 1;  /* canvas pixels -> window points */
  ideil_gui_replay_px_under(k); ideil_gui_blit(k);  /* cards, then the tiles */
  ideil_gui_replay_decos(k);  /* pane edges, tab boxes over the cells */
  ideil_gui_replay_images(k);  /* image tabs (c/ideil_gui_image.c) */
  ideil_gui_replay_px(k);  /* pixel chrome (c/ideil_gui_px.c) */
  if (g_cx >= 0) DrawRectangleV((Vector2){g_cx * g_cw * k, g_cy * g_ch * k},
    (Vector2){k < 1 ? 1 : 2, g_ch * k}, g_cursor);
  else ideil_gui_cursor_px(k);  /* the cursor at a point (c/ideil_gui_tiles.c) */
  ideil_gui_live_mark();  /* the size probe (IDEIL_GUI_LIVE_MARK=1) */
  if (!ideil_gui_target_end() && g_shot[0]) {  /* the whole window as drawn, before the swap */
    rlDrawRenderBatchActive(); Image im = LoadImageFromScreen();
    ExportImage(im, g_shot); UnloadImage(im); g_shot[0] = 0; }
}
LEAN_EXPORT lean_obj_res ideil_gui_end(lean_obj_arg w) {  /* compose and swap; a resize inside the poll draws live */
  MAIN(ideil_gui_compose(); ideil_gui_in_poll = 1; EndDrawing(); ideil_gui_in_poll = 0;);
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
LEAN_EXPORT lean_obj_res ideil_gui_close(lean_obj_arg w) {  /* every texture and font unloaded, the window closed */
  MAIN(if (g_w) UnloadRenderTexture(g_canvas); ideil_gui_unload_fonts();
    ideil_gui_images_unload(); ideil_gui_ui_unload(); ideil_gui_icons_unload(); ideil_gui_shape_unload(); ideil_gui_target_unload(); CloseWindow(););
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
