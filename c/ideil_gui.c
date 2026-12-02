/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's window on raylib and GLFW: its opening, the keys' drain, the close button, its closing, the
 * event poll, the display's refresh rate, the live-resize hook and the window as an NSWindow. The native
 * build (ideil-gui-metal) has c/ideil_gui_nwin.m in its place; the frame itself is c/ideil_gui_frame.c's,
 * drawn through c/ideil_r.h. Every call runs on the main thread via MAIN (c/ideil_gui_main.c). The
 * window's coordinates are points. C: raylib's window calls are C API. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <raylib.h>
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
    ideil_gui_cells_init(cw, ch, fs, lean_string_cstr(font)););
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
  MAIN(ideil_gui_unload(); CloseWindow(););
  return lean_io_result_mk_ok(lean_box(0));
}
/* The window's display's refresh rate in Hz (raylib's GetMonitorRefreshRate; 0 when unknown). */
int ideil_gui_display_hz(void) { return GetMonitorRefreshRate(GetCurrentMonitor()); }
/* The event poll (GLFW's, through raylib's PollInputEvents): the callbacks fill the input queues the
 * step then drains (c/ideil_gui_keys.c, c/ideil_gui_mbtn.c); AppKit dispatches every queued event, a live
 * resize among them (c/ideil_gui_live.m). */
LEAN_EXPORT lean_obj_res ideil_gui_poll_events(lean_obj_arg w) {
  MAIN(ideil_gui_stamp_poll(); ideil_gui_in_poll = 1; PollInputEvents(); ideil_gui_in_poll = 0;);
  return lean_io_result_mk_ok(lean_box(0));
}
void *ideil_gui_nswindow(void) { return GetWindowHandle(); }  /* the editor window (an NSWindow) */
typedef struct GLFWwindow GLFWwindow;  /* GLFW (bundled in libraylib.a; no glfw3.h installed) */
typedef void (*SizeFn)(GLFWwindow *, int, int); typedef void (*ScaleFn)(GLFWwindow *, float, float);
GLFWwindow *glfwGetCurrentContext(void);
SizeFn glfwSetWindowSizeCallback(GLFWwindow *, SizeFn); ScaleFn glfwSetWindowContentScaleCallback(GLFWwindow *, ScaleFn);
static SizeFn g_size; static ScaleFn g_scale; static void (*g_live)(void);
static void on_size(GLFWwindow *w, int a, int b) { if (g_size) g_size(w, a, b); g_live(); }  /* raylib's, then fn */
static void on_scale(GLFWwindow *w, float a, float b) { if (g_scale) g_scale(w, a, b); g_live(); }  /* the same */
/* After InitWindow (main thread): `fn` after each size or backing-scale change, chained after raylib's. */
void ideil_gui_live_attach(void (*fn)(void)) {
  GLFWwindow *w = glfwGetCurrentContext();
  if (!w || !fn) return;
  g_live = fn; g_size = glfwSetWindowSizeCallback(w, on_size); g_scale = glfwSetWindowContentScaleCallback(w, on_scale);
}
#endif
