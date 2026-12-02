/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Pictures: image tabs and the chrome's picture files. Lean (View.images) says which picture goes in which
 * rectangle at what scale; this keeps the frame's list and draws it inside ideil_gui_end's MAIN. Lean keeps the
 * pictures (IdeilGui.Caches: an 8-picture LRU store) and names their textures (c/ideil_gui_imgmem.c); this file
 * decodes for it, from the bytes that Lean read and hashed, or from a path. A picture file the chrome draws (op
 * 9, the Welcome logo) that Lean does not hold yet is asked of Lean by its path. Drawn through c/ideil_r.h.
 * Main thread, but the decoders (any thread). C: the frame's list is C memory the frame reads. */
#ifdef __APPLE__
#include "ideil_gui.h"
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <fcntl.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>
int ideil_gui_tex_find(const char *k, int kind); IdeilRTex *ideil_gui_tex(int id);  /* c/ideil_gui_imgmem.c */
int ideil_gui_cache_ask(uint32_t kind, const void *req, size_t n);  /* c/ideil_gui_uitext.c */
typedef struct { char path[1024]; uint16_t x, y, w, h, scale; } Img;
static Img g_imgs[64]; static int g_nimgs = 0;
LEAN_EXPORT lean_obj_res ideil_gui_image_clear(lean_obj_arg w) { MAIN(g_nimgs = 0;); return lean_io_result_mk_ok(lean_box(0)); }  /* the frame's list emptied */
/* One image of the frame (at most 64): the picture `key`, the rect (cells, or points with scale bit 15), scale %. */
LEAN_EXPORT lean_obj_res ideil_gui_image(b_lean_obj_arg key, uint32_t x, uint32_t y, uint32_t w,
    uint32_t h, uint32_t scale, lean_obj_arg wo) {
  const char *p = lean_string_cstr(key);
  MAIN(if (g_nimgs < 64) { Img *m = &g_imgs[g_nimgs++]; snprintf(m->path, sizeof m->path, "%s", p);
      m->x = x; m->y = y; m->w = w; m->h = h; m->scale = scale; });
  return lean_io_result_mk_ok(lean_box(0)); }
/* The picture at `path` decoded from memory: opened without blocking (a FIFO opens at once) and read only
 * when the opened descriptor is a regular file of at most 64 MiB (ImageSource.maxInput in Lean); else no image. */
static IdeilRImage load_regular(const char *path) {
  IdeilRImage im = {0}; struct stat st; int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return im; unsigned char *b = NULL; ssize_t n = 0, r = 0;
  const char *ext = strrchr(path, '.'); if (ext == path) ext = NULL;  /* from the last dot, raylib's GetFileExtension */
  if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= 67108864 && (b = malloc(st.st_size + 1)))
    while (n <= st.st_size && (r = read(fd, b + n, st.st_size + 1 - n)) > 0) n += r;
  close(fd);
  if (b && n > 0 && n <= st.st_size) ideil_r_decode(ext, b, (int)n, &im);
  free(b); return im;
}
static lean_obj_res packed(IdeilRImage im) {  /* `im` for Lean: width, height (words), RGBA; empty without pixels */
  size_t n = im.px ? (size_t)im.w * im.h * 4 : 0; lean_object *a = lean_alloc_sarray(1, n ? n + 8 : 0, n ? n + 8 : 0);
  if (n) { uint32_t d[2] = {(uint32_t)im.w, (uint32_t)im.h}; memcpy(lean_sarray_cptr(a), d, 8);
    memcpy(lean_sarray_cptr(a) + 8, im.px, n); }
  if (im.px) ideil_r_image_free(&im);
  return lean_io_result_mk_ok(a); }
/* `bytes` decoded as the format of extension `ext` (Lean read them, at most 64 MiB, and checked the header). */
LEAN_EXPORT lean_obj_res ideil_gui_image_decode(b_lean_obj_arg ext, b_lean_obj_arg bytes, lean_obj_arg w) {
  IdeilRImage im = {0}; size_t n = lean_sarray_size(bytes);
  if (n > 0 && n <= 67108864) ideil_r_decode(lean_string_cstr(ext), lean_sarray_cptr(bytes), (int)n, &im);
  return packed(im); }
