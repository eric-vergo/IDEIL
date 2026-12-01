/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * UI text from CoreText glyphs (c/ideil_gui_ct.m: one coverage mask per code point, size and weight), packed
 * into 1024² white-with-alpha atlas pages (shelf packing; all dropped and refilled when full), drawn glyph by
 * glyph on whole device pixels with the same advances measurement uses (Lean's `UiMetrics` is exact).
 * `IDEIL_UI_TEXT=stb` keeps c/ideil_gui_ui.c's path. Main thread only. C: raylib textures pass by value. */
#ifdef __APPLE__
#include <stdlib.h>
#include <string.h>
#include "ideil_gui.h"
#include <rlgl.h>
typedef struct { float adv, asc, desc; int w, h, ox, oy; unsigned char *mask; } IdeilCtGlyph;
int ideil_ct_glyph(int cp, float pt, float k, int weight, int fid, IdeilCtGlyph *g);
void ideil_ct_metrics(float pt, int weight, int fid, float *box, float *asc);
typedef IdeilGlyph Ent;
#define NENT 8192
#define NPAGE 4
#define PW 1024
static Ent g_ent[NENT]; static int g_used[NENT];
static Texture2D g_page[NPAGE]; static int g_npage = 0, g_sx = 0, g_sy = 0, g_sh = 0, g_mode = -1;
int ideil_gui_uitext_on(void) {  /* 1 unless IDEIL_UI_TEXT=stb */
  if (g_mode < 0) { const char *e = getenv("IDEIL_UI_TEXT"); g_mode = !(e && strcmp(e, "stb") == 0); }
  return g_mode;
}
static void reset(void) {  /* every page and entry dropped */
  rlDrawRenderBatchActive();  /* glyphs already queued use the pages */
  for (int i = 0; i < g_npage; i++) UnloadTexture(g_page[i]);
  g_npage = 0; g_sx = g_sy = g_sh = 0; memset(g_used, 0, sizeof g_used);
}
static int newpage(void) {  /* a new empty page; 0 when all four are in use */
  if (g_npage == NPAGE) return 0;
  Image im = GenImageColor(PW, PW, BLANK); ImageFormat(&im, PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA);
  g_page[g_npage] = LoadTextureFromImage(im); UnloadImage(im);
  SetTextureFilter(g_page[g_npage], TEXTURE_FILTER_POINT);
  g_npage++; g_sx = g_sy = g_sh = 0; return 1;
}
/* The entry of `cp` in font `fid` (0 the UI font, 1 the editor's, 2 the Codicons, 3-31 glyph faces) at `size` device pixels per em
 * (quarter pixels for the glyph faces 3-31: a TeX formula's sizes) (`k` per point) and `weight`, rasterised on first use. */
IdeilGlyph *ideil_gui_glyph(int cp, int size, float k, int weight, int fid) {
  int key = (size * 4 + (weight >= 650 ? 2 : weight >= 500 ? 1 : 0)) * 32 + fid;
  unsigned hsh = ((unsigned)cp * 2654435761u ^ (unsigned)key * 40503u) % NENT;
  for (int i = 0; i < NENT; i++, hsh = (hsh + 1) % NENT) {
    if (!g_used[hsh]) break;
    if (g_ent[hsh].cp == cp && g_ent[hsh].key == key) return &g_ent[hsh];
  }
  if (g_used[hsh]) { reset(); return ideil_gui_glyph(cp, size, k, weight, fid); }
  IdeilCtGlyph c; Ent e = {cp, key, -1, 0, 0, 0, 0, 0, 0, 0};
  if (!ideil_ct_glyph(cp, (fid >= 3 ? size / 4.0f : size) / k, k, weight, fid, &c)) e.adv = -1;
  else {
    e.adv = c.adv; e.w = c.w; e.h = c.h; e.ox = c.ox; e.oy = c.oy;
    if (c.mask && c.w < PW && c.h < PW) {
      if (g_sx + c.w > PW) { g_sx = 0; g_sy += g_sh; g_sh = 0; }
      if ((g_npage == 0 || g_sy + c.h > PW) && !newpage()) { free(c.mask); reset(); return ideil_gui_glyph(cp, size, k, weight, fid); }
      unsigned char *ga = malloc((size_t)c.w * c.h * 2);
      if (ga) {
        for (int i = 0; i < c.w * c.h; i++) { ga[2 * i] = 255; ga[2 * i + 1] = c.mask[i]; }
        UpdateTextureRec(g_page[g_npage - 1], (Rectangle){g_sx, g_sy, c.w, c.h}, ga); free(ga);
        e.page = g_npage - 1; e.x = g_sx; e.y = g_sy;
      }
      g_sx += c.w + 1; if (c.h + 1 > g_sh) g_sh = c.h + 1;
    }
    free(c.mask);
  }
  g_ent[hsh] = e; g_used[hsh] = 1; return &g_ent[hsh];
}
/* metrics: the line box and ascent at `size` and `weight` (8 cached; weight >= 1000: font 1, the editor's).
 * _uitext, as ideil_gui_ui_text (c/ideil_gui_ui.c): draw (`draw`) or measure UTF-8 `s`, its line box's
 * top-left at (x, y) points, em `size` points, `kp` device pixels per point; the width in points. */
static void metrics(int size, int weight, float *box, float *asc) {
  static int ks[8], kw[8], n = 0; static float kb[8], ka[8];
  for (int i = 0; i < n; i++) if (ks[i] == size && kw[i] == weight) { *box = kb[i]; *asc = ka[i]; return; }
  ideil_ct_metrics((float)size, weight % 1000, weight >= 1000, box, asc);
  int i = n < 8 ? n++ : (size + weight) % 8; ks[i] = size; kw[i] = weight; kb[i] = *box; ka[i] = *asc;
}
float ideil_gui_uitext(const char *s, float x, float y, int size, int weight, Color c, int draw, float kp) {
  float box, asc; metrics(size, weight, &box, &asc);
  /* weight + 1000 is the editor font (font 1) on a fixed advance (its `M`), the line box centred in a
   * line of round(1.5 em) from y, as in the cells; a glyph no font has advances by that (UI font: 0) */
  int fid = weight >= 1000, wt = weight % 1000, px = (int)(size * kp + 0.5f); int sz;
  float x0 = x, base = fid ? y + ((int)(size * 1.5f + 0.5f) - box) / 2 + asc : y + asc;
  float m = fid ? ideil_gui_glyph('M', px, 1, wt, 1)->adv / kp : 0;  /* font 1's entries: the cells' (k 1) */
  for (; *s; s += sz) {
    int cp = GetCodepointNext(s, &sz); Ent *e = ideil_gui_glyph(cp, px, fid ? 1 : kp, wt, fid);
    if (e->adv < 0) { x += m; continue; }
    if (draw && e->page >= 0) {
      float gx = (float)(int)((x + (fid ? (m - e->adv / kp) / 2 : 0)) * kp + 0.5f) + e->ox, gy = (float)(int)(base * kp + 0.5f) - e->oy;
      DrawTexturePro(g_page[e->page], (Rectangle){e->x, e->y, e->w, e->h},
        (Rectangle){gx / kp, gy / kp, e->w / kp, e->h / kp}, (Vector2){0, 0}, 0, c);
    }
    x += fid ? m : e->adv;
  }
  return x - x0;
}
float ideil_gui_uitext_box(int size, int weight) { float box, asc; metrics(size, weight, &box, &asc); return box; }  /* the line box in points */
void ideil_gui_uitext_unload(void) { reset(); }  /* the atlas pages freed */
Texture2D ideil_gui_glyph_page(int page) { return g_page[page]; }  /* an atlas page's texture */
#endif
