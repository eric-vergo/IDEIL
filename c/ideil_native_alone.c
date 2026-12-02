/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * What the native view's test executable (ideil-native-test) links in place of the GUI's other parts:
 * the main thread's job loop (c/ideil_gui_main.c) and the idle wait (c/ideil_gui_idle.m) are the GUI's own,
 * and these stand in for the two parts of the GUI they call that draw (the cell run queue, empty here)
 * or resize (the live frame's poll flag, never set here). It also gives Lean raylib's image decoder
 * (c/ideil_r.h's ideil_r_decode), the one the native decoder must match byte for byte. C: the stand-ins
 * replace C entry points at the link. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include <lean/lean.h>
#include "ideil_r.h"
void ideil_gui_runq_drain(void) {}  /* no cell runs are queued: nothing draws */
int ideil_gui_in_poll = 0;  /* no live frame: the idle wait reads it */
/* raylib's decoder on an image file's bytes (`ext` its extension, ".png"): some (width, height, RGBA8), or
 * none; the same result type as IdeilGui.NativeView.decodeImage. */
LEAN_EXPORT lean_obj_res ideil_native_decode_raylib(b_lean_obj_arg ext, b_lean_obj_arg bytes, lean_obj_arg world) {
  IdeilRImage im;
  if (!ideil_r_decode(lean_string_cstr(ext), lean_sarray_cptr(bytes), (int)lean_sarray_size(bytes), &im))
    return lean_io_result_mk_ok(lean_box(0));
  size_t n = (size_t)im.w * im.h * 4;
  lean_object *b = lean_alloc_sarray(1, n, n);
  memcpy(lean_sarray_cptr(b), im.px, n); ideil_r_image_free(&im);
  lean_object *p = lean_alloc_ctor(0, 2, 0), *q = lean_alloc_ctor(0, 2, 0), *s = lean_alloc_ctor(1, 1, 0);
  lean_ctor_set(q, 0, lean_box_uint32((uint32_t)im.h)); lean_ctor_set(q, 1, b);
  lean_ctor_set(p, 0, lean_box_uint32((uint32_t)im.w)); lean_ctor_set(p, 1, q); lean_ctor_set(s, 0, p);
  return lean_io_result_mk_ok(s);
}
#endif
