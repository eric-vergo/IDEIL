/* IDEIL GUI fonts (WP-14, moved here and extended in WP2-P8), linked only into ideil-gui.
 * Under 100 lines; see docs/PURITY.md. The monospace primary, then fallbacks for the glyphs it
 * lacks (∧ ⊢ ∀ ℕ ⟨⟩ ✓ ...); metrics from MeasureTextEx; zoom reloads the atlases. The loaders
 * run on the main thread (called inside MAIN blocks); the exports wrap themselves in MAIN. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_gui.h"
static Font g_fonts[3]; static int g_nfonts = 0;
static char g_path[1024];
/* ASCII, Latin-1, Greek, punctuation, sub/superscripts, letterlike, arrows, math, boxes,
 * geometric shapes, dingbats, misc math A (⟨⟩), arrows A (⟳), misc math B (⦃⦄), supplemental
 * operators (⩿), math alphanumerics (F1a, QA5-04); F-4 (QA6-403): misc symbols (⚠) and arrows B
 * (⤢) from the fixed fonts (Apple Symbols has them), not the zoom-dependent on-demand ones;
 * F (QA6-510): ƒ (U+0192, the OUTLINE kind glyph) */
static const int RANGES[][2] = {{0x20, 0x7e}, {0xa0, 0xff}, {0x192, 0x192}, {0x370, 0x3ff}, {0x2000, 0x206f},
  {0x2070, 0x209f}, {0x2100, 0x214f}, {0x2190, 0x21ff}, {0x2200, 0x22ff}, {0x2500, 0x25ff},
  {0x2600, 0x26ff}, {0x2700, 0x27bf}, {0x27c0, 0x27ff}, {0x2900, 0x297f}, {0x2980, 0x2aff},
  {0x1d400, 0x1d7ff}};
/* LoadFontEx with skyline packing (F1a, QA5-14): its row packing lets glyphs taller than the
 * size (●, ⦃, ∫) run into the next row, and their pixels show next to other glyphs. */
Font ideil_gui_load_cps(const char *path, int size, const int *cps, int n) {
  Font f = {0}; int sz = 0; unsigned char *d = LoadFileData(path, &sz);
  if (!d) return f;
  f.baseSize = size; f.glyphPadding = 4;
  f.glyphs = LoadFontData(d, sz, size, cps, n, FONT_DEFAULT, &f.glyphCount);
  UnloadFileData(d);
  if (!f.glyphs || f.glyphCount == 0) { f.glyphCount = 0; return f; }
  Image im = GenImageFontAtlas(f.glyphs, &f.recs, f.glyphCount, size, 4, 1);
  f.texture = LoadTextureFromImage(im); UnloadImage(im);
  return f;
}
/* `size` is in canvas pixels (HiDPI: physical). Small sizes get a 2x atlas (sharper). */
void ideil_gui_load_font(const char *path, int size) {
  if (path != g_path) { strncpy(g_path, path, sizeof g_path - 1); g_path[sizeof g_path - 1] = 0; }
  int n = 0, k = 0; size_t nr = sizeof RANGES / sizeof RANGES[0];
  for (size_t i = 0; i < nr; i++) n += RANGES[i][1] - RANGES[i][0] + 1;
  int *cps = malloc(sizeof(int) * n);
  for (size_t i = 0; i < nr; i++) for (int c = RANGES[i][0]; c <= RANGES[i][1]; c++) cps[k++] = c;
  const char *paths[] = {g_path, "/System/Library/Fonts/SFNSMono.ttf",
    "/System/Library/Fonts/Apple Symbols.ttf", "/Library/Fonts/Arial Unicode.ttf"};
  int atlas = size < 24 ? size * 2 : size;
  for (int i = 0; i < 4 && g_nfonts < 3; i++) {
    if (paths[i][0] == 0 || !FileExists(paths[i])) continue;
    if (i == 1 && g_nfonts == 1) continue;  /* a user font replaces SF Mono */
    Font f = ideil_gui_load_cps(paths[i], atlas, cps, n);
    if (f.glyphCount == 0 || f.texture.id == 0) continue;
    SetTextureFilter(f.texture, TEXTURE_FILTER_BILINEAR); g_fonts[g_nfonts++] = f;
  }
  free(cps);
  if (g_nfonts == 0) g_fonts[g_nfonts++] = GetFontDefault();
  g_fs = size;
}
/* The first font with a real glyph for `cp` (raylib maps missing glyphs to '?'). */
Font *ideil_gui_font_for(int cp) {
  Font *m = ideil_gui_math_for(cp); if (m) return m;  /* F-3 (QA6-214) */
  for (int i = 0; i < g_nfonts; i++)
    if (g_fonts[i].glyphs[GetGlyphIndex(g_fonts[i], cp)].value == cp) return &g_fonts[i];
  Font *d = ideil_gui_dyn_for(cp); return d ? d : &g_fonts[0];  /* F-A: on-demand fonts */
}
/* Draw `cp` in the cell at (x, y): a glyph whose ink or advance is wider than the cell is drawn
 * smaller so it stays inside it (fallback fonts are not monospace), a narrower one is centred
 * (F1a, QA5-04/14). Main thread (inside the caller's MAIN block). */
void ideil_gui_draw_cp(int cp, float x, float y, Color c, int cells) {
  Font *f = ideil_gui_font_for(cp); int gi = GetGlyphIndex(*f, cp);
  float k = (float)g_fs / (f->baseSize > 0 ? f->baseSize : g_fs), adv = f->glyphs[gi].advanceX * k;
  float ink = (f->glyphs[gi].offsetX + f->recs[gi].width) * k, w = adv > ink ? adv : ink, fs = (float)g_fs;
  float cw = (float)(g_cw * cells);
  if (w > cw) { fs = fs * cw / w; w = cw; }
  DrawTextCodepoint(*f, cp, (Vector2){x + (cw - w) / 2, y + (g_ch - fs) / 2}, fs, c);
}
void ideil_gui_unload_fonts(void) {
  for (int i = 0; i < g_nfonts; i++) if (g_fonts[i].texture.id != GetFontDefault().texture.id) UnloadFont(g_fonts[i]);
  g_nfonts = 0; ideil_gui_dyn_unload();
}
/* (cell width, line height) x100 in canvas pixels: "M" advance, 1.25 x the glyph height. */
static lean_object *metrics(void) {
  __block float w = 0, h = 0;
  MAIN(Vector2 m = MeasureTextEx(g_fonts[0], "M", (float)g_fs, 0); w = m.x; h = m.y;);
  if (w <= 0) w = g_fs * 0.6f;
  if (h <= 0) h = (float)g_fs;
  lean_object *p = lean_alloc_ctor(0, 2, 0);
  lean_ctor_set(p, 0, lean_box_uint32((uint32_t)(w * 100.0f + 0.5f)));
  lean_ctor_set(p, 1, lean_box_uint32((uint32_t)(h * 125.0f + 0.5f)));
  return p;
}
LEAN_EXPORT lean_obj_res ideil_gui_font_metrics(lean_obj_arg w) {
  return lean_io_result_mk_ok(metrics());
}
/* Reload the fonts at `px` canvas pixels; returns the new metrics. */
LEAN_EXPORT lean_obj_res ideil_gui_set_font_size(uint32_t px, lean_obj_arg w) {
  MAIN(ideil_gui_unload_fonts(); ideil_gui_load_font(g_path, (int)px););
  return lean_io_result_mk_ok(metrics());
}
#endif
