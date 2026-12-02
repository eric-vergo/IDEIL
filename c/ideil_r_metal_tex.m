/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The textures and targets of c/ideil_r.h on Metal, and its image decoder. RGBA8 texels are RGBA8Unorm;
 * grey and alpha texels are RG8Unorm read through the swizzle (r, r, r, g), so they sample as (g, g, g, a).
 * A target is RGBA8Unorm, its rows from the top (no flip: a quad from
 * it and its readback both count rows from the top). Storage is shared with the CPU, so an update and a
 * readback are copies; an update first waits for the last committed command buffer, which may still read
 * the old texels. A new texture is point-sampled and repeats its edges. Trilinear sampling makes the mipmaps once: the texture is made again with its levels, level 0
 * copied, the rest generated on the GPU. A freed texture is kept until the next flush is committed, after
 * which its command buffers hold it. Images decode through ImageIO (c/ideil_native_image.m) and their
 * pixels are freed here. Main thread, except the decoder and the free (any thread). Objective-C (ARC): Metal has no C interface. */
#ifdef __APPLE__
#import <Metal/Metal.h>
#include <stdlib.h>
#include "ideil_r_metal.h"
#include "ideil_native.h"
void ideil_m_bury(id o);  /* c/ideil_r_metal_enc.m */
static id<MTLDevice> dev(void) { return (__bridge id<MTLDevice>)ideil_m_device(); }
/* A w x h texture of `format` with `levels` mipmap levels, for sampling (and drawing into when `target`). */
static id<MTLTexture> make(int w, int h, int format, int target, int levels) {
  MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format == IDEIL_R_GRAY_ALPHA ?
    MTLPixelFormatRG8Unorm : MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:levels > 1];
  d.mipmapLevelCount = levels; d.storageMode = MTLStorageModeShared;
  d.usage = MTLTextureUsageShaderRead | (target ? MTLTextureUsageRenderTarget : 0);
  if (format == IDEIL_R_GRAY_ALPHA) d.swizzle = MTLTextureSwizzleChannelsMake(MTLTextureSwizzleRed, MTLTextureSwizzleRed,
    MTLTextureSwizzleRed, MTLTextureSwizzleGreen);
  return w > 0 && h > 0 ? [dev() newTextureWithDescriptor:d] : nil;
}
static IdeilRTex *handle(id<MTLTexture> x, int w, int h, int format, int target) {  /* NULL without a texture */
  IdeilRTex *t = x ? calloc(1, sizeof *t) : NULL;
  if (t) *t = (IdeilRTex){(__bridge_retained void *)x, w, h, format, target, IDEIL_R_POINT, 0, 1};
  return t;
}
static int bpp(const IdeilRTex *t) { return t->format == IDEIL_R_GRAY_ALPHA ? 2 : 4; }  /* bytes per texel */
void ideil_r_texture_update(IdeilRTex *t, int x, int y, int w, int h, const void *px) {  /* level 0's texels replaced, see above */
  if (!t || !px || w <= 0 || h <= 0) return;
  ideil_m_wait();
  [(__bridge id<MTLTexture>)t->mtl replaceRegion:MTLRegionMake2D(x, y, w, h) mipmapLevel:0 withBytes:px
    bytesPerRow:(NSUInteger)w * bpp(t)];
}
IdeilRTex *ideil_r_texture_new(int w, int h, int format, const void *px) {  /* `px` or zeros */
  IdeilRTex *t = handle(make(w, h, format, 0, 1), w, h, format, 0);
  void *z = t && !px ? calloc((size_t)w * h, bpp(t)) : NULL;
  if (t) ideil_r_texture_update(t, 0, 0, w, h, px ? px : z);
  free(z); return t;
}
IdeilRTex *ideil_r_target_new(int w, int h) { return handle(make(w, h, IDEIL_R_RGBA8, 1, 1), w, h, IDEIL_R_RGBA8, 1); }
IdeilRTex *ideil_m_white(void) {  /* a 1 x 1 white texture, the shapes' */
  static IdeilRTex *w; static const uint32_t one = 0xffffffffu;
  if (!w) w = ideil_r_texture_new(1, 1, IDEIL_R_RGBA8, &one);
  return w;
}
/* The sampling; trilinear: the mipmaps made first (once). */
void ideil_r_texture_filter(IdeilRTex *t, int filter) {
  if (!t) return;
  t->filter = filter < 0 || filter > 2 ? 0 : filter;
  if (filter != IDEIL_R_TRILINEAR || t->levels > 1) return;
  int n = 1; while ((t->w >> n) || (t->h >> n)) n++;
  id<MTLTexture> old = (__bridge id<MTLTexture>)t->mtl, x = make(t->w, t->h, t->format, t->target, n);
  if (!x || n < 2) return;
  id<MTLCommandBuffer> cb = [(__bridge id<MTLCommandQueue>)ideil_m_queue() commandBuffer];
  id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
  [b copyFromTexture:old sourceSlice:0 sourceLevel:0 toTexture:x destinationSlice:0 destinationLevel:0 sliceCount:1
    levelCount:1];
  [b generateMipmapsForTexture:x]; [b endEncoding]; [cb commit];
  ideil_m_bury((__bridge_transfer id)t->mtl); t->mtl = (__bridge_retained void *)x; t->levels = n;
}
void ideil_r_texture_clamp(IdeilRTex *t) { if (t) t->clamp = 1; }  /* the edges clamped */
void ideil_r_texture_size(const IdeilRTex *t, int *w, int *h) { *w = t ? t->w : 0; *h = t ? t->h : 0; }
void ideil_r_texture_free(IdeilRTex *t) {  /* the texture kept until the next flush is committed */
  if (!t) return;
  ideil_m_bury((__bridge_transfer id)t->mtl); free(t);
}
/* `n` bytes of an image file decoded by ImageIO (`ext` is not needed: ImageIO reads the header). */
int ideil_r_decode(const char *ext, const void *bytes, int n, IdeilRImage *out) {
  unsigned char *px; int w, h; (void)ext;
  if (n <= 0 || !ideil_native_decode(bytes, (size_t)n, &px, &w, &h)) return 0;
  *out = (IdeilRImage){px, w, h}; return 1;
}
void ideil_r_image_free(IdeilRImage *im) { free(im->px); im->px = NULL; }  /* the pixels freed (any thread) */
#endif
