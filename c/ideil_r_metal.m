/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The Metal backend of c/ideil_r.h: the device, the native view's CAMetalLayer, the window's size, its
 * frame and its present. The window is drawn into a texture of the view's pixel size (BGRA8, not sRGB, so
 * blending is on the encoded values, as c/ideil_r.h states); `ideil_r_present` copies it into the
 * layer's next drawable and presents that, so a readback of the window and the live layer's copy read a
 * frame that stays, and a window that is not visible (the hidden test window) takes no drawable at all;
 * when the window becomes visible again, that kept frame is presented (tests/gui/uncover_check.sh).
 * The layer's colour space is set to none (a new CAMetalLayer's is sRGB, which the window server converts
 * to the display's): untagged, its values are shown as the display's own (docs/measurements/metal-colour.md).
 * It is opaque, its drawable the texture's size.
 * Units: the window's points; its pixels per point are the backing scale, or 1 when the window's backing
 * store has one pixel a point (IDEIL_GUI_SCALE=1, c/ideil_gui_nwin.m). The recording is
 * c/ideil_r_metal_rec.c, the encoding c/ideil_r_metal_enc.m, the textures c/ideil_r_metal_tex.m. Main
 * thread. Objective-C (ARC): Metal, Core Animation and AppKit have no C interface. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include "ideil_r_metal.h"
static id<MTLDevice> g_dev; static id<MTLCommandQueue> g_q; static CAMetalLayer *g_layer;
static __weak NSView *g_view; static int g_hidpi = 1; static id<MTLTexture> g_win;
void ideil_m_bury(id o);  /* c/ideil_r_metal_enc.m: kept until the next flush is committed */
unsigned ideil_gui_trace_tag(void); void ideil_gui_trace_presented(unsigned n, double t);  /* c/ideil_gui_trace.c */
static void start(void) {  /* the device and its queue, once */
  if (!g_dev) { g_dev = MTLCreateSystemDefaultDevice(); g_q = [g_dev newCommandQueue]; }
}
void *ideil_m_device(void) { start(); return (__bridge void *)g_dev; }  /* the MTLDevice, made once */
void *ideil_m_queue(void) { start(); return (__bridge void *)g_q; }  /* its command queue, made once */
/* The layer maker of c/ideil_native.h (set before the window opens): the view's CAMetalLayer, retained. */
void *ideil_r_metal_layer(void) {
  start(); g_layer = [CAMetalLayer layer]; g_layer.device = g_dev;
  g_layer.pixelFormat = MTLPixelFormatBGRA8Unorm; g_layer.framebufferOnly = NO; g_layer.opaque = YES;
  g_layer.colorspace = NULL;  /* untagged (the default is sRGB) */
  return (__bridge_retained void *)g_layer;
}
/* The view (see the header). When its window becomes visible again (uncovered, restored, ordered in), its
 * last flushed frame is presented: a frame flushed while it was not visible was not. */
void ideil_r_metal_view(void *view, int hidpi) {
  static id watch;
  g_view = (__bridge NSView *)view; g_hidpi = hidpi;
  if (!watch) watch = [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidChangeOcclusionStateNotification
    object:nil queue:nil usingBlock:^(NSNotification *n) {
      if (n.object == g_view.window && (g_view.window.occlusionState & NSWindowOcclusionStateVisible)) ideil_r_present();
    }];
}
void ideil_r_window_points(int *w, int *h) {  /* the view's size in points, whole */
  NSSize s = g_view ? g_view.bounds.size : NSZeroSize; *w = (int)s.width; *h = (int)s.height;
}
void ideil_r_window_pixels(int *w, int *h) {  /* its backing pixels (its points when one pixel a point) */
  NSRect b = g_view ? (g_hidpi ? [g_view convertRectToBacking:g_view.bounds] : g_view.bounds) : NSZeroRect;
  *w = (int)b.size.width; *h = (int)b.size.height;
}
float ideil_r_dpi(void) { float k = g_view.window ? (float)g_view.window.backingScaleFactor : 0; return k > 0 ? k : 1.0f; }  /* backing pixels per point */
/* The window's texture at the window's pixel size now (made again when that changed; the old one is kept
 * until the next flush, as queued passes may name it); NULL before the window has a size. */
void *ideil_m_window_texture(int *w, int *h) {
  int pw, ph; ideil_r_window_pixels(&pw, &ph); if (pw < 1) pw = 1;
  if (ph < 1) ph = 1;
  if (!g_win || (int)g_win.width != pw || (int)g_win.height != ph) {
    if (g_win) ideil_m_bury(g_win);
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
      width:pw height:ph mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead; d.storageMode = MTLStorageModeShared;
    start(); g_win = [g_dev newTextureWithDescriptor:d];
  }
  *w = pw; *h = ph; return (__bridge void *)g_win;
}
void ideil_r_frame_begin(void) { ideil_r_target(NULL, 1); }  /* the window, a new frame */
/* The window's flushed frame to the screen: copied into the layer's next drawable, which is presented;
 * 1 when a drawable was acquired and its present queued, 0 when none was (no window, not visible, no drawable).
 * When tracing, the drawable's presented handler (a Metal thread) hands the trace when it reached the screen. */
int ideil_r_present(void) {
  NSWindow *w = g_view.window;
  if (!g_layer || !g_win || !w || !(w.occlusionState & NSWindowOcclusionStateVisible)) return 0;
  CGSize s = CGSizeMake(g_win.width, g_win.height);
  if (!CGSizeEqualToSize(g_layer.drawableSize, s)) g_layer.drawableSize = s;
  id<CAMetalDrawable> d = [g_layer nextDrawable];
  if (!d || d.texture.width != g_win.width || d.texture.height != g_win.height) return 0;
  id<MTLCommandBuffer> cb = [g_q commandBuffer]; id<MTLBlitCommandEncoder> b = [cb blitCommandEncoder];
  [b copyFromTexture:g_win sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
    sourceSize:MTLSizeMake(g_win.width, g_win.height, 1) toTexture:d.texture destinationSlice:0
    destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
  unsigned tag = ideil_gui_trace_tag();
  if (tag) [d addPresentedHandler:^(id<MTLDrawable> x) { ideil_gui_trace_presented(tag, x.presentedTime); }];
  [b endEncoding]; [cb presentDrawable:d]; [cb commit]; return 1;
}
#endif
