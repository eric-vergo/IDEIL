/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Images from memory: a store of Lean's masks by key (white RGBA, the alpha a path's coverage,
 * Ideil.Core.PathFill: the paths of the formulas LeAnTeX lays out), uploaded as textures on first draw,
 * the least recently used evicted past 64 MiB or 2048 entries, a mask over 16 MiB refused, found through
 * a hash index, and drawn tinted in chrome op order (`ChromeOp.bitmap`, op 14). Main thread only.
 * IdeilGui.MaskStore is the Lean model of the store, its sizes checked against these defines.
 * C: raylib's Texture2D, Image and Rectangle pass by value. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
typedef struct { char key[64]; unsigned char *px; Texture2D tex; int w, h; size_t bytes; unsigned used, hk; } Ent;
#define NENT 2048
#define CAP 67108864
#define MASKMAX 16777216
#define NIX 4096
/* the entries, the bytes (64 MiB), the largest mask's bytes (16 MiB), the index slots (a power of two > NENT) */
static Ent g_e[NENT]; static size_t g_bytes; static unsigned g_tick, g_evicted, g_refused;
static short g_ix[NIX];  /* entry index + 1 by key hash, linear probing; 0: an empty slot */
static unsigned fnv(const char *k) {  /* the key's FNV-1a hash */
  unsigned h = 2166136261u; for (; *k; k++) h = (h ^ (unsigned char)*k) * 16777619u; return h; }
static int find(const char *k) {  /* the entry of key k, -1 if none (NIX > NENT: an empty slot ends it) */
  for (unsigned j = fnv(k) & (NIX - 1); g_ix[j]; j = (j + 1) & (NIX - 1))
    if (strcmp(g_e[g_ix[j] - 1].key, k) == 0) return g_ix[j] - 1;
  return -1; }
static void unindex(int i) {  /* entry i's index slot emptied, the probe runs after it closed up */
  unsigned j = g_e[i].hk & (NIX - 1); while (g_ix[j] != i + 1) j = (j + 1) & (NIX - 1);
  g_ix[j] = 0;
  for (unsigned k = (j + 1) & (NIX - 1); g_ix[k]; k = (k + 1) & (NIX - 1)) {
    unsigned h = g_e[g_ix[k] - 1].hk & (NIX - 1);
    if (j <= k ? (j < h && h <= k) : (j < h || h <= k)) continue;  /* home in (j, k]: it stays */
    g_ix[j] = g_ix[k]; g_ix[k] = 0; j = k; } }
static void drop(int i) {  /* used entry i freed: texture, pixels, bytes, index slot */
  if (g_e[i].tex.id) UnloadTexture(g_e[i].tex);
  unindex(i); free(g_e[i].px); g_bytes -= g_e[i].bytes; memset(&g_e[i], 0, sizeof g_e[i]); }
static int lru(void) {  /* the least recently used entry in use, -1 if none */
  int m = -1; for (int i = 0; i < NENT; i++) if (g_e[i].used && (m < 0 || g_e[i].used < g_e[m].used)) m = i;
  return m; }
static int unused(void) {  /* an entry not in use, -1 if every one is */
  for (int i = 0; i < NENT; i++) if (!g_e[i].used) return i; return -1; }
/* Take `px` (malloc'd, w x h RGBA, n bytes; NULL: none) as `key`'s: refused (freed, counted) without
 * pixels, over MASKMAX or with a key too long for an entry; else the least recently used entries evicted
 * until it fits both caps (n <= MASKMAX < CAP, so it always does). */
