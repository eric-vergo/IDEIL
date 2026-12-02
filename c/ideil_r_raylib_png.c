/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The PNG files of c/ideil_r.h (the shots and the page snapshots over them) and the images' pixels freed,
 * through raylib's image functions on the CPU (stb_image reads, stb_image_write writes PNG). Both drawing
 * backends link it (c/ideil_r_raylib*.c, c/ideil_r_metal*.m), so a shot's file is the same bytes whichever
 * draws. Any thread. C: raylib's Image and Rectangle pass by value. */
#ifdef __APPLE__
#include "ideil_r.h"
#include <stdlib.h>
#include <raylib.h>
#define RGBA PIXELFORMAT_UNCOMPRESSED_R8G8B8A8
int ideil_r_png_save(const char *path, const IdeilRImage *im, int rgb) {  /* ExportImage (RGB: a converted copy) */
  Image a = {im->px, im->w, im->h, 1, RGBA};
  if (!rgb) return ExportImage(a, path);
  Image c = ImageCopy(a); ImageFormat(&c, PIXELFORMAT_UNCOMPRESSED_R8G8B8);
  int ok = ExportImage(c, path); UnloadImage(c); return ok;
}
int ideil_r_png_overlay(const char *base, const char *over, int same, int x, int y, int w, int h) {  /* LoadImage, ImageDrawImagePro, ExportImage */
  Image b = LoadImage(base), o = LoadImage(over); int ok = b.data && o.data;
  Rectangle d = {x, y, w, h};
  if (ok) { ImageDrawImagePro(&b, o, same ? d : (Rectangle){0, 0, o.width, o.height}, d, (Vector2){0, 0}, 0, WHITE);
    ok = ExportImage(b, base); }
  if (b.data) UnloadImage(b);
  if (o.data) UnloadImage(o);
  return ok;
}
void ideil_r_image_free(IdeilRImage *im) { free(im->px); im->px = NULL; }  /* the pixels freed */
#endif
