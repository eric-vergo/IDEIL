/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The mouse words of IdeilGui.Mouse that the GLFW hooks (c/ideil_gui_mbtn.c, c/ideil_gui_input.c) and the
 * native view's queue (c/ideil_native_queue.c) both pack: one event's three words, and the words of one
 * scroll event. One copy, so both input paths give the same words for the same offsets. Any thread (the
 * callers hold the main thread). C: plain Lean arrays. */
#ifdef __APPLE__
#include <lean/lean.h>
#include <stdint.h>
/* One event's 3 words (header, x, y) appended to `a`. */
lean_object *ideil_gui_push3(lean_object *a, uint32_t hdr, uint32_t x, uint32_t y) {
  a = lean_array_push(a, lean_box_uint32(hdr));
  a = lean_array_push(a, lean_box_uint32(x));
  return lean_array_push(a, lean_box_uint32(y));
}
/* A size in hundredths of a step, rounded (GLFW's 0.1 x points is inexact), at most 16 bits; 0 for NaN (no
 * step: the conversion of NaN to an integer is undefined). Modelled by IdeilGui.Mouse.wheelHund. */
static uint32_t hund(double v) {
  if (v != v) return 0;
  double a = v < 0 ? -v : v; return a > 655.35 ? 65535u : (uint32_t)(a * 100 + 0.5); }
/* One scroll event's offsets (dx, dy: lines, or 0.1 x points for precise deltas) appended to `a`: 3 words
 * per axis it moved, the vertical first; the second word of an event that moved both axes has bit 25 (the
 * decoder keeps the larger axis). `m` is the modifier bits, (x, y) the pointer in canvas pixels. */
lean_object *ideil_gui_wheel_words(lean_object *a, double dx, double dy, uint32_t m, uint32_t x, uint32_t y) {
  uint32_t ay = hund(dy) << 8, ax = hund(dx) << 8, pair = ay && ax ? 1u << 25 : 0;
  if (ay) a = ideil_gui_push3(a, (dy > 0 ? 3 : 4) | 3u << 3 | m | ay, x, y);
  if (ax) a = ideil_gui_push3(a, (dx > 0 ? 6 : 7) | 3u << 3 | m | ax | pair, x, y);
  return a;
}
#endif