LEAN_EXPORT lean_obj_res ideil_gui_image_load(b_lean_obj_arg path, lean_obj_arg w) {  /* the file decoded */
  return packed(load_regular(lean_string_cstr(path))); }
/* Draw the stored images in window points (k = points per canvas pixel): scale 0 fits the cell
 * rectangle with the aspect kept, else scale% of the texture's pixels; centred and clipped. */
void ideil_gui_replay_images(float k) {
  float cw = g_cw * k, ch = g_ch * k;
  for (int i = 0; i < g_nimgs; i++) {
    Img *m = &g_imgs[i]; IdeilRTex *t = ideil_gui_tex(ideil_gui_tex_find(m->path, 1));  /* only a stored key */
    if (!t) continue;
    int pt = m->scale & 0x8000, sc = m->scale & 0x7fff;  /* bit 15: the rect is in points */
    IdeilRRect a = pt ? (IdeilRRect){m->x, m->y, m->w, m->h} : (IdeilRRect){m->x * cw, m->y * ch, m->w * cw, m->h * ch};
    int iw, ih; ideil_r_texture_size(t, &iw, &ih); float tw = (float)iw, th = (float)ih;
    float s = sc ? sc / 100.0f * k : (a.w / tw < a.h / th ? a.w / tw : a.h / th);
    IdeilRRect d = {a.x + (a.w - tw * s) / 2, a.y + (a.h - th * s) / 2, tw * s, th * s};
    ideil_r_clip_push(a);
    /* VS Code's transparency grid behind the picture (16 pt, the 8 pt squares top right and
     * bottom left in rgb 20 on a dark editor, 230 on a light one); pixelated from 300 % (VS Code's 3) */
    int light = (int)(g_clear >> 24 & 255) + (int)(g_clear >> 16 & 255) + (int)(g_clear >> 8 & 255) > 384; uint32_t q = light ? 0xE6E6E6FFu : 0x141414FFu;
    float x0 = a.x > d.x ? 8 * (int)((a.x - d.x) / 8) : 0, y0 = a.y > d.y ? 8 * (int)((a.y - d.y) / 8) : 0;  /* the visible part */
    float x1 = fminf(d.w, a.x + a.w - d.x), y1 = fminf(d.h, a.y + a.h - d.y);
    for (float gy = y0; gy < y1; gy += 8) for (float gx = x0; gx < x1; gx += 8)
      if ((((int)(gx / 8)) + ((int)(gy / 8))) % 2 == 1) ideil_r_rect((IdeilRRect){d.x + gx, d.y + gy,
          gx + 8 > d.w ? d.w - gx : 8, gy + 8 > d.h ? d.h - gy : 8}, q);
    ideil_r_texture_filter(t, sc >= 300 ? IDEIL_R_POINT : IDEIL_R_BILINEAR);
    ideil_r_quad(t, (IdeilRRect){0, 0, tw, th}, d, 0xFFFFFFFFu);
    ideil_r_clip_pop();
  }
}
/* Primitive 10, an image file (c/ideil_gui_pxplay.c): `path` stretched into `r` (window points), mipmapped
 * once and drawn trilinear, so a picture 2^n times the rect's pixels (the 256 px Welcome logo at 64 pt,
 * 1x and 2x) is box-filtered to exactly its size; no transparency grid. A file that fails is skipped. */
void ideil_gui_image_px(const char *path, IdeilRRect r) {
  int id = ideil_gui_tex_find(path, 1);
  if (!id && ideil_gui_cache_ask(3, path, strlen(path))) id = ideil_gui_tex_find(path, 1);  /* Lean loads it */
  IdeilRTex *t = ideil_gui_tex(id); if (!t) return;
  ideil_r_texture_filter(t, IDEIL_R_TRILINEAR);  /* the mipmaps made on the first draw */
  int w, h; ideil_r_texture_size(t, &w, &h); ideil_r_quad(t, (IdeilRRect){0, 0, w, h}, r, 0xFFFFFFFFu);
}
void ideil_gui_images_unload(void) { g_nimgs = 0; ideil_gui_imgmem_unload(); }  /* main thread: every texture freed */
#endif
