/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The editor's cell glyphs from CoreText: a cell's code point comes from the shared atlas
 * (c/ideil_gui_uitext.c, font id 1: the editor font's file with CoreText's cascade for what it lacks),
 * its origin on a whole canvas pixel, the line box centred in the cell; a glyph wider than its cells is
 * rasterised at the size that fits, a narrower one centred. `IDEIL_UI_TEXT=stb` keeps the raylib path
 * (c/ideil_gui_font.c). Main thread only. C: raylib's DrawTexturePro takes structs by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc);  /* c/ideil_gui_ct.m */
void ideil_ct_set_font(int fid, const char *path);
static int g_em = 0; static float g_box = 0, g_asc = 0;
/* The editor font's file and em in canvas pixels (ideil_gui_load_font). */
void ideil_gui_mono_font(const char *path, int em) {
  ideil_ct_set_font(1, path); g_em = em;
  ideil_ct_metrics((float)em, 400, 1, &g_box, &g_asc);
}
/* The baseline's offset from a cell's top in canvas pixels (the math bitmaps sit on it,
 * c/ideil_gui_imgmem.c); the stb path's estimate without CoreText. */
float ideil_gui_mono_base(void) {
  if (!ideil_gui_uitext_on() || g_em <= 0) return g_ch * 0.5f + g_fs * 0.35f;
  return (g_ch - g_box) / 2 + g_asc;
}
/* The same for Lean (where an inline formula's baseline goes), in hundredths of a canvas pixel. */
LEAN_EXPORT lean_obj_res ideil_gui_mono_base_x100(lean_obj_arg w) {
  __block float b; MAIN(b = ideil_gui_mono_base();); return lean_io_result_mk_ok(lean_box_uint32((uint32_t)(b * 100 + 0.5f)));
}
/* Draw `cp` in the cell at (x, y) canvas pixels spanning `cells` cells; 0: not drawn (the caller
 * draws it the stb way). */
int ideil_gui_mono_draw(int cp, float x, float y, Color c, int cells, int bold) {
  if (!ideil_gui_uitext_on() || g_em <= 0) return 0;
  int wt = bold ? 700 : 400; float cw = (float)(g_cw * cells);
  IdeilGlyph *e = ideil_gui_glyph(cp, g_em, 1.0f, wt, 1);
  if (e->adv < 0) return 0;
  float sc = 1, box = g_box, asc = g_asc;
  if (e->adv > cw + 0.5f) {  /* a wide fallback glyph: the size that fits its cells */
    int em = (int)(g_em * cw / e->adv); if (em < 4) em = 4;
    e = ideil_gui_glyph(cp, em, 1.0f, wt, 1); sc = (float)em / g_em;
    if (e->adv < 0) return 0;
  }
  if (e->page < 0) return 1;  /* blank (space-like) */
  float gx = (float)(int)(x + (cw - e->adv) / 2 + 0.5f) + e->ox;
  float base = y + (g_ch - box) / 2 + asc - (1 - sc) * asc / 2;
  float gy = (float)(int)(base + 0.5f) - e->oy;
  DrawTexturePro(ideil_gui_glyph_page(e->page), (Rectangle){e->x, e->y, e->w, e->h},
    (Rectangle){gx, gy, e->w, e->h}, (Vector2){0, 0}, 0, c);
  return 1;
}
/* Rasterise the code points of the UTF-8 string `cps` at the editor's size, regular and bold, into the
 * atlas ahead of their first draw (the first frame of a file would otherwise rasterise every glyph it shows). */
LEAN_EXPORT lean_obj_res ideil_gui_mono_warm(b_lean_obj_arg cps, lean_obj_arg w) {
  const unsigned char *u = (const unsigned char *)lean_string_cstr(cps);
  MAIN(
    if (ideil_gui_uitext_on() && g_em > 0)
      for (const unsigned char *p = u; *p;) {
        int cp = *p, n = cp < 0x80 ? 0 : cp < 0xe0 ? 1 : cp < 0xf0 ? 2 : 3;
        cp &= n ? 0x3f >> n : 0x7f; p++;
        for (int i = 0; i < n && *p; i++, p++) cp = (cp << 6) | (*p & 0x3f);
        ideil_gui_glyph(cp, g_em, 1.0f, 400, 1); ideil_gui_glyph(cp, g_em, 1.0f, 700, 1);
      });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
