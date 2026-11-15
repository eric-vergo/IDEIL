/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Image tabs: Lean (View.images) says which file goes in which rectangle at what scale; this keeps the
 * frame's list, an 8-entry LRU texture cache, and draws inside ideil_gui_end's MAIN. Main thread. C:
 * raylib's Texture2D and Rectangle pass by value, drawn in the same frame as the canvas. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
typedef struct { char path[1024]; Texture2D tex; int ok; unsigned used; } Tex;
typedef struct { char path[1024]; uint16_t x, y, w, h, scale; } Img;
static Tex g_tex[8];
static Img g_imgs[64];
static int g_nimgs = 0;
static unsigned g_tick = 0;
LEAN_EXPORT lean_obj_res ideil_gui_image_clear(lean_obj_arg w) {  /* the frame's list emptied */
  MAIN(g_nimgs = 0;); return lean_io_result_mk_ok(lean_box(0));
}
/* One image of the frame (at most 64): the file, the rect (cells, or points with scale bit 15), scale %. */
LEAN_EXPORT lean_obj_res ideil_gui_image(b_lean_obj_arg path, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, uint32_t scale, lean_obj_arg wo) {
  const char *p = lean_string_cstr(path);
  MAIN(if (g_nimgs < 64) { Img *m = &g_imgs[g_nimgs++]; snprintf(m->path, sizeof m->path, "%s", p);
      m->x = x; m->y = y; m->w = w; m->h = h; m->scale = scale; });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The picture at `path` decoded from memory: opened without blocking (a FIFO opens at once) and read only
 * when the opened descriptor is a regular file of at most 64 MiB (ImageSource.maxInput in Lean); else no image. */
static Image load_regular(const char *path) {
  Image im = {0}; struct stat st; int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return im;
  unsigned char *b = NULL; ssize_t n = 0, r = 0;
  if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= 67108864 && (b = malloc(st.st_size + 1)))
    while (n <= st.st_size && (r = read(fd, b + n, st.st_size + 1 - n)) > 0) n += r;
  close(fd);
  if (b && n > 0 && n <= st.st_size) im = LoadImageFromMemory(GetFileExtension(path), b, (int)n);
  free(b); return im;
}
/* The texture of `path`: load_regular on first use (a failure is remembered: ok = 0), the least
 * recently used entry evicted with UnloadTexture. */
static Tex *texture(const char *path) {
  Tex *lru = &g_tex[0];
  for (int i = 0; i < 8; i++) {
    if (g_tex[i].used && strcmp(g_tex[i].path, path) == 0) { g_tex[i].used = ++g_tick; return &g_tex[i]; }
    if (g_tex[i].used < lru->used) lru = &g_tex[i];
  }
  if (lru->ok) UnloadTexture(lru->tex);
  snprintf(lru->path, sizeof lru->path, "%s", path);
  Image im = load_regular(path); lru->tex = im.data ? LoadTextureFromImage(im) : (Texture2D){0};
  if (im.data) UnloadImage(im);
  lru->ok = lru->tex.id != 0; lru->used = ++g_tick;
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
    int pt = m->scale & 0x8000, sc = m->scale & 0x7fff;  /* bit 15: the rect is in points */
    Rectangle a = pt ? (Rectangle){m->x, m->y, m->w, m->h} : (Rectangle){m->x * cw, m->y * ch, m->w * cw, m->h * ch};
    float tw = (float)t->tex.width, th = (float)t->tex.height;
    float s = sc ? sc / 100.0f * k : (a.width / tw < a.height / th ? a.width / tw : a.height / th);
    Rectangle d = {a.x + (a.width - tw * s) / 2, a.y + (a.height - th * s) / 2, tw * s, th * s};
    ideil_gui_scissor((int)a.x, (int)a.y, (int)a.width, (int)a.height);
    /* VS Code's transparency grid behind the picture (16 pt, the 8 pt squares top right and
     * bottom left in rgb 20 on a dark editor, 230 on a light one); pixelated from 300 % (VS Code's 3) */
    int light = g_clear.r + g_clear.g + g_clear.b > 384; Color q = light ? (Color){230, 230, 230, 255} : (Color){20, 20, 20, 255};
    float x0 = a.x > d.x ? 8 * (int)((a.x - d.x) / 8) : 0, y0 = a.y > d.y ? 8 * (int)((a.y - d.y) / 8) : 0;  /* the visible part */
    float x1 = fminf(d.width, a.x + a.width - d.x), y1 = fminf(d.height, a.y + a.height - d.y);
    for (float gy = y0; gy < y1; gy += 8) for (float gx = x0; gx < x1; gx += 8)
      if ((((int)(gx / 8)) + ((int)(gy / 8))) % 2 == 1) DrawRectangleRec((Rectangle){d.x + gx, d.y + gy,
          gx + 8 > d.width ? d.width - gx : 8, gy + 8 > d.height ? d.height - gy : 8}, q);
    SetTextureFilter(t->tex, sc >= 300 ? TEXTURE_FILTER_POINT : TEXTURE_FILTER_BILINEAR);
    DrawTexturePro(t->tex, (Rectangle){0, 0, tw, th}, d, (Vector2){0, 0}, 0, WHITE);
    EndScissorMode();
  }
}
/* Chrome op kind 9 (c/ideil_gui_pxplay.c): `path` stretched into `r` (window points), mipmapped
 * once and drawn trilinear, so a picture 2^n times the rect's pixels (the 256 px Welcome logo at 64 pt,
 * 1x and 2x) is box-filtered to exactly its size; no transparency grid. A file that fails is skipped. */
void ideil_gui_image_px(const char *path, Rectangle r) {
  Tex *t = texture(path); if (!t->ok) return;
  if (t->tex.mipmaps <= 1) GenTextureMipmaps(&t->tex);
  SetTextureFilter(t->tex, TEXTURE_FILTER_TRILINEAR);
  DrawTexturePro(t->tex, (Rectangle){0, 0, t->tex.width, t->tex.height}, r, (Vector2){0, 0}, 0, WHITE);
}
void ideil_gui_images_unload(void) {  /* main thread: every texture, this file's and imgmem's */
  for (int i = 0; i < 8; i++) if (g_tex[i].ok) UnloadTexture(g_tex[i].tex);
  memset(g_tex, 0, sizeof g_tex); g_nimgs = 0; ideil_gui_imgmem_unload();
}
#endif
