/* IDEIL raylib shim (WP-14), linked only into ideil-gui. Under 100 lines; see docs/PURITY.md.
 * Every raylib call runs on the main thread via ideil_gui_on_main (c/ideil_gui_main.c). */
#ifdef __APPLE__
#include <lean/lean.h>
#include <raylib.h>
#include <stdlib.h>
void ideil_gui_on_main(void (^b)(void));
#define MAIN(...) ideil_gui_on_main(^{ __VA_ARGS__ })
void ideil_gui_load_font(const char *path, int size);  /* c/ideil_gui_main.c */
Font *ideil_gui_font_for(int cp); void ideil_gui_unload_fonts(void);
static RenderTexture2D g_canvas; static int g_cw = 10, g_ch = 20, g_fs = 16, g_w = 0, g_h = 0;
static int g_cx = -1, g_cy = -1;
static const Color BG = {30, 30, 30, 255};
LEAN_EXPORT lean_obj_res ideil_gui_init(uint32_t cols, uint32_t rows, uint32_t cw, uint32_t ch,
    b_lean_obj_arg title, b_lean_obj_arg font, lean_obj_arg w) {
  g_cw = cw; g_ch = ch; g_fs = ch * 4 / 5;
  MAIN(SetConfigFlags(FLAG_WINDOW_RESIZABLE | FLAG_VSYNC_HINT); SetTraceLogLevel(LOG_ERROR);
    InitWindow(cols * cw, rows * ch, lean_string_cstr(title));
    SetTargetFPS(60); SetExitKey(KEY_NULL); ideil_gui_load_font(lean_string_cstr(font), g_fs););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Returns true when the canvas was (re)created: the caller repaints everything. */
LEAN_EXPORT lean_obj_res ideil_gui_begin(lean_obj_arg w) {
  __block int lost = 0;
  MAIN(int sw = GetScreenWidth(), sh = GetScreenHeight();
    if (sw != g_w || sh != g_h) {
      if (g_w) UnloadRenderTexture(g_canvas);
      g_canvas = LoadRenderTexture(sw, sh); g_w = sw; g_h = sh; lost = 1;
    }
    BeginTextureMode(g_canvas); if (lost) ClearBackground(BG););
  g_cx = g_cy = -1;
  return lean_io_result_mk_ok(lean_box(lost));
}
LEAN_EXPORT lean_obj_res ideil_gui_run(uint32_t col, uint32_t row, b_lean_obj_arg text,
    uint32_t fg, uint32_t bg, uint32_t flags, lean_obj_arg w) {
  MAIN(const char *p = lean_string_cstr(text); int x = col * g_cw, y = row * g_ch, n = 0, sz;
    for (const char *q = p; *q; q += sz) { GetCodepointNext(q, &sz); n++; }
    Color f = GetColor(fg);
    DrawRectangle(x, y, n * g_cw, g_ch, GetColor(bg));
    for (int i = 0; *p; p += sz, i++) {
      int cp = GetCodepointNext(p, &sz);
      if (cp == ' ') continue;
      Vector2 at = {(float)(x + i * g_cw), (float)(y + (g_ch - g_fs) / 2)};
      DrawTextCodepoint(*ideil_gui_font_for(cp), cp, at, (float)g_fs, f);
      if (flags & 1) { at.x += 1; DrawTextCodepoint(*ideil_gui_font_for(cp), cp, at, (float)g_fs, f); }
    }
    if (flags & 2) DrawRectangle(x, y + g_ch - 2, n * g_cw, 1, f););
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_cursor(uint32_t col, uint32_t row, lean_obj_arg w) {
  g_cx = col; g_cy = row; return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_end(lean_obj_arg w) {
  MAIN(EndTextureMode(); BeginDrawing(); ClearBackground(BG);
    DrawTextureRec(g_canvas.texture, (Rectangle){0, 0, (float)g_w, (float)-g_h}, (Vector2){0, 0}, WHITE);
    if (g_cx >= 0) DrawRectangle(g_cx * g_cw, g_cy * g_ch, 2, g_ch, (Color){255, 200, 0, 255});
    EndDrawing(););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Events packed as in IdeilGui.Keys: bit 30 char, bit 24 ctrl/cmd, bit 25 shift. */
LEAN_EXPORT lean_obj_res ideil_gui_poll(lean_obj_arg w) {
  static const int rep[] = {KEY_BACKSPACE, KEY_DELETE, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN,
    KEY_PAGE_UP, KEY_PAGE_DOWN, KEY_ENTER, KEY_TAB};
  __block lean_object *a = lean_mk_empty_array();
  MAIN(int k; uint32_t mods = (IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL) ||
      IsKeyDown(KEY_LEFT_SUPER) || IsKeyDown(KEY_RIGHT_SUPER) ? 1u << 24 : 0) |
      (IsKeyDown(KEY_LEFT_SHIFT) || IsKeyDown(KEY_RIGHT_SHIFT) ? 1u << 25 : 0) | (IsKeyDown(KEY_LEFT_ALT) || IsKeyDown(KEY_RIGHT_ALT) ? 1u << 26 : 0);
    while ((k = GetKeyPressed()) != 0) a = lean_array_push(a, lean_box_uint32(k | mods));
    for (size_t i = 0; i < sizeof rep / sizeof rep[0]; i++)
      if (IsKeyPressedRepeat(rep[i])) a = lean_array_push(a, lean_box_uint32(rep[i] | mods));
    while ((k = GetCharPressed()) != 0) a = lean_array_push(a, lean_box_uint32(k | mods | 1u << 30)););
  return lean_io_result_mk_ok(a);
}
LEAN_EXPORT lean_obj_res ideil_gui_should_close(lean_obj_arg w) {
  __block int c = 0; MAIN(c = WindowShouldClose(););
  return lean_io_result_mk_ok(lean_box(c ? 1 : 0));
}
LEAN_EXPORT lean_obj_res ideil_gui_size(lean_obj_arg w) {  /* (cols, rows) */
  __block int sw = 0, sh = 0; MAIN(sw = GetScreenWidth(); sh = GetScreenHeight(););
  lean_object *pair = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(pair, 0, lean_box_uint32(sw / g_cw)); lean_ctor_set(pair, 1, lean_box_uint32(sh / g_ch));
  return lean_io_result_mk_ok(pair);
}
/* Save the canvas (no cursor) as a PNG: evidence when screencapture has no permission. */
LEAN_EXPORT lean_obj_res ideil_gui_shot(b_lean_obj_arg path, lean_obj_arg w) {
  MAIN(Image im = LoadImageFromTexture(g_canvas.texture); ImageFlipVertical(&im);
    ExportImage(im, lean_string_cstr(path)); UnloadImage(im););
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_close(lean_obj_arg w) {
  MAIN(if (g_w) UnloadRenderTexture(g_canvas); ideil_gui_unload_fonts(); CloseWindow(););
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
