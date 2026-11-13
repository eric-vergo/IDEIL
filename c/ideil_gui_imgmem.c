/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Images from memory: a store of straight-alpha RGBA bitmaps by key (the math renderer's formulas,
 * c/ideil_gui_math.m), uploaded as textures on first draw, least recently used evicted past 64 MB or 2048
 * entries; and the frame's keyed draws (Lean's `ImageDraw` with `src = mem key`), replayed after the file
 * images (a key no longer stored is reported `lost`: Lean asks again); and Lean's own masks (white, the alpha a
 * path's coverage, Ideil.Core.PathFill), tinted in chrome op order (`ChromeOp.bitmap`). Main thread only.
 * C: raylib's Texture2D, Image and Rectangle pass by value inside the frame. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
typedef struct { char key[64]; unsigned char *px; Texture2D tex; int w, h; float base, scale; size_t bytes; unsigned used; } Ent;
typedef struct { char key[64]; int e, flags; float x, y, w, h, cx, cy, cw, ch; } Draw;
#define NENT 2048
#define NDRAW 1024
#define CAP ((size_t)64 << 20)
static Ent g_e[NENT]; static size_t g_bytes; static unsigned g_tick;
static Draw g_d[NDRAW]; static int g_nd;
void ideil_gui_math_lost(const char *key);  /* c/ideil_gui_math.m */
float ideil_gui_mono_base(void);            /* c/ideil_gui_monotext.c */
static int find(const char *k) {  /* the entry of key k, -1 if none */
  for (int i = 0; i < NENT; i++) if (g_e[i].used && strcmp(g_e[i].key, k) == 0) return i; return -1; }
static void drop(int i) {  /* entry i freed: texture, pixels, bytes */
  if (g_e[i].tex.id) UnloadTexture(g_e[i].tex);
  free(g_e[i].px); g_bytes -= g_e[i].bytes; memset(&g_e[i], 0, sizeof g_e[i]); }
static int lru(void) {  /* the least recently used (or a free) entry */
  int m = 0; for (int i = 1; i < NENT; i++) if (g_e[i].used < g_e[m].used) m = i; return m; }
/* Main thread. 1 when `key` is stored: its size in pixels and pixels per point. */
int ideil_imgmem_info(const char *key, int *w, int *h, float *scale) {
  int i = find(key); if (i < 0) return 0;
  *w = g_e[i].w; *h = g_e[i].h; *scale = g_e[i].scale; g_e[i].used = ++g_tick; return 1; }
/* Main thread: take `px` (malloc'd, w x h RGBA) as `key`'s bitmap; `base` = its baseline's row. */
void ideil_imgmem_put(const char *key, unsigned char *px, int w, int h, float base, float scale) {
  int i = find(key); if (i >= 0) drop(i);
  size_t n = (size_t)w * h * 4; while (g_bytes + n > CAP && g_bytes > 0) drop(lru());
  i = lru(); if (g_e[i].used) drop(i);
  Ent *e = &g_e[i]; snprintf(e->key, sizeof e->key, "%s", key); e->px = px; e->w = w; e->h = h; e->base = base; e->scale = scale > 0 ? scale : 1; e->bytes = n;
  e->used = ++g_tick; g_bytes += n; }
/* Lean's mask `px` (w x h RGBA, copied) stored as `key` at `pct` / 100 pixels per point. */
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_put(b_lean_obj_arg key, b_lean_obj_arg px, uint32_t w, uint32_t h, uint32_t pct, lean_obj_arg wo) {
  size_t n = (size_t)w * h * 4; unsigned char *c = n && lean_sarray_size(px) >= n ? malloc(n) : NULL;
  if (c) { memcpy(c, lean_sarray_cptr(px), n); MAIN(ideil_imgmem_put(lean_string_cstr(key), c, (int)w, (int)h, 0, pct / 100.0f);); }
  return lean_io_result_mk_ok(lean_box(0)); }
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_has(b_lean_obj_arg key, lean_obj_arg w) {  /* whether `key` is stored */
  __block int i; MAIN(i = find(lean_string_cstr(key)); if (i >= 0) g_e[i].used = ++g_tick;); return lean_io_result_mk_ok(lean_box(i >= 0)); }
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_clear(lean_obj_arg w) {  /* the frame's draws emptied */
  MAIN(g_nd = 0;); return lean_io_result_mk_ok(lean_box(0)); }
/* One keyed draw (at most 1024 a frame): rect and clip rect in cells, or points with flags bit 15;
 * flags & 3: 1 inline, 2 block; a key not stored is reported lost. */
