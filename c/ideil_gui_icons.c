/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Icons from the bundled Codicons font (vendor/codicons, CC BY 4.0; Lean finds the file:
 * `IdeilGui.Raylib.codiconPath`), drawn with CoreText as the text (c/ideil_gui_uitext.c, font id 2), the em
 * box's top-left at (x, y) points (Codicons are 1 em wide and ascend 1 em). Main thread only. C: raylib's
 * DrawTexturePro takes structs by value. */
#ifdef __APPLE__
#include <stdio.h>
#include "ideil_gui.h"
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
static char g_path[1024] = "";
static int g_ok = 0;
/* The font file; 1 when it exists (an empty path or a missing file: no icons, Lean draws text). */
LEAN_EXPORT lean_obj_res ideil_gui_icons_load(b_lean_obj_arg path, lean_obj_arg w) {
  const char *p = lean_string_cstr(path);
  MAIN(snprintf(g_path, sizeof g_path, "%s", p); g_ok = g_path[0] && FileExists(g_path); ideil_ct_set_font(2, g_path););
  return lean_io_result_mk_ok(lean_box(g_ok));
}
/* Draw icon `cp` of `size` points at (x, y) points; `kp` canvas pixels per point. 0: not drawn. */
int ideil_gui_icon_draw(int cp, float x, float y, int size, uint32_t rgba, float kp) {
  Color c = GetColor(rgba);
  if (!g_ok) return 0;
  IdeilGlyph *e = ideil_gui_glyph(cp, (int)(size * kp + 0.5f), kp, 400, 2);
  if (e->adv < 0) return 0;
  if (e->page < 0) return 1;
  float gx = (float)(int)(x * kp + 0.5f) + e->ox, gy = (float)(int)((y + size) * kp + 0.5f) - e->oy;
  DrawTexturePro(ideil_gui_glyph_page(e->page), (Rectangle){e->x, e->y, e->w, e->h},
    (Rectangle){gx / kp, gy / kp, e->w / kp, e->h / kp}, (Vector2){0, 0}, 0, c);
  return 1;
}
#endif
