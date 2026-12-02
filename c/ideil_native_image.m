/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Images decoded by ImageIO (PNG, JPEG, GIF, BMP; the first frame), to RGBA8 with straight alpha: the
 * decoder of the native backend, made to give the bytes stb_image's decoder gives (the fingerprints of
 * LeanTests/NativeView.lean). So the samples
 * are read as the file holds them: no colour matching (a profile or a gAMA chunk changes nothing, as in
 * stb_image), 16-bit samples cut to their high byte (stb_image's conversion), grey widened to (g, g, g),
 * no alpha read as 255. Only an image whose samples are not 8 or 16-bit integers in RGB or grey (an
 * indexed, CMYK or floating-point one) is drawn into an sRGB bitmap instead; its partly transparent pixels
 * may then differ by the rounding of premultiplied alpha. An image whose header names more than
 * IDEIL_R_MAX_PIXELS pixels is not decoded (the size is read before any pixel is). Any thread.
 * Objective-C (ARC): ImageIO and Core Graphics are C API, the Objective-C here is only the files' common
 * build. */
#ifdef __APPLE__
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#include <stdlib.h>
#include "ideil_native.h"
#include "ideil_r.h"
/* Sample c (0..nc-1) of pixel i of a raw image with bc bytes a sample, big- or little-endian, high byte. */
static unsigned sample(const uint8_t *row, size_t i, int c, int nc, int bc, int little) {
  const uint8_t *p = row + (i * nc + c) * bc; return bc == 2 && little ? p[1] : p[0]; }
/* The samples as the file holds them; 0 when the layout is not one read here. */
static int raw(CGImageRef im, unsigned char *out, size_t w, size_t h) {
  CGBitmapInfo bi = CGImageGetBitmapInfo(im); CGImageAlphaInfo ai = CGImageGetAlphaInfo(im);
  size_t bpc = CGImageGetBitsPerComponent(im), bpp = CGImageGetBitsPerPixel(im), rb = CGImageGetBytesPerRow(im);
  CGColorSpaceModel model = CGColorSpaceGetModel(CGImageGetColorSpace(im));
  if ((bpc != 8 && bpc != 16) || (bi & kCGBitmapFloatComponents) || (model != kCGColorSpaceModelRGB &&
      model != kCGColorSpaceModelMonochrome)) return 0;
  int ncol = model == kCGColorSpaceModelRGB ? 3 : 1, bc = (int)bpc / 8, nc = (int)bpp / (int)bpc;
  int extra = nc - ncol, first = ai == kCGImageAlphaFirst || ai == kCGImageAlphaPremultipliedFirst ||
    ai == kCGImageAlphaNoneSkipFirst, alpha = ai != kCGImageAlphaNone && ai != kCGImageAlphaNoneSkipFirst &&
    ai != kCGImageAlphaNoneSkipLast, pre = ai == kCGImageAlphaPremultipliedFirst || ai == kCGImageAlphaPremultipliedLast;
  CGBitmapInfo order = bi & kCGBitmapByteOrderMask;
  int little = order == kCGBitmapByteOrder16Little, swap = order == kCGBitmapByteOrder32Little && bc == 1 && nc == 4;
  if (extra < 0 || extra > 1 || (extra == 0 && alpha) || (order == kCGBitmapByteOrder32Little && !swap)) return 0;
  CFDataRef d = CGDataProviderCopyData(CGImageGetDataProvider(im));
  if (!d || (size_t)CFDataGetLength(d) < rb * (h - 1) + w * (size_t)(nc * bc)) { if (d) CFRelease(d); return 0; }
  const uint8_t *src = CFDataGetBytePtr(d);
  for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) {
    const uint8_t *row = src + y * rb; unsigned char *q = out + (y * w + x) * 4; unsigned v[4];
    for (int c = 0; c < nc; c++) v[c] = sample(row, x, swap ? 3 - c : c, nc, bc, little);
    int c0 = first && extra ? 1 : 0; unsigned a = alpha ? v[first ? 0 : ncol] : 255;
    for (int c = 0; c < 3; c++) {
      unsigned s = v[c0 + (ncol == 3 ? c : 0)];
      q[c] = (unsigned char)(pre ? (a ? (s * 255 + a / 2) / a > 255 ? 255 : (s * 255 + a / 2) / a : 0) : s);
    }
    q[3] = (unsigned char)a;
  }
  CFRelease(d); return 1;
}
/* Any other image drawn into an sRGB bitmap (premultiplied), then made straight. */
static int drawn(CGImageRef im, unsigned char *out, size_t w, size_t h) {
  CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef g = CGBitmapContextCreate(out, w, h, 8, w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(cs);
  if (!g) return 0;
  CGContextSetBlendMode(g, kCGBlendModeCopy); CGContextDrawImage(g, CGRectMake(0, 0, w, h), im); CGContextRelease(g);
  for (size_t i = 0; i < w * h; i++) { unsigned char *q = out + i * 4; unsigned a = q[3];
    for (int c = 0; c < 3 && a && a < 255; c++) { unsigned s = (q[c] * 255 + a / 2) / a; q[c] = (unsigned char)(s > 255 ? 255 : s); } }
  return 1;
}
/* `n` bytes of an image file decoded into a malloc'd w x h RGBA8 array; 1 when decoded. */
int ideil_native_decode(const void *bytes, size_t n, unsigned char **px, int *w, int *h) {
  CFDataRef d = CFDataCreateWithBytesNoCopy(NULL, bytes, (CFIndex)n, kCFAllocatorNull);
  CGImageSourceRef s = d ? CGImageSourceCreateWithData(d, NULL) : NULL;
  CGImageRef im = s ? CGImageSourceCreateImageAtIndex(s, 0, NULL) : NULL;
  size_t iw = im ? CGImageGetWidth(im) : 0, ih = im ? CGImageGetHeight(im) : 0;
  unsigned char *out = iw && ih && (double)iw * ih <= IDEIL_R_MAX_PIXELS ? malloc(iw * ih * 4) : NULL;  /* c/ideil_r.h */
  int ok = out && (raw(im, out, iw, ih) || drawn(im, out, iw, ih));
  if (ok) { *px = out; *w = (int)iw; *h = (int)ih; } else free(out);
  if (im) CGImageRelease(im);
  if (s) CFRelease(s);
  if (d) CFRelease(d);
  return ok;
}
#endif
