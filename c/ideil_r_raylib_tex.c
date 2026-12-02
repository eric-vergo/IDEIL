/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The textures, targets and readbacks of c/ideil_r.h over raylib, and the images in memory (raylib's
 * image functions: stb_image decodes, stb_image_write writes PNG). A handle is malloc'd here and freed
 * with its texture. Decoded pictures become RGBA8 by copying bytes (grey g gives g, g, g; no alpha gives
 * 255), which samples as raylib's own grey and RGB textures do. Textures and readbacks: the main thread;
 * the images in memory: any thread. C: raylib's Texture2D and Image pass by value. */
#ifdef __APPLE__
#include "ideil_r_raylib.h"
#include <stdlib.h>
#define RGBA PIXELFORMAT_UNCOMPRESSED_R8G8B8A8
/* LoadTextureFromImage of `px` (zeros for NULL), point-sampled and repeated (raylib's defaults). */
IdeilRTex *ideil_r_texture_new(int w, int h, int format, const void *px) {
  int bpp = format == IDEIL_R_GRAY_ALPHA ? 2 : 4; void *z = px ? NULL : calloc((size_t)w * h, bpp);
  Image im = {px ? (void *)px : z, w, h, 1, bpp == 2 ? PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA : RGBA};
  Texture2D tx = im.data ? LoadTextureFromImage(im) : (Texture2D){0}; free(z);
  IdeilRTex *t = tx.id ? calloc(1, sizeof *t) : NULL;
  if (t) t->rt.texture = tx; else if (tx.id) UnloadTexture(tx);
  return t;
}
IdeilRTex *ideil_r_target_new(int w, int h) {  /* LoadRenderTexture; NULL when it failed, as a texture */
  RenderTexture2D rt = LoadRenderTexture(w, h); IdeilRTex *t = rt.id ? calloc(1, sizeof *t) : NULL;
  if (t) { t->rt = rt; t->target = 1; } else if (rt.id) UnloadRenderTexture(rt);
  return t;
}
void ideil_r_texture_update(IdeilRTex *t, int x, int y, int w, int h, const void *px) {  /* the texels replaced: UpdateTextureRec */
  if (t) UpdateTextureRec(t->rt.texture, (Rectangle){x, y, w, h}, px);
}
void ideil_r_texture_filter(IdeilRTex *t, int filter) {  /* SetTextureFilter; trilinear: the mipmaps first */
  if (!t) return;
  if (filter == IDEIL_R_TRILINEAR && t->rt.texture.mipmaps <= 1) GenTextureMipmaps(&t->rt.texture);
  SetTextureFilter(t->rt.texture, filter == IDEIL_R_POINT ? TEXTURE_FILTER_POINT :
    filter == IDEIL_R_BILINEAR ? TEXTURE_FILTER_BILINEAR : TEXTURE_FILTER_TRILINEAR);
}
void ideil_r_texture_clamp(IdeilRTex *t) { if (t) SetTextureWrap(t->rt.texture, TEXTURE_WRAP_CLAMP); }  /* the edges clamped, SetTextureWrap */
void ideil_r_texture_size(const IdeilRTex *t, int *w, int *h) {  /* its texels (0 x 0 for NULL) */
  *w = t ? t->rt.texture.width : 0; *h = t ? t->rt.texture.height : 0;
}
void ideil_r_texture_free(IdeilRTex *t) {  /* UnloadRenderTexture or UnloadTexture, the handle freed */
  if (!t) return;
  if (t->target) UnloadRenderTexture(t->rt); else UnloadTexture(t->rt.texture);
  free(t);
}
/* `im` as an RGBA8 image in `out` (taking its pixels); 0 without pixels. */
static int take(Image im, IdeilRImage *out) {
  if (!im.data) return 0;
  if (im.format != RGBA && im.format != PIXELFORMAT_UNCOMPRESSED_GRAYSCALE && im.format !=
      PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA && im.format != PIXELFORMAT_UNCOMPRESSED_R8G8B8) ImageFormat(&im, RGBA);
  int n = im.width * im.height, f = im.format; unsigned char *s = im.data, *d = s;
  if (f != RGBA && (d = malloc((size_t)n * 4))) {
    int c = f == PIXELFORMAT_UNCOMPRESSED_GRAYSCALE ? 1 : f == PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA ? 2 : 3;
    for (int i = 0; i < n; i++) {
      const unsigned char *p = s + (size_t)i * c; unsigned char *q = d + (size_t)i * 4;
      q[0] = p[0]; q[1] = c == 3 ? p[1] : p[0]; q[2] = c == 3 ? p[2] : p[0]; q[3] = c == 2 ? p[1] : 255;
    }
    free(s);
  }
  if (!d) { free(s); return 0; }
  *out = (IdeilRImage){d, im.width, im.height}; return 1;
}
/* LoadImageFromScreen, or LoadImageFromTexture with the rows flipped for a target. */
int ideil_r_readback(IdeilRTex *t, IdeilRImage *out) {
  Image im = t ? LoadImageFromTexture(t->rt.texture) : LoadImageFromScreen();
  if (t && t->target && im.data) ImageFlipVertical(&im);
  return take(im, out);
}
int ideil_r_decode(const char *ext, const void *bytes, int n, IdeilRImage *out) {  /* decoded by LoadImageFromMemory */
  return take(LoadImageFromMemory(ext, bytes, n), out);
}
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
