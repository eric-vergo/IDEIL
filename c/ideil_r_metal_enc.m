/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The Metal backend's start, end and flush. The start compiles the shaders (c/ideil_r_metal_msl.c) into
 * the pipelines: a target's (RGBA8) and the window's (BGRA8), each blending src * a + dst * (1 - a) on all
 * four channels (c/ideil_r.h's blending), and an opaque copy (BGRA8, no blending); and the six samplers
 * (point, bilinear, trilinear, each repeating or clamped at the edges). The flush (`ideil_r_flush`) copies
 * the frame's recorded vertices into one vertex buffer and encodes each recorded pass (c/ideil_r_metal_rec.c)
 * into one command buffer, which it commits; a readback waits for it (`ideil_m_wait`). Objects freed while
 * queued draws may name them are kept until the next commit, after which the command buffer holds them
 * until the GPU is done. Main thread. Objective-C (ARC): Metal has no C interface. */
#ifdef __APPLE__
#import <Metal/Metal.h>
#include <stdio.h>
#include "ideil_r_metal.h"
extern const char *ideil_m_msl;  /* c/ideil_r_metal_msl.c */
static id<MTLRenderPipelineState> g_rgba, g_bgra, g_opaque; static id<MTLSamplerState> g_smp[6];
static id<MTLCommandBuffer> g_last; static NSMutableArray *g_dead;
void ideil_m_bury(id o) { if (o) [g_dead addObject:o]; }  /* kept until the next flush is committed */
/* A pipeline of fragment function `fs` drawing into `pf`, blending when `blend`; nil on a failure. */
static id<MTLRenderPipelineState> pipeline(id<MTLLibrary> lib, NSString *fs, MTLPixelFormat pf, int blend) {
  MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
  d.vertexFunction = [lib newFunctionWithName:@"vs"]; d.fragmentFunction = [lib newFunctionWithName:fs];
  MTLRenderPipelineColorAttachmentDescriptor *c = d.colorAttachments[0]; c.pixelFormat = pf; c.blendingEnabled = blend;
  c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorSourceAlpha;
  c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
  return [(__bridge id<MTLDevice>)ideil_m_device() newRenderPipelineStateWithDescriptor:d error:nil];
}
/* After the window opened: the pipelines and samplers (once); none, with a line on stderr, when the shaders
 * do not compile (every flush then draws nothing). */
void ideil_r_init(void) {
  if (g_rgba) return;
  id<MTLDevice> dev = (__bridge id<MTLDevice>)ideil_m_device(); g_dead = [NSMutableArray new];
  MTLCompileOptions *o = [MTLCompileOptions new]; o.mathMode = MTLMathModeSafe;
  NSError *err = nil; id<MTLLibrary> lib = [dev newLibraryWithSource:@(ideil_m_msl) options:o error:&err];
  if (!lib) { fprintf(stderr, "ideil-gui: no Metal device or the shaders did not compile; nothing is drawn: %s\n",
    err ? err.localizedDescription.UTF8String : "no device"); return; }  /* a pipeline of no function would abort */
  g_rgba = pipeline(lib, @"draw", MTLPixelFormatRGBA8Unorm, 1); g_bgra = pipeline(lib, @"draw", MTLPixelFormatBGRA8Unorm, 1);
  g_opaque = pipeline(lib, @"opaque", MTLPixelFormatBGRA8Unorm, 0);
  for (int i = 0; i < 6; i++) {
    MTLSamplerDescriptor *s = [MTLSamplerDescriptor new]; int f = i / 2;
    s.minFilter = s.magFilter = f ? MTLSamplerMinMagFilterLinear : MTLSamplerMinMagFilterNearest;
    s.mipFilter = f == 2 ? MTLSamplerMipFilterLinear : MTLSamplerMipFilterNotMipmapped;
    s.sAddressMode = s.tAddressMode = i % 2 ? MTLSamplerAddressModeClampToEdge : MTLSamplerAddressModeRepeat;
    g_smp[i] = [dev newSamplerStateWithDescriptor:s];
  }
}
void ideil_r_shutdown(void) { ideil_m_wait(); g_rgba = g_bgra = g_opaque = nil; g_dead = nil; ideil_m_record_reset(); }  /* the GPU done, the state freed */
void ideil_m_wait(void) { [g_last waitUntilCompleted]; }  /* the last commit's work done */
void *ideil_m_opaque(void) { return (__bridge void *)g_opaque; }  /* the opaque copy (c/ideil_r_metal_read.m) */
void *ideil_m_sampler(int i) { return (__bridge void *)g_smp[i]; }
/* The recorded passes into one command buffer, committed; the record emptied. */
void ideil_r_flush(void) {
  if (!g_rgba || !ideil_m_npasses) { ideil_m_record_reset(); return; }
  id<MTLDevice> dev = (__bridge id<MTLDevice>)ideil_m_device();
  id<MTLCommandBuffer> cb = [(__bridge id<MTLCommandQueue>)ideil_m_queue() commandBuffer];
  id<MTLBuffer> vb = ideil_m_nverts ? [dev newBufferWithBytes:ideil_m_verts length:ideil_m_nverts * sizeof(IdeilMVert)
    options:MTLResourceStorageModeShared] : nil;
  for (unsigned i = 0; i < ideil_m_npasses; i++) {
    IdeilMPass p = ideil_m_passes[i]; id<MTLTexture> t = (__bridge id<MTLTexture>)p.tex;
    if (!p.count && !p.clear) continue;
    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    MTLRenderPassColorAttachmentDescriptor *a = rp.colorAttachments[0]; a.texture = t; a.storeAction = MTLStoreActionStore;
    a.loadAction = p.clear ? MTLLoadActionClear : MTLLoadActionLoad;
    a.clearColor = MTLClearColorMake((p.rgba >> 24) / 255.0, (p.rgba >> 16 & 255) / 255.0, (p.rgba >> 8 & 255) / 255.0,
      (p.rgba & 255) / 255.0);
    id<MTLRenderCommandEncoder> e = [cb renderCommandEncoderWithDescriptor:rp];
    [e setRenderPipelineState:t.pixelFormat == MTLPixelFormatBGRA8Unorm ? g_bgra : g_rgba];
    float k[2] = {p.kx, p.ky}; [e setVertexBuffer:vb offset:0 atIndex:0]; [e setVertexBytes:k length:sizeof k atIndex:1];
    for (unsigned j = p.first; j < p.first + p.count; j++) {
      IdeilMDraw d = ideil_m_draws[j];
      [e setScissorRect:d.sw < 0 ? (MTLScissorRect){0, 0, t.width, t.height} :
        (MTLScissorRect){(NSUInteger)d.sx, (NSUInteger)d.sy, (NSUInteger)d.sw, (NSUInteger)d.sh}];
      [e setFragmentTexture:(__bridge id<MTLTexture>)d.tex atIndex:0]; [e setFragmentSamplerState:g_smp[d.sampler] atIndex:0];
      [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:d.first vertexCount:d.count];
    }
    [e endEncoding];
  }
  [cb commit]; g_last = cb; ideil_m_record_reset(); [g_dead removeAllObjects];
}
#endif
