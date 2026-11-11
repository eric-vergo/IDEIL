/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * Icons from the bundled Codicons font (vendor/codicons, CC BY 4.0; Lean finds the file:
 * `IdeilGui.Raylib.codiconPath`), U+EA60-ECFF, drawn with the em box's top-left at (x, y) points (Codicons
 * are 1 em wide and ascend 1 em). Main thread only. C: raylib's Font and Vector2 pass by value. */
#ifdef __APPLE__
#include <stdio.h>
#include "ideil_gui.h"
void ideil_ct_set_font(int fid, const char *path);  /* c/ideil_gui_ct.m */
#define CP0 0xEA60
#define NCP (0xED00 - CP0)
typedef struct { int px; Font f; } IconFont;
static IconFont g_icons[4]; static int g_nicons = 0;
static char g_path[1024] = "";
static int g_ok = 0;
/* The font file; 1 when it exists (an empty path or a missing file: no icons, Lean draws text). */
LEAN_EXPORT lean_obj_res ideil_gui_icons_load(b_lean_obj_arg path, lean_obj_arg w) {
  const char *p = lean_string_cstr(path);
  MAIN(snprintf(g_path, sizeof g_path, "%s", p); g_ok = g_path[0] && FileExists(g_path); ideil_ct_set_font(2, g_path););
  return lean_io_result_mk_ok(lean_box(g_ok));
}
static Font *icon_font(int px) {  /* the font at px pixels: 4 sizes cached, the oldest dropped */
  for (int i = 0; i < g_nicons; i++) if (g_icons[i].px == px) return &g_icons[i].f;
  if (!g_ok) return NULL;
  if (g_nicons == 4) { UnloadFont(g_icons[0].f); for (int i = 0; i < 3; i++) g_icons[i] = g_icons[i + 1]; g_nicons = 3; }
  static int cps[NCP]; for (int i = 0; i < NCP; i++) cps[i] = CP0 + i;
  Font f = ideil_gui_load_face(g_path, 0, px, 1, cps, NCP);
  if (f.glyphCount == 0) { g_ok = 0; return NULL; }
  g_icons[g_nicons] = (IconFont){px, f}; return &g_icons[g_nicons++].f;
}
/* Draw icon `cp` of `size` points at (x, y) points; `kp` canvas pixels per point. 0: not drawn. */
int ideil_gui_icon_draw(int cp, float x, float y, int size, Color c, float kp) {
  if (g_ok && ideil_gui_uitext_on()) {  /* CoreText, as the text (c/ideil_gui_uitext.c) */
    IdeilGlyph *e = ideil_gui_glyph(cp, (int)(size * kp + 0.5f), kp, 400, 2);
    if (e->adv < 0) return 0;
    if (e->page < 0) return 1;
    float gx = (float)(int)(x * kp + 0.5f) + e->ox, gy = (float)(int)((y + size) * kp + 0.5f) - e->oy;
    DrawTexturePro(ideil_gui_glyph_page(e->page), (Rectangle){e->x, e->y, e->w, e->h},
      (Rectangle){gx / kp, gy / kp, e->w / kp, e->h / kp}, (Vector2){0, 0}, 0, c);
    return 1;
  }
  Font *f = icon_font((int)(size * kp + 0.5f));
  if (!f || f->glyphs[GetGlyphIndex(*f, cp)].value != cp) return 0;
  DrawTextCodepoint(*f, cp, (Vector2){x, y}, f->baseSize / kp, c);
  return 1;
}
/* Main thread: every cached icon font unloaded. */
void ideil_gui_icons_unload(void) { for (int i = 0; i < g_nicons; i++) UnloadFont(g_icons[i].f); g_nicons = 0; }
#endif
