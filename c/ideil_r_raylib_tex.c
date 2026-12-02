/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The textures, targets and readbacks of c/ideil_r.h over raylib, and the decoder of images in memory
 * (raylib's LoadImageFromMemory: stb_image; the PNG writer is c/ideil_r_raylib_png.c). An image whose
 * header names more than IDEIL_R_MAX_PIXELS pixels is not decoded. A handle is malloc'd here and freed
 * with its texture. Decoded pictures become RGBA8 by copying bytes (grey g gives g, g, g; no alpha gives
 * 255), which samples as raylib's own grey and RGB textures do. Textures and readbacks: the main thread;
 * the images in memory: any thread. C: raylib's Texture2D and Image pass by value. */
#ifdef __APPLE__
#include "ideil_r_raylib.h"
#include <stdlib.h>
#include <string.h>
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
/* The width and height a PNG, GIF, BMP or QOI header names (stb_image allocates them before it decodes);
 * 0 for any other header. */
static int dims(const unsigned char *b, int n, double *w, double *h) {
#define BE(i) ((double)((unsigned)b[i] << 24 | (unsigned)b[i + 1] << 16 | (unsigned)b[i + 2] << 8 | b[i + 3]))
  if (n >= 24 && b[0] == 0x89 && b[1] == 'P') { *w = BE(16); *h = BE(20); return 1; }
  if (n >= 12 && !memcmp(b, "qoif", 4)) { *w = BE(4); *h = BE(8); return 1; }
  if (n >= 10 && !memcmp(b, "GIF8", 4)) { *w = b[6] | b[7] << 8; *h = b[8] | b[9] << 8; return 1; }
  if (n >= 26 && b[0] == 'B' && b[1] == 'M') { int32_t x, y; memcpy(&x, b + 18, 4); memcpy(&y, b + 22, 4);
    *w = x < 0 ? -(double)x : x; *h = y < 0 ? -(double)y : y; return 1; }
  return 0;
}
/* Decoded by LoadImageFromMemory, unless the header names more than IDEIL_R_MAX_PIXELS pixels. */
int ideil_r_decode(const char *ext, const void *bytes, int n, IdeilRImage *out) {
  double w, h;
  if (dims(bytes, n, &w, &h) && w * h > IDEIL_R_MAX_PIXELS) return 0;
  return take(LoadImageFromMemory(ext, bytes, n), out);
}
#endif
