/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The textures that Lean's caches name (IdeilGui.Caches): the table from a Lean texture id to its texture of
 * c/ideil_r.h and its name (a mask's key, a picture's key or path) through a hash index; the executor of Lean's
 * texture commands (IdeilGui.TexCmd); the draws of masks and pictures numbered for Lean's LRU; the masks drawn
 * tinted (chrome op 14). Lean decides what is made, kept and freed; nothing here does. Main thread, but
 * `ideil_gui_tex_drawn` (any thread). C: the tables are C memory that the drawing code reads. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <string.h>
#include <math.h>
#define NTEX 4096  /* ids 1-4095 (IdeilGui.TexCmd.maxId) */
#define NIX 8192   /* name index slots, a power of two > NTEX */
typedef struct { IdeilRTex *t; char *key; unsigned hk, seq, bpp; } Tex;  /* key: the kind's byte, the name */
static Tex g_t[NTEX]; static short g_ix[NIX]; static unsigned g_seq, g_mark;  /* index: id by name hash */
static uint32_t g_bad[64]; static int g_nbad;  /* the ids that the last run's `new` could not make */
void ideil_gui_glyph_put(const uint32_t *w); void ideil_gui_glyphs_clear(void);  /* c/ideil_gui_uitext.c */
static unsigned fnv(const char *k, int kind) {  /* the FNV-1a hash of the kind and the name */
  unsigned h = 2166136261u ^ (unsigned)kind; for (; *k; k++) h = (h ^ (unsigned char)*k) * 16777619u; return h; }
int ideil_gui_tex_find(const char *k, int kind) {  /* the id named k in table `kind`, its draw numbered; 0: none */
  unsigned h = fnv(k, kind);
  for (unsigned j = h & (NIX - 1); g_ix[j]; j = (j + 1) & (NIX - 1)) {
    Tex *t = &g_t[g_ix[j]];
    if (t->hk == h && t->key[0] == kind && !strcmp(t->key + 1, k)) {
      __atomic_store_n(&t->seq, __atomic_add_fetch(&g_seq, 1, __ATOMIC_RELAXED), __ATOMIC_RELAXED); return g_ix[j]; } }
  return 0; }
IdeilRTex *ideil_gui_tex(int id) { return id > 0 && id < NTEX ? g_t[id].t : NULL; }  /* id's texture or NULL */
static void unname(int i) {  /* id i's index slot emptied, the probe run after it closed up; its name freed */
  if (!g_t[i].key) return;
  unsigned j = g_t[i].hk & (NIX - 1); while (g_ix[j] != i) j = (j + 1) & (NIX - 1);
  g_ix[j] = 0;
  for (unsigned k = (j + 1) & (NIX - 1); g_ix[k]; k = (k + 1) & (NIX - 1)) {
    unsigned h = g_t[g_ix[k]].hk & (NIX - 1);
    if (j <= k ? (j < h && h <= k) : (j < h || h <= k)) continue;  /* home in (j, k]: it stays */
    g_ix[j] = g_ix[k]; g_ix[k] = 0; j = k; }
  free(g_t[i].key); g_t[i].key = NULL; }
/* id i freed: its name, its texture */
static void drop(int i) { unname(i); ideil_r_texture_free(g_t[i].t); memset(&g_t[i], 0, sizeof g_t[i]); }
static uint32_t word(const unsigned char **p, const unsigned char *e) {  /* the next word, least significant byte first; 0 past e */
  const unsigned char *q = *p; if (q + 4 > e) { *p = e; return 0; }
  *p = q + 4; return (uint32_t)q[0] | (uint32_t)q[1] << 8 | (uint32_t)q[2] << 16 | (uint32_t)q[3] << 24; }
/* Lean's commands (IdeilGui.TexCmd: opcode, words, then a byte count, the bytes, zeros to a word) carried out in
 * order; a word past the end reads 0, bytes past it are cut, an id out of range or bytes too few do nothing. */
