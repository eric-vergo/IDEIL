/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * UI text without CoreText (IDEIL_UI_TEXT=stb; else c/ideil_gui_uitext.c): SF Pro, bold Helvetica Neue Bold,
 * glyphs it lacks from the editor's chain, drawn and measured with the same advances (so Lean's `UiMetrics` is
 * exact); and TrueType helpers for stb_truetype. Main thread. C: raylib's Font and Vector2 pass by value. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_gui.h"
static int rd16(const unsigned char *p) { return p[0] << 8 | p[1]; }  /* big-endian 16 bits */
static unsigned rd32(const unsigned char *p) { return (unsigned)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }  /* big-endian 32 bits */
/* A .ttc: face `face`'s table directory moved to offset 0 (its table offsets are absolute, so the
 * buffer then reads as that face). Returns the face's stb pixel height per em (1 if unknown). */
float ideil_gui_ttf_prep(unsigned char *d, int sz, int face) {
  if (sz > 16 && memcmp(d, "ttcf", 4) == 0 && face < (int)rd32(d + 8)) {
    unsigned off = rd32(d + 12 + 4 * face), n = off + 12 <= (unsigned)sz ? 12 + 16 * rd16(d + off + 4) : 0;
    if (n && off + n <= (unsigned)sz) memmove(d, d + off, n);
  }
  int n = sz >= 12 ? rd16(d + 4) : 0, upm = 0, asc = 0, desc = 0;
  for (int i = 0; i < n && 28 + 16 * i <= sz; i++) {
    const unsigned char *r = d + 12 + 16 * i; unsigned o = rd32(r + 8);
    if (o + 20 > (unsigned)sz) continue;
    if (!memcmp(r, "head", 4)) upm = rd16(d + o + 18);
    if (!memcmp(r, "hhea", 4)) { asc = (short)rd16(d + o + 4); desc = (short)rd16(d + o + 6); }
  }
  return upm > 0 && asc > desc ? (float)(asc - desc) / upm : 1.0f;
}
float ideil_gui_ttf_ratio(const char *path) {  /* that ratio of a font file's first face */
  int sz = 0; unsigned char *d = LoadFileData(path, &sz); if (!d) return 1.0f;
  float r = ideil_gui_ttf_prep(d, sz, 0); UnloadFileData(d); return r;
}
/* Face `face` of `path` with code points `cps` at `size` stb pixels (`em`: `size` is the em and
 * becomes size x ratio); a skyline-packed, bilinear atlas. */
Font ideil_gui_load_face(const char *path, int face, float size, int em, const int *cps, int n) {
  Font f = {0}; int sz = 0; unsigned char *d = LoadFileData(path, &sz);
  if (!d) return f;
  float r = ideil_gui_ttf_prep(d, sz, face); int px = (int)(em ? size * r + 0.5f : size);
  f.baseSize = px; f.glyphPadding = 4;
  f.glyphs = LoadFontData(d, sz, px, cps, n, FONT_DEFAULT, &f.glyphCount);
  UnloadFileData(d);
  if (!f.glyphs || f.glyphCount == 0) { f.glyphCount = 0; return f; }
  Image im = GenImageFontAtlas(f.glyphs, &f.recs, f.glyphCount, px, 4, 1);
  f.texture = LoadTextureFromImage(im); UnloadImage(im);
  SetTextureFilter(f.texture, TEXTURE_FILTER_BILINEAR);
  return f;
}
typedef struct { int px, bold; Font f; } UiFont;
static UiFont g_ui[8]; static int g_nui = 0;
static const int RANGES[][2] = {{0x20, 0x7e}, {0xa0, 0x17f}, {0x370, 0x3ff}, {0x2000, 0x206f},
  {0x2070, 0x209f}, {0x2100, 0x214f}, {0x2190, 0x21ff}, {0x2200, 0x22ff}, {0x2300, 0x23ff}, {0x25a0, 0x25ff}};