LEAN_EXPORT lean_obj_res ideil_gui_image_mem(b_lean_obj_arg key, uint32_t x, uint32_t y, uint32_t w, uint32_t h,
    uint32_t flags, uint32_t cx, uint32_t cy, uint32_t cw, uint32_t ch, lean_obj_arg wo) {
  const char *k = lean_string_cstr(key);
  MAIN(int i = find(k);
    if (i < 0) ideil_gui_math_lost(k);
    else if (g_nd < NDRAW) { Draw *d = &g_d[g_nd++];
      *d = (Draw){.e = i, .flags = (int)flags, .x = x, .y = y, .w = w, .h = h, .cx = cx, .cy = cy, .cw = cw, .ch = ch};
      snprintf(d->key, sizeof d->key, "%s", k); g_e[i].used = ++g_tick; });
  return lean_io_result_mk_ok(lean_box(0)); }
static int tex(Ent *e) {  /* the entry's texture uploaded on its first draw; 0 without one */
  if (!e->tex.id && e->px) {
    Image im = {e->px, e->w, e->h, 1, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
    e->tex = LoadTextureFromImage(im); free(e->px); e->px = NULL;
    SetTextureFilter(e->tex, TEXTURE_FILTER_BILINEAR); SetTextureWrap(e->tex, TEXTURE_WRAP_CLAMP); }
  return e->tex.id != 0; }
/* Chrome op 14: mask `key` tinted `c` at its pixel size, top-left (x, y) points on the nearest device pixel
 * (`kp` device pixels a point); nothing when it is not stored. */
void ideil_imgmem_draw_sub(const char *key, float x, float y, Color c, float kp) {
  int i = find(key); Ent *e = i < 0 ? NULL : &g_e[i]; float s = 1 / kp;
  if (e && tex(e)) e->used = ++g_tick, DrawTexturePro(e->tex, (Rectangle){0, 0, e->w, e->h},
    (Rectangle){roundf(x * kp) * s, roundf(y * kp) * s, e->w * s, e->h * s}, (Vector2){0, 0}, 0, c); }
/* Inside ideil_gui_end's MAIN; `k` = points per canvas pixel. */
void ideil_gui_replay_mem(float k) {
  float cw = g_cw * k, ch = g_ch * k, base = ideil_gui_mono_base() * k;
  for (int n = 0; n < g_nd; n++) {
    Draw *d = &g_d[n]; Ent *e = &g_e[d->e];
    if (!e->used || strcmp(e->key, d->key) != 0 || !tex(e)) continue;  /* evicted since */
    int pt = d->flags & 0x8000, mode = d->flags & 3;
    Rectangle a = pt ? (Rectangle){d->x, d->y, d->w, d->h} : (Rectangle){d->x * cw, d->y * ch, d->w * cw, d->h * ch};
    Rectangle c = d->cw <= 0 ? a : pt ? (Rectangle){d->cx, d->cy, d->cw, d->ch}
      : (Rectangle){d->cx * cw, d->cy * ch, d->cw * cw, d->ch * ch};
    float s = 1 / e->scale, dw = e->w * s, dh = e->h * s, x, y;
    if (mode == 1) {  /* inline: on the text baseline, within a quarter row above and below */
      float top = a.y - ch / 4, bot = a.y + a.height + ch / 4, by = a.y + base;
      if (dh > bot - top) { float f = (bot - top) / dh; dw *= f; dh *= f; s *= f; }
      int al = d->flags & 12;  /* 4: flush right, 8: flush left, else centred (Ideil.UI.View) */
      x = al == 4 ? a.x + a.width - dw : al == 8 ? a.x : a.x + (a.width - dw) / 2; y = by - e->base * s;
      if (y < top) y = top; if (y + dh > bot) y = bot - dh;
    } else { x = a.x; y = a.y + (a.height > dh ? (a.height - dh) / 2 : 0); }
    if (dw == e->w / e->scale) { x = roundf(x * e->scale) / e->scale; y = roundf(y * e->scale) / e->scale; }
    /* a scissor flushes raylib's batch: only for a bitmap that crosses its clip rect */
    int cut = x < c.x || y < c.y || x + dw > c.x + c.width || y + dh > c.y + c.height;
    if (cut) ideil_gui_scissor((int)c.x, (int)c.y, (int)ceilf(c.width), (int)ceilf(c.height));
    DrawTexturePro(e->tex, (Rectangle){0, 0, e->w, e->h}, (Rectangle){x, y, dw, dh}, (Vector2){0, 0}, 0, WHITE);
    if (cut) EndScissorMode(); } }
void ideil_gui_imgmem_unload(void) { for (int i = 0; i < NENT; i++) if (g_e[i].used) drop(i); g_nd = 0; }  /* every entry and draw dropped */
#endif
