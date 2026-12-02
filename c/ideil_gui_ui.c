/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The UI text's measurements for Lean: a string's width and each character's advance in the UI font, from
 * the CoreText glyphs that c/ideil_gui_uitext.c draws with (so Lean's `UiMetrics` is exact). Main thread. C:
 * the measurement shares the atlas's state. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
static float kpt(void) { return ideil_gui_dpi(); }  /* canvas pixels per point (2 with IDEIL_GUI_SCALE=2) */
/* Width of `text` (points x 100). */
LEAN_EXPORT lean_obj_res ideil_gui_ui_measure(b_lean_obj_arg text, uint32_t size, uint32_t weight, lean_obj_arg w) {
  __block float r = 0;
  MAIN(r = ideil_gui_uitext(lean_string_cstr(text), 0, 0, size, weight, 0xFFFFFFFFu, 0, kpt()););
  return lean_io_result_mk_ok(lean_box_uint32((uint32_t)(r * 100 + 0.5f)));
}
/* For `UiMetrics`: the line box height, then each character's advance (points x 100). */
LEAN_EXPORT lean_obj_res ideil_gui_ui_advances(b_lean_obj_arg text, uint32_t size, uint32_t weight, lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array(); __block const char *s = lean_string_cstr(text);
  MAIN(float k = kpt(); float box = ideil_gui_uitext_box(size, weight);
    a = lean_array_push(a, lean_box_uint32((uint32_t)(box * 100 + 0.5f))); int sz;
    for (; *s; s += sz) { char b[8] = {0}; GetCodepointNext(s, &sz); memcpy(b, s, sz);
      a = lean_array_push(a, lean_box_uint32((uint32_t)(ideil_gui_uitext(b, 0, 0, size, weight, 0xFFFFFFFFu, 0, k) * 100 + 0.5f))); });
  return lean_io_result_mk_ok(a);
}
#endif