static void put(const char *key, unsigned char *px, size_t n, int w, int h) {
  if (!px || n > MASKMAX || strlen(key) >= sizeof g_e[0].key) { free(px); g_refused++; return; }
  int i = find(key); if (i >= 0) drop(i);
  while (g_bytes + n > CAP && (i = lru()) >= 0) drop(i), g_evicted++;
  if ((i = unused()) < 0) { i = lru(); drop(i); g_evicted++; }
  Ent *e = &g_e[i]; snprintf(e->key, sizeof e->key, "%s", key); e->px = px; e->w = w; e->h = h; e->bytes = n;
  e->used = ++g_tick; e->hk = fnv(e->key); g_bytes += n;
  unsigned j = e->hk & (NIX - 1); while (g_ix[j]) j = (j + 1) & (NIX - 1); g_ix[j] = (short)(i + 1); }
/* Lean's mask `px` (w x h RGBA, copied) stored as `key`; `pct` (its device pixels a point) is not kept:
 * op 14 draws a mask at its pixel size. A mask over MASKMAX is not copied. */
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_put(b_lean_obj_arg key, b_lean_obj_arg px, uint32_t w, uint32_t h, uint32_t pct, lean_obj_arg wo) {
  size_t n = (size_t)w * h * 4; (void)pct;
  unsigned char *c = n && n <= MASKMAX && lean_sarray_size(px) >= n ? malloc(n) : NULL;
  if (c) memcpy(c, lean_sarray_cptr(px), n);
  MAIN(put(lean_string_cstr(key), c, n, c ? (int)w : 0, c ? (int)h : 0););
  return lean_io_result_mk_ok(lean_box(0)); }
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_has(b_lean_obj_arg key, lean_obj_arg w) {  /* whether `key` is stored */
  __block int i; MAIN(i = find(lean_string_cstr(key)); if (i >= 0) g_e[i].used = ++g_tick;); return lean_io_result_mk_ok(lean_box(i >= 0)); }
/* The store's entries, bytes, entries evicted and masks refused (since the start). */
LEAN_EXPORT lean_obj_res ideil_gui_image_mem_stats(lean_obj_arg w) {
  __block uint32_t n = 0, b = 0, e = 0, r = 0;
  MAIN(for (int i = 0; i < NENT; i++) n += g_e[i].used != 0;
    b = (uint32_t)g_bytes; e = g_evicted; r = g_refused;);
  lean_object *a = lean_array_push(lean_mk_empty_array(), lean_box_uint32(n));
  a = lean_array_push(lean_array_push(a, lean_box_uint32(b)), lean_box_uint32(e));
  return lean_io_result_mk_ok(lean_array_push(a, lean_box_uint32(r))); }
static int tex(Ent *e) {  /* the entry's texture uploaded on its first draw; 0 without one (its bytes then go) */
  if (!e->tex.id && e->px) {
    Image im = {e->px, e->w, e->h, 1, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
    e->tex = LoadTextureFromImage(im); free(e->px); e->px = NULL;
    if (!e->tex.id) { g_bytes -= e->bytes; e->bytes = 0; return 0; }
    SetTextureFilter(e->tex, TEXTURE_FILTER_BILINEAR); SetTextureWrap(e->tex, TEXTURE_WRAP_CLAMP); }
  return e->tex.id != 0; }
/* Chrome op 14: mask `key` tinted `c` at its pixel size, top-left (x, y) points on the nearest device pixel
 * (`kp` device pixels a point); nothing when it is not stored. */
void ideil_imgmem_draw_sub(const char *key, float x, float y, uint32_t rgba, float kp) {
  Color c = GetColor(rgba);
  int i = find(key); Ent *e = i < 0 ? NULL : &g_e[i]; float s = 1 / kp;
  if (e && tex(e)) e->used = ++g_tick, DrawTexturePro(e->tex, (Rectangle){0, 0, e->w, e->h},
    (Rectangle){roundf(x * kp) * s, roundf(y * kp) * s, e->w * s, e->h * s}, (Vector2){0, 0}, 0, c); }
void ideil_gui_imgmem_unload(void) { for (int i = 0; i < NENT; i++) if (g_e[i].used) drop(i); }  /* every entry dropped */
#endif
