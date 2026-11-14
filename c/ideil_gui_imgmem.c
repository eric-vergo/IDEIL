/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Images from memory: a store of Lean's masks by key (white RGBA, the alpha a path's coverage,
 * Ideil.Core.PathFill: the paths of the formulas LeAnTeX lays out), uploaded as textures on first draw,
 * least recently used evicted past 64 MB or 2048 entries, and drawn tinted in chrome op order
 * (`ChromeOp.bitmap`, op 14). Main thread only. C: raylib's Texture2D, Image and Rectangle pass by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
typedef struct { char key[64]; unsigned char *px; Texture2D tex; int w, h; size_t bytes; unsigned used; } Ent;
#define NENT 2048
#define CAP ((size_t)64 << 20)
static Ent g_e[NENT]; static size_t g_bytes; static unsigned g_tick;
static int find(const char *k) {  /* the entry of key k, -1 if none */
  for (int i = 0; i < NENT; i++) if (g_e[i].used && strcmp(g_e[i].key, k) == 0) return i; return -1; }
static void drop(int i) {  /* entry i freed: texture, pixels, bytes */
  if (g_e[i].tex.id) UnloadTexture(g_e[i].tex);
  free(g_e[i].px); g_bytes -= g_e[i].bytes; memset(&g_e[i], 0, sizeof g_e[i]); }
static int lru(void) {  /* the least recently used (or a free) entry */
  int m = 0; for (int i = 1; i < NENT; i++) if (g_e[i].used < g_e[m].used) m = i; return m; }
static void put(const char *key, unsigned char *px, int w, int h) {  /* take `px` (malloc'd, w x h RGBA) as `key`'s */
  int i = find(key); if (i >= 0) drop(i);
  size_t n = (size_t)w * h * 4; while (g_bytes + n > CAP && g_bytes > 0) drop(lru());
  i = lru(); if (g_e[i].used) drop(i);
  Ent *e = &g_e[i]; snprintf(e->key, sizeof e->key, "%s", key); e->px = px; e->w = w; e->h = h; e->bytes = n;
  e->used = ++g_tick; g_bytes += n; }
/* Lean's mask `px` (w x h RGBA, copied) stored as `key`; `pct` (its device pixels a point) is not kept:
 * op 14 draws a mask at its pixel size. */
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_put(b_lean_obj_arg key, b_lean_obj_arg px, uint32_t w, uint32_t h, uint32_t pct, lean_obj_arg wo) {
  size_t n = (size_t)w * h * 4; unsigned char *c = n && lean_sarray_size(px) >= n ? malloc(n) : NULL; (void)pct;
  if (c) { memcpy(c, lean_sarray_cptr(px), n); MAIN(put(lean_string_cstr(key), c, (int)w, (int)h);); }
  return lean_io_result_mk_ok(lean_box(0)); }
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_has(b_lean_obj_arg key, lean_obj_arg w) {  /* whether `key` is stored */
  __block int i; MAIN(i = find(lean_string_cstr(key)); if (i >= 0) g_e[i].used = ++g_tick;); return lean_io_result_mk_ok(lean_box(i >= 0)); }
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
void ideil_gui_imgmem_unload(void) { for (int i = 0; i < NENT; i++) if (g_e[i].used) drop(i); }  /* every entry dropped */
#endif
