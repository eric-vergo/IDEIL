/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The editor font (font id 1 of c/ideil_gui_ct.m: its file, with CoreText's cascade for what it lacks):
 * its em in canvas pixels (start and zoom), its line box and ascent there, which Lean's lowering of the
 * cell runs reads (IdeilGui.LowerText.runPrims), and its design numbers, from which Lean sets the cell
 * (`IdeilGui.cellAdvance`). Main thread only. C: CoreText is called through c/ideil_gui_ct.m. */
#ifdef __APPLE__
#include <string.h>
#include "ideil_gui.h"
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc);  /* c/ideil_gui_ct.m */
void ideil_ct_set_font(int fid, const char *path);
int ideil_ct_units(int fid, int *upm, int *height, int *adv);
static int g_em = 0; static float g_box = 0, g_asc = 0;
/* The editor font's em in canvas pixels, with its line box and ascent. */
static void set_em(int em) { g_em = em; ideil_ct_metrics((float)em, 400, 1, &g_box, &g_asc); }
/* The editor font's file and em in canvas pixels (the window's start, c/ideil_gui_frame.c). */
void ideil_gui_mono_font(const char *path, int em) { ideil_ct_set_font(1, path); set_em(em); }
/* The editor font at an em of `px` canvas pixels (zoom); Lean then reads `ideil_gui_font_units`. */
LEAN_EXPORT lean_obj_res ideil_gui_set_font_size(uint32_t px, lean_obj_arg w) {
  MAIN(set_em((int)px);); return lean_io_result_mk_ok(lean_box(0));
}
/* The em in canvas pixels, then the editor font's units per em, `hhea` ascent minus descent and advance of
 * `M` in font units (these three 0 when CoreText has no such numbers). */
LEAN_EXPORT lean_obj_res ideil_gui_font_units(lean_obj_arg w) {
  __block int em = 0, upm = 0, height = 0, adv = 0;
  MAIN(em = g_em; if (!ideil_ct_units(1, &upm, &height, &adv)) upm = height = adv = 0;);
  lean_object *a = lean_mk_empty_array();
  a = lean_array_push(a, lean_box_uint32((uint32_t)em)); a = lean_array_push(a, lean_box_uint32((uint32_t)upm));
  a = lean_array_push(a, lean_box_uint32((uint32_t)height)); a = lean_array_push(a, lean_box_uint32((uint32_t)adv));
  return lean_io_result_mk_ok(a);
}
/* The baseline's offset from a cell's top in canvas pixels (the math bitmaps sit on it,
 * c/ideil_gui_imgmem.c). */
float ideil_gui_mono_base(void) { return (g_ch - g_box) / 2 + g_asc; }
/* The same for Lean (where an inline formula's baseline goes), in hundredths of a canvas pixel. */
LEAN_EXPORT lean_obj_res ideil_gui_mono_base_x100(lean_obj_arg w) {
  __block float b; MAIN(b = ideil_gui_mono_base();); return lean_io_result_mk_ok(lean_box_uint32((uint32_t)(b * 100 + 0.5f)));
}
/* The em in canvas pixels, then the line box and the ascent there (float bits). */
LEAN_EXPORT lean_obj_res ideil_gui_mono_metrics(lean_obj_arg w) {
  __block int em = 0; __block float box = 0, asc = 0; MAIN(em = g_em; box = g_box; asc = g_asc;);
  uint32_t b, a; memcpy(&b, &box, 4); memcpy(&a, &asc, 4); lean_object *r = lean_mk_empty_array();
  r = lean_array_push(r, lean_box_uint32((uint32_t)em)); r = lean_array_push(r, lean_box_uint32(b));
  return lean_io_result_mk_ok(lean_array_push(r, lean_box_uint32(a)));
}
#endif