void ideil_gui_tex_exec(const unsigned char *p, size_t n) {
  static const int nw[10] = {0, 4, 5, 1, 2, 1, 0, 10, 0, 2};  /* each opcode's words before its bytes */
  const unsigned char *e = p + n; g_nbad = 0;
  while (p + 4 <= e) {
    uint32_t op = word(&p, e), v[10] = {0}; const unsigned char *b = p; size_t m = 0;
    for (int i = 0; op < 10 && i < nw[op]; i++) v[i] = word(&p, e);
    if (op == 1 || op == 2 || op == 9) {
      m = word(&p, e); b = p; if (m > (size_t)(e - p)) m = e - p;
      p += (m + 3) & ~(size_t)3; if (p > e) p = e; }
    int id = op != 7 && v[0] > 0 && v[0] < NTEX ? (int)v[0] : 0; Tex *t = &g_t[id];
    size_t need = op == 1 ? (size_t)v[1] * v[2] * (v[3] == IDEIL_R_RGBA8 ? 4 : 2) : (size_t)v[3] * v[4] * t->bpp;
    if (op == 1 && id) { ideil_r_texture_free(t->t); t->bpp = v[3] == IDEIL_R_RGBA8 ? 4 : 2;
      t->t = !m || m >= need ? ideil_r_texture_new(v[1], v[2], v[3], m ? b : NULL) : NULL;
      if (!t->t && g_nbad < 64) g_bad[g_nbad++] = v[0]; }
    else if (op == 2 && id && m >= need) ideil_r_texture_update(t->t, v[1], v[2], v[3], v[4], b);
    else if (op == 3 && id) drop(id);
    else if (op == 4 && id) ideil_r_texture_filter(t->t, v[1]);
    else if (op == 5 && id) ideil_r_texture_clamp(t->t);
    else if (op == 6) ideil_r_flush();
    else if (op == 7) ideil_gui_glyph_put(v);
    else if (op == 8) ideil_gui_glyphs_clear();
    else if (op == 9 && id) {
      unname(id); if (!(t->key = malloc(m + 2))) continue;
      t->key[0] = (char)v[1]; memcpy(t->key + 1, b, m); t->key[m + 1] = 0; t->hk = fnv(t->key + 1, v[1]);
      unsigned j = t->hk & (NIX - 1); while (g_ix[j]) j = (j + 1) & (NIX - 1);
      g_ix[j] = (short)id; } } }
LEAN_EXPORT lean_obj_res ideil_gui_tex_run(b_lean_obj_arg cmds, lean_obj_arg w) {  /* commands run on the main thread */
  uint32_t bad[64], *bp = bad; __block int nb = 0; lean_object *a = lean_mk_empty_array();
  MAIN(ideil_gui_tex_exec(lean_sarray_cptr(cmds), lean_sarray_size(cmds)); nb = g_nbad; memcpy(bp, g_bad, sizeof bad););
  for (int i = 0; i < nb; i++) a = lean_array_push(a, lean_box_uint32(bad[i]));
  return lean_io_result_mk_ok(a); }
LEAN_EXPORT lean_obj_res ideil_gui_tex_drawn(lean_obj_arg w) {  /* (id, draw number) of each draw after the last call */
  lean_object *a = lean_mk_empty_array(); unsigned top = __atomic_load_n(&g_seq, __ATOMIC_RELAXED);
  for (int i = 1; i < NTEX; i++) { unsigned s = __atomic_load_n(&g_t[i].seq, __ATOMIC_RELAXED);
    if (s > g_mark && s <= top) a = lean_array_push(lean_array_push(a, lean_box_uint32(i)), lean_box_uint32(s)); }
  g_mark = top; return lean_io_result_mk_ok(a); }
/* Chrome op 14: mask `key` tinted `c` at its pixel size, top-left (x, y) points on the nearest device pixel
 * (`kp` device pixels a point); nothing when it is not stored. */
void ideil_imgmem_draw_sub(const char *key, float x, float y, uint32_t c, float kp) {
  IdeilRTex *t = ideil_gui_tex(ideil_gui_tex_find(key, 0)); float s = 1 / kp; int w, h; if (!t) return;
  ideil_r_texture_size(t, &w, &h);
  ideil_r_quad(t, (IdeilRRect){0, 0, w, h}, (IdeilRRect){roundf(x * kp) * s, roundf(y * kp) * s, w * s, h * s}, c); }
void ideil_gui_imgmem_unload(void) { for (int i = 1; i < NTEX; i++) drop(i); }  /* every texture freed */
#endif
