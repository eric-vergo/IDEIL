/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's mouse events, pointer shape, clipboard, window title and size, and DPI scale. Every raylib call runs on the
 * main thread via MAIN (c/ideil_gui_main.c); decoding (pixels to cells, kinds, modifiers) is Lean
 * (IdeilGui.Mouse). C: raylib returns Vector2 by value and must be called on the main thread. */
#ifdef __APPLE__
#include <math.h>
#include <stdlib.h>
#include "ideil_gui.h"
#include <raylib.h>
void ideil_gui_stamp_take(void);  /* c/ideil_gui_trace.c: the drained input's arrival goes to this frame */
lean_object *ideil_gui_push3(lean_object *a, uint32_t hdr, uint32_t x, uint32_t y) {  /* one event's 3 words */
  a = lean_array_push(a, lean_box_uint32(hdr));
  a = lean_array_push(a, lean_box_uint32(x));
  return lean_array_push(a, lean_box_uint32(y));
}
/* Events since the last frame, 3 words each as in IdeilGui.Mouse: hdr (bits 0-2 kind:
 * 0 press, 1 release, 2 drag, 3 wheel up, 4 wheel down, 5 moved, 6/7 wheel left/right; bits 3-4 button; bit 5
 * shift, 6 ctrl/cmd, 7 alt), x px, y px in canvas pixels (HiDPI: the window's points x scale). */
LEAN_EXPORT lean_obj_res ideil_gui_mouse(lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array();
  MAIN(ideil_gui_stamp_take(); int hk = ideil_gui_mouse_hooked(); Vector2 p = GetMousePosition(), d = GetMouseDelta(),
    wv = hk ? (Vector2){0, 0} : GetMouseWheelMoveV(); float wh = wv.y;
    uint32_t m = (IsKeyDown(KEY_LEFT_SHIFT) || IsKeyDown(KEY_RIGHT_SHIFT) ? 32u : 0) |
      (IsKeyDown(KEY_LEFT_CONTROL) || IsKeyDown(KEY_RIGHT_CONTROL) ||
       IsKeyDown(KEY_LEFT_SUPER) || IsKeyDown(KEY_RIGHT_SUPER) ? 64u : 0) |
      (IsKeyDown(KEY_LEFT_ALT) || IsKeyDown(KEY_RIGHT_ALT) ? 128u : 0);
    float k = g_w && GetScreenWidth() ? (float)g_w / GetScreenWidth() : 1;
    uint32_t x = p.x > 0 ? (uint32_t)(p.x * k) : 0, y = p.y > 0 ? (uint32_t)(p.y * k) : 0;
    int moved = d.x != 0 || d.y != 0;
    /* the window moved / resized under a still pointer: where it is now (not
     * under a step script: its pointer is the scripted one, the goldens stay deterministic) */
    double nx, ny; int now = !moved && ideil_gui_frame_changed() && !ideil_gui_scripted() ? ideil_gui_pointer_now(&nx, &ny) : -1;
    uint32_t seen = 0;  /* every press / release in order (c/ideil_gui_mbtn.c) */
    if (hk) a = ideil_gui_drain_edges(a, k, &seen);
    for (uint32_t b = 0; b < 3; b++) {
      uint32_t e = hk ? 7 : IsMouseButtonPressed(b) ? 0 : IsMouseButtonReleased(b) ? 1 : 7;
      if (e == 7 && !(seen >> b & 1) && IsMouseButtonDown(b) && moved) e = 2;
      if (e != 7) a = ideil_gui_push3(a, e | b << 3 | m, x, y);
    }
    /* each scroll event with its own size (c/ideil_gui_mbtn.c); without the hooks raylib's frame sum,
     * a wheel event's size in hundredths of a step in bits 8-23 (a trackpad's precise deltas) */
    if (hk) a = ideil_gui_drain_wheel(a, m, x, y);
    uint32_t ay = (uint32_t)(fminf(fabsf(wh), 655.f) * 100) << 8, ax = (uint32_t)(fminf(fabsf(wv.x), 655.f) * 100) << 8;
    if (wh > 0) a = ideil_gui_push3(a, 3 | 3u << 3 | m | ay, x, y);
    if (wh < 0) a = ideil_gui_push3(a, 4 | 3u << 3 | m | ay, x, y);
    if (wv.x > 0) a = ideil_gui_push3(a, 6 | 3u << 3 | m | ax, x, y); /* horizontal wheel (Shift-wheel on macOS) */
    if (wv.x < 0) a = ideil_gui_push3(a, 7 | 3u << 3 | m | ax, x, y);
    if (moved) a = ideil_gui_push3(a, 5 | 3u << 3 | m, x, y);
    if (now == 1) a = ideil_gui_push3(a, 5 | 3u << 3 | m, (uint32_t)(nx * k), (uint32_t)(ny * k));
    if (now == 0) a = ideil_gui_push3(a, 5 | 3u << 3 | 1u << 24, 0, 0););
  return lean_io_result_mk_ok(a);
}
/* The clipboard as UTF-8 text; "" when empty or not text. */
LEAN_EXPORT lean_obj_res ideil_gui_clipboard_get(lean_obj_arg w) {
  __block lean_object *s = NULL;
  MAIN(const char *t = GetClipboardText(); s = lean_mk_string(t ? t : ""););
  return lean_io_result_mk_ok(s);
}
LEAN_EXPORT lean_obj_res ideil_gui_clipboard_set(b_lean_obj_arg text, lean_obj_arg w) {  /* UTF-8 text to the clipboard */
  MAIN(SetClipboardText(lean_string_cstr(text)););
  return lean_io_result_mk_ok(lean_box(0));
}
void ideil_gui_window_resize(int w, int h) { SetWindowSize(w, h); }  /* the content to w x h points */
LEAN_EXPORT lean_obj_res ideil_gui_set_title(b_lean_obj_arg title, lean_obj_arg w) {  /* the window's title */
  MAIN(SetWindowTitle(lean_string_cstr(title)););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Pointer shape: 0 default, 1 I-beam, 2 resize east-west, 3 pointing hand, 4 resize north-south. */
LEAN_EXPORT lean_obj_res ideil_gui_set_cursor(uint32_t kind, lean_obj_arg w) {
  static const int shapes[] = {MOUSE_CURSOR_DEFAULT, MOUSE_CURSOR_IBEAM, MOUSE_CURSOR_RESIZE_EW,
    MOUSE_CURSOR_POINTING_HAND, MOUSE_CURSOR_RESIZE_NS};
  MAIN(SetMouseCursor(shapes[kind < 5 ? kind : 0]););
  return lean_io_result_mk_ok(lean_box(0));
}
/* Window DPI scale in percent (100 = 1x, 200 = Retina or IDEIL_GUI_SCALE=2). */
LEAN_EXPORT lean_obj_res ideil_gui_dpi_scale(lean_obj_arg w) {
  __block uint32_t pct = 100;
  MAIN(pct = (uint32_t)(ideil_gui_dpi() * 100.0f + 0.5f););
  return lean_io_result_mk_ok(lean_box_uint32(pct));
}
#endif
