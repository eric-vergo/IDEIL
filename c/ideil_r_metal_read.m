/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The readbacks of c/ideil_r.h on Metal. Both see only what was flushed: they wait for the last committed
 * command buffer (c/ideil_r_metal_enc.m), not for draws still recorded. A target's pixels are read as
 * stored (rows from the top, the blended alpha, as raylib's target readback gives them); the window's
 * texture as RGBA with alpha 1 (as raylib's LoadImageFromScreen). `ideil_r_readback_surface` draws the
 * window's texture into the IOSurface with alpha 1 (the opaque pipeline) and waits for the GPU, so the
 * surface is complete before the window server can show it (the live layer, c/ideil_gui_livelayer.m).
 * Main thread. Objective-C (ARC): Metal and IOSurface have no C interface. */
#ifdef __APPLE__
#import <Metal/Metal.h>
#import <IOSurface/IOSurfaceRef.h>
#include <stdlib.h>
#include "ideil_r_metal.h"
void *ideil_m_opaque(void); void *ideil_m_sampler(int i);  /* c/ideil_r_metal_enc.m */
/* The pixels of target t (NULL: the window's texture) as RGBA8; 0 on a failure. */
int ideil_r_readback(IdeilRTex *t, IdeilRImage *out) {
  int w, h; id<MTLTexture> x = (__bridge id<MTLTexture>)(t ? t->mtl : ideil_m_window_texture(&w, &h));
  if (!x || (t && t->format != IDEIL_R_RGBA8)) return 0;
  w = (int)x.width; h = (int)x.height;
  unsigned char *px = malloc((size_t)w * h * 4); if (!px) return 0;
  ideil_m_wait();
  [x getBytes:px bytesPerRow:(NSUInteger)w * 4 fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
  if (!t) for (size_t i = 0; i < (size_t)w * h; i++) {  /* BGRA -> RGBA, opaque */
    unsigned char *p = px + i * 4, b = p[0]; p[0] = p[2]; p[2] = b; p[3] = 255; }
  *out = (IdeilRImage){px, w, h}; return 1;
}
/* The window's texture into `surface` (BGRA, w x h), alpha 1, the GPU finished; 0 on a failure. */
int ideil_r_readback_surface(void *surface, int w, int h) {
  int ww, wh; id<MTLTexture> src = (__bridge id<MTLTexture>)ideil_m_window_texture(&ww, &wh);
  id<MTLDevice> dev = (__bridge id<MTLDevice>)ideil_m_device(); id<MTLRenderPipelineState> op = (__bridge id)ideil_m_opaque();
  MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w
    height:h mipmapped:NO];
  d.usage = MTLTextureUsageRenderTarget; d.storageMode = MTLStorageModeShared;
  id<MTLTexture> dst = [dev newTextureWithDescriptor:d iosurface:(IOSurfaceRef)surface plane:0];
  if (!src || !dst || !op) return 0;
  MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
  rp.colorAttachments[0].texture = dst; rp.colorAttachments[0].loadAction = MTLLoadActionClear;
  rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1); rp.colorAttachments[0].storeAction = MTLStoreActionStore;
  /* one quad over the whole surface: units are surface pixels, texels one to one from the top-left */
  float fw = (float)w, fh = (float)h, u = fw / ww, v = fh / wh; uint32_t c = 0xffffffffu;
  IdeilMVert q[6] = {{0, 0, 0, 0, 0, 0, 1, c}, {0, fh, 0, v, 0, 0, 1, c}, {fw, fh, u, v, 0, 0, 1, c},
    {0, 0, 0, 0, 0, 0, 1, c}, {fw, fh, u, v, 0, 0, 1, c}, {fw, 0, u, 0, 0, 0, 1, c}};
  float k[2] = {2 / fw, 2 / fh};
  id<MTLCommandBuffer> cb = [(__bridge id<MTLCommandQueue>)ideil_m_queue() commandBuffer];
  id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
  [e setRenderPipelineState:op]; [e setVertexBytes:q length:sizeof q atIndex:0]; [e setVertexBytes:k length:sizeof k atIndex:1];
  [e setFragmentTexture:src atIndex:0]; [e setFragmentSamplerState:(__bridge id)ideil_m_sampler(1) atIndex:0];
  [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6]; [e endEncoding];
  [cb commit]; [cb waitUntilCompleted];
  return 1;
}
#endif
