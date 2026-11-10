/* IDEIL GUI image tabs (round 4 C3), linked only into ideil-gui. Under 100 lines; see
 * docs/PURITY.md. Lean (View.images) says which file goes in which cell rectangle at what scale;
 * this file keeps that list, an 8-entry LRU texture cache, and draws inside ideil_gui_end's MAIN. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
typedef struct { char path[1024]; Texture2D tex; int ok; unsigned used; } Tex;
typedef struct { char path[1024]; uint16_t x, y, w, h, scale; } Img;
static Tex g_tex[8];
static Img g_imgs[64];
static int g_nimgs = 0;
static unsigned g_tick = 0;
LEAN_EXPORT lean_obj_res ideil_gui_image_clear(lean_obj_arg w) {
  MAIN(g_nimgs = 0;); return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_image(b_lean_obj_arg path, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, uint32_t scale, lean_obj_arg wo) {
  const char *p = lean_string_cstr(path);
  MAIN(if (g_nimgs < 64) { Img *m = &g_imgs[g_nimgs++]; snprintf(m->path, sizeof m->path, "%s", p);
      m->x = x; m->y = y; m->w = w; m->h = h; m->scale = scale; });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The texture of `path`: LoadTexture on first use (a failure is remembered: ok = 0), the least
 * recently used entry evicted with UnloadTexture. */
static Tex *texture(const char *path) {
  Tex *lru = &g_tex[0];
  for (int i = 0; i < 8; i++) {
    if (g_tex[i].used && strcmp(g_tex[i].path, path) == 0) { g_tex[i].used = ++g_tick; return &g_tex[i]; }
    if (g_tex[i].used < lru->used) lru = &g_tex[i];
  }
  if (lru->ok) UnloadTexture(lru->tex);
  snprintf(lru->path, sizeof lru->path, "%s", path);
  lru->tex = LoadTexture(path); lru->ok = lru->tex.id != 0; lru->used = ++g_tick;
  if (lru->ok) { SetTextureFilter(lru->tex, TEXTURE_FILTER_BILINEAR); SetTextureWrap(lru->tex, TEXTURE_WRAP_CLAMP); }
  return lru;
}
/* Draw the stored images in window points (k = points per canvas pixel): scale 0 fits the cell
 * rectangle with the aspect kept, else scale% of the texture's pixels; centred and clipped. */
void ideil_gui_replay_images(float k) {
  float cw = g_cw * k, ch = g_ch * k;
  for (int i = 0; i < g_nimgs; i++) {
    Img *m = &g_imgs[i]; Tex *t = texture(m->path);
    if (!t->ok) continue;
    int pt = m->scale & 0x8000, sc = m->scale & 0x7fff;  /* round 5 V3: bit 15: the rect is in points */
    Rectangle a = pt ? (Rectangle){m->x, m->y, m->w, m->h} : (Rectangle){m->x * cw, m->y * ch, m->w * cw, m->h * ch};
    float tw = (float)t->tex.width, th = (float)t->tex.height;
    float s = sc ? sc / 100.0f * k : (a.width / tw < a.height / th ? a.width / tw : a.height / th);
    Rectangle d = {a.x + (a.width - tw * s) / 2, a.y + (a.height - th * s) / 2, tw * s, th * s};
    BeginScissorMode((int)a.x, (int)a.y, (int)a.width, (int)a.height);
    DrawTexturePro(t->tex, (Rectangle){0, 0, tw, th}, d, (Vector2){0, 0}, 0, WHITE);
    EndScissorMode();
  }
}
void ideil_gui_images_unload(void) {
  for (int i = 0; i < 8; i++) if (g_tex[i].ok) UnloadTexture(g_tex[i].tex);
  memset(g_tex, 0, sizeof g_tex); g_nimgs = 0;
}
#endif
