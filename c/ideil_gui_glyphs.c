/* IDEIL GUI on-demand fallback glyphs (F-A, QA6-A01), linked only into ideil-gui. Under 100
 * lines; see docs/PURITY.md. The fixed fonts of c/ideil_gui_font.c cover the Lean ranges; a code
 * point none of them has (CJK, Hangul, subscript letters like ₖ, ...) is remembered here, and the
 * next frame (ideil_gui_begin) reloads small fonts holding exactly the remembered code points from
 * a few system files, then asks Lean for a full repaint. The atlases stay small (only the glyphs
 * in use) instead of 20 000+ CJK glyphs per zoom step. Colour emoji (Apple Color Emoji is an sbix
 * .ttc) cannot be loaded by raylib's stb_truetype loader: they stay `?`. Main thread only. */
#ifdef __APPLE__
#include <stdlib.h>
#include "ideil_gui.h"
#define MAXMISS 4096
static int g_miss[MAXMISS], g_nmiss = 0, g_dirty = 0;
static Font g_dyn[5]; static int g_ndyn = 0;
/* .ttf/.otf files only (stb_truetype reads the first font of a .ttc as offset 0, which fails):
 * SF (ₖ ₘ ...), Arial Unicode (CJK, kana, Hangul, most of the BMP), AppleGothic (Hangul, CJK),
 * STIX Two Math (math alphanumerics, symbols), Courier New (final fix round, QA7-403: the
 * U+1D00-1DBF modifier letters ᵏ ᵢ ᵀ ᵒᵈ ᵐᵒᵖ, all 192, monospace; none of the others has them). */
static const char *FILES[] = {"/System/Library/Fonts/SFNS.ttf", "/Library/Fonts/Arial Unicode.ttf",
  "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
  "/System/Library/Fonts/Supplemental/AppleGothic.ttf",
  "/System/Library/Fonts/Supplemental/STIXTwoMath.otf",
  "/System/Library/Fonts/Supplemental/Courier New.ttf"};
static int has(Font *f, int cp) {
  return f->glyphCount > 0 && f->glyphs[GetGlyphIndex(*f, cp)].value == cp;
}
/* The on-demand font that has `cp`; NULL (and `cp` remembered for the next frame) otherwise. */
Font *ideil_gui_dyn_for(int cp) {
  for (int i = 0; i < g_ndyn; i++) if (has(&g_dyn[i], cp)) return &g_dyn[i];
  if (cp < 0x80) return NULL;
  for (int i = 0; i < g_nmiss; i++) if (g_miss[i] == cp) return NULL;  /* no file has it */
  if (g_nmiss < MAXMISS) { g_miss[g_nmiss++] = cp; g_dirty = 1; }
  return NULL;
}
/* F-3 (QA6-214): Mathematical Alphanumeric Symbols (U+1D400-1D7FF: 𝓝 𝔽 𝕜 𝒜) always come from
 * STIX Two Math, the whole block in one font, ahead of every other font (none of them has it). */
#define MATH0 0x1D400
#define NMATH 0x400
static Font g_math; static int g_mathOk = 0, g_mathWant = 0;
Font *ideil_gui_math_for(int cp) {
  if (cp < MATH0 || cp >= MATH0 + NMATH) return NULL;
  if (g_mathOk) return has(&g_math, cp) ? &g_math : NULL;
  if (!g_mathWant) { g_mathWant = 1; g_dirty = 1; }  /* loaded at the start of the next frame */
  return NULL;
}
static void math_load(int atlas) {
  const char *p = "/System/Library/Fonts/Supplemental/STIXTwoMath.otf";
  int cps[NMATH]; for (int i = 0; i < NMATH; i++) cps[i] = MATH0 + i;
  g_math = FileExists(p) ? ideil_gui_load_cps(p, atlas, cps, NMATH) : (Font){0};
  g_mathOk = g_math.glyphCount > 0 && g_math.texture.id != 0;
  if (g_mathOk) SetTextureFilter(g_math.texture, TEXTURE_FILTER_BILINEAR);
}
void ideil_gui_dyn_unload(void) {
  for (int i = 0; i < g_ndyn; i++) UnloadFont(g_dyn[i]);
  if (g_mathOk) UnloadFont(g_math);
  g_ndyn = 0; g_mathOk = 0; g_dirty = g_nmiss > 0 || g_mathWant;  /* zoom: reload at the new size */
}
/* At the start of a frame: (re)load when code points were added. Returns 1 when it did. */
int ideil_gui_dyn_reload(void) {
  if (!g_dirty) return 0;
  g_dirty = 0;
  if (g_mathWant && !g_mathOk) math_load(g_fs < 24 ? g_fs * 2 : g_fs);
  for (int i = 0; i < g_ndyn; i++) UnloadFont(g_dyn[i]);
  g_ndyn = 0;
  int atlas = g_fs < 24 ? g_fs * 2 : g_fs;  /* as ideil_gui_load_font */
  int nf = sizeof FILES / sizeof FILES[0];
  for (int i = 0; i < nf && g_ndyn < 5; i++) {
    if (!FileExists(FILES[i])) continue;
    if (i == 2 && FileExists(FILES[1])) continue;  /* one Arial Unicode */
    Font f = ideil_gui_load_cps(FILES[i], atlas, g_miss, g_nmiss);
    if (f.glyphCount == 0 || f.texture.id == 0) { if (f.glyphCount) UnloadFont(f); continue; }
    SetTextureFilter(f.texture, TEXTURE_FILTER_BILINEAR); g_dyn[g_ndyn++] = f;
  }
  return 1;
}
/* F-2: code points were remembered in the last frame: the idle loop draws one more frame. */
LEAN_EXPORT lean_obj_res ideil_gui_dyn_pending(lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box(g_dirty));
}
#endif