/* The UI font at `px` canvas pixels per em; 8 cached, the oldest dropped. */
static Font *ui_font(int px, int bold) {
  for (int i = 0; i < g_nui; i++) if (g_ui[i].px == px && g_ui[i].bold == bold) return &g_ui[i].f;
  if (g_nui == 8) { UnloadFont(g_ui[0].f); memmove(g_ui, g_ui + 1, 7 * sizeof *g_ui); g_nui = 7; }
  int cps[1400], n = 0;
  for (size_t i = 0; i < sizeof RANGES / sizeof RANGES[0]; i++)
    for (int c = RANGES[i][0]; c <= RANGES[i][1] && n < 1400; c++) cps[n++] = c;
  const char *hn = "/System/Library/Fonts/HelveticaNeue.ttc";
  Font f = bold ? ideil_gui_load_face(hn, 1, px, 1, cps, n) : (Font){0};
  if (f.glyphCount == 0) f = ideil_gui_load_face("/System/Library/Fonts/SFNS.ttf", 0, px, 1, cps, n);
  if (f.glyphCount == 0) f = ideil_gui_load_face(hn, 0, px, 1, cps, n);
  if (f.glyphCount == 0) return NULL;
  g_ui[g_nui] = (UiFont){px, bold, f}; return &g_ui[g_nui++].f;
}
/* Draw (`draw`) or only measure UTF-8 `s` with its line box's top-left at (x, y) points, em `size`
 * points, `kp` canvas pixels per point; returns the width in points. */
float ideil_gui_ui_text(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp) {
  if (ideil_gui_uitext_on()) return ideil_gui_uitext(s, x, y, size, weight, c, draw, kp);  /* CoreText */
  int bold = weight >= 600; Font *u = ui_font((int)(size * kp + 0.5f), bold); if (!u) return 0;
  float fs = u->baseSize / kp, x0 = x; int sz;
  for (; *s; s += sz) {
    int cp = GetCodepointNext(s, &sz); Font *f = u; int gi = GetGlyphIndex(*f, cp);
    if (f->glyphs[gi].value != cp) { f = ideil_gui_font_for(cp); gi = GetGlyphIndex(*f, cp); }
    float sc = fs / (f->baseSize > 0 ? f->baseSize : 1);
    if (draw && cp != ' ') DrawTextCodepoint(*f, cp, (Vector2){x, y}, fs, c);
    x += (f->glyphs[gi].advanceX ? f->glyphs[gi].advanceX : f->recs[gi].width) * sc;
  }
  return x - x0;
}
static float kpt(void) { return ideil_gui_dpi(); }  /* canvas pixels per point (2 with IDEIL_GUI_SCALE=2) */
/* Width of `text` (points x 100). */
LEAN_EXPORT lean_obj_res ideil_gui_ui_measure(b_lean_obj_arg text, uint32_t size, uint32_t weight, lean_obj_arg w) {
  __block float r = 0;
  MAIN(r = ideil_gui_ui_text(lean_string_cstr(text), 0, 0, size, weight, WHITE, 0, kpt()););
  return lean_io_result_mk_ok(lean_box_uint32((uint32_t)(r * 100 + 0.5f)));
}
/* For `UiMetrics`: the line box height, then each character's advance (points x 100). */
LEAN_EXPORT lean_obj_res ideil_gui_ui_advances(b_lean_obj_arg text, uint32_t size, uint32_t weight, lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array(); __block const char *s = lean_string_cstr(text);
  MAIN(float k = kpt(); Font *u = ideil_gui_uitext_on() ? NULL : ui_font((int)(size * k + 0.5f), weight >= 600);
    float box = ideil_gui_uitext_on() ? ideil_gui_uitext_box(size, weight) : u ? u->baseSize / k : size * 1.2f;
    a = lean_array_push(a, lean_box_uint32((uint32_t)(box * 100 + 0.5f))); int sz;
    for (; *s; s += sz) { char b[8] = {0}; GetCodepointNext(s, &sz); memcpy(b, s, sz);
      a = lean_array_push(a, lean_box_uint32((uint32_t)(ideil_gui_ui_text(b, 0, 0, size, weight, WHITE, 0, k) * 100 + 0.5f))); });
  return lean_io_result_mk_ok(a);
}
void ideil_gui_ui_unload(void) { for (int i = 0; i < g_nui; i++) UnloadFont(g_ui[i].f); g_nui = 0; ideil_gui_uitext_unload(); }  /* both paths' fonts freed */
#endif
