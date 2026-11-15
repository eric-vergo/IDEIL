/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The live frame on screen in step with the window's frame. A swap of the GL view's surface reaches the
 * screen at once, while AppKit's live resize shows the window's new frame with its Core Animation
 * transaction, one to three refreshes later, and the GL view's layer scales the mismatch (the resize
 * flicker, docs/qa/round8/flicker/RESULT.md). So a live frame is not swapped: the composed frame is
 * copied into an IOSurface that becomes the contents of a layer over the GL view's own contents (below
 * the web views' layers), set in the transaction that carries the window's new size, so both reach the
 * screen together; a mismatch would be a crop pinned to the top-left, never a scale. The window server
 * shows a surface's pixels as they are when it composes, also pixels drawn after the commit that set
 * it, and a commit can take several refreshes to reach the screen: a surface drawn again shows a later
 * frame ahead of its window size. So every live frame gets a new surface of its size, never drawn
 * again; ours is released two frames later (the window server keeps its own reference while it needs
 * the surface), and the layer goes once a swapped frame after the resize is on screen
 * (ideil_gui_livelayer_swapped, after the loop's swap in c/ideil_gui_trace.c; IDEIL_GUI_LIVE_LOG=1
 * logs `live layer dropped t=<s>`). Main thread, GL context current. Objective-C (ARC): CALayer,
 * IOSurface and NSWindow have no C interface. */
#ifdef __APPLE__
#define GL_SILENCE_DEPRECATION
#include "ideil_gui_mac.h"
#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurface.h>
#include <OpenGL/gl3.h>
#include <OpenGL/CGLIOSurface.h>
#define NBUF 3        /* the newest surface, the one before (still the layer's until the commit), one more */
#define HIDE_MS 50    /* a swapped frame is on screen within three refreshes at 60 Hz */
static CALayer *g_layer;
static IOSurfaceRef g_surf[NBUF];
static GLuint g_tex[NBUF], g_fbo[NBUF]; static int g_next, g_gen;
static CGLContextObj g_ctx;  /* the context the textures and framebuffers were made in */
static void drop_one(int i) {  /* slot i's framebuffer, texture and our reference to its surface go */
  if (g_fbo[i]) glDeleteFramebuffers(1, &g_fbo[i]);
  if (g_tex[i]) glDeleteTextures(1, &g_tex[i]);
  if (g_surf[i]) CFRelease(g_surf[i]);
  g_fbo[i] = g_tex[i] = 0; g_surf[i] = NULL;
}
/* A new BGRA surface of w x h pixels in slot i, the rectangle texture of a framebuffer; 0 on a failure. */
static int make_one(int i, int w, int h) {
  drop_one(i);
  NSDictionary *p = @{(id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h), (id)kIOSurfaceBytesPerElement: @4,
    (id)kIOSurfacePixelFormat: @((unsigned)'BGRA')};
  if (!(g_surf[i] = IOSurfaceCreate((__bridge CFDictionaryRef)p))) return 0;
  g_ctx = CGLGetCurrentContext(); glGenTextures(1, &g_tex[i]); glBindTexture(GL_TEXTURE_RECTANGLE, g_tex[i]);
  int ok = CGLTexImageIOSurface2D(CGLGetCurrentContext(), GL_TEXTURE_RECTANGLE, GL_RGBA, w, h, GL_BGRA,
    GL_UNSIGNED_INT_8_8_8_8_REV, g_surf[i], 0) == kCGLNoError;
  glGenFramebuffers(1, &g_fbo[i]); glBindFramebuffer(GL_FRAMEBUFFER, g_fbo[i]);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_RECTANGLE, g_tex[i], 0);
  ok = ok && glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
  glBindTexture(GL_TEXTURE_RECTANGLE, 0); glBindFramebuffer(GL_FRAMEBUFFER, 0);
  if (!ok) drop_one(i);
  return ok;
}
/* The live frame's present, after it was composed into the default framebuffer: copied (rows flipped,
 * top-left first) into a new surface of its size, the GPU waited for, and the surface made the layer's
 * contents in the current transaction. 0 when there is no layer or no surface: the caller swaps instead. */
int ideil_gui_livelayer_present(void) {
  NSWindow *win = IDEIL_NSWINDOW(); NSView *v = win.contentView; CALayer *L = v.layer;
  NSSize b = [v convertRectToBacking:v.bounds].size; int fw = (int)b.width, fh = (int)b.height;
  if (!L || fw <= 0 || fh <= 0) return 0;
  int i = g_next; g_next = (i + 1) % NBUF;
  if (!make_one(i, fw, fh)) return 0;
  glBindFramebuffer(GL_READ_FRAMEBUFFER, 0); glBindFramebuffer(GL_DRAW_FRAMEBUFFER, g_fbo[i]);
  glBlitFramebuffer(0, 0, fw, fh, 0, fh, fw, 0, GL_COLOR_BUFFER_BIT, GL_NEAREST);
  /* alpha 1 throughout: blending leaves it below 1 at anti-aliased edges, which the window server would
   * composite as premultiplied over what lies below the layer (text drawn bolder); the GL surface is opaque */
  GLfloat cc[4]; glGetFloatv(GL_COLOR_CLEAR_VALUE, cc); glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_TRUE);
  glClearColor(0, 0, 0, 1); glClear(GL_COLOR_BUFFER_BIT);
  glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE); glClearColor(cc[0], cc[1], cc[2], cc[3]);
  glBindFramebuffer(GL_FRAMEBUFFER, 0);
  glFinish();  /* the surface is complete before the window server can show it */
  if (!g_layer) {
    g_layer = [CALayer layer]; g_layer.anchorPoint = CGPointZero; g_layer.opaque = YES;
    g_layer.contentsGravity = kCAGravityTopLeft; g_layer.masksToBounds = YES;  /* a mismatch crops */
    id none = [NSNull null];
    g_layer.actions = @{@"contents": none, @"bounds": none, @"position": none, @"hidden": none};
  }
  if (g_layer.superlayer != L) [L insertSublayer:g_layer atIndex:0];  /* under the web views' layers */
  g_layer.contentsScale = win.backingScaleFactor; g_layer.frame = L.bounds;
  g_layer.contents = (__bridge id)g_surf[i]; g_layer.hidden = NO;
  g_gen++;
  return 1;
}
/* After a swap of the GL surface (the loop's frame): when the layer is shown and no live resize runs,
 * it goes HIDE_MS later, once that frame is on screen, unless a live frame came since. */
void ideil_gui_livelayer_swapped(void) {
  if (!g_layer || g_layer.hidden || IDEIL_NSWINDOW().inLiveResize) return;
  int gen = g_gen;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, HIDE_MS * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
    if (gen != g_gen || g_layer.hidden || IDEIL_NSWINDOW().inLiveResize) return;
    g_layer.hidden = YES; g_layer.contents = nil;
    /* the window closed (a quit) or another context is current: the names are not deleted, no GL call */
    if (CGLGetCurrentContext() != g_ctx) { memset(g_fbo, 0, sizeof g_fbo); memset(g_tex, 0, sizeof g_tex); }
    for (int k = 0; k < NBUF; k++) drop_one(k);
    const char *e = getenv("IDEIL_GUI_LIVE_LOG");
    if (e && e[0] == '1') fprintf(stderr, "live layer dropped t=%.3f\n", CACurrentMediaTime());
  });
}
#endif
