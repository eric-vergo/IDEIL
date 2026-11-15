/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * EXPERIMENT: the live frame as layer contents, committed with the window's new frame. */
#ifdef __APPLE__
#define GL_SILENCE_DEPRECATION
#include "ideil_gui_mac.h"
#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurface.h>
#include <OpenGL/gl3.h>
#include <OpenGL/OpenGL.h>
#include <OpenGL/CGLIOSurface.h>
#define NBUF 3
static CALayer *g_layer;
static IOSurfaceRef g_surf[NBUF];
static GLuint g_tex[NBUF], g_fbo[NBUF];
static int g_w, g_h, g_next;
static void drop_surfaces(void) {
  for (int i = 0; i < NBUF; i++) {
    if (g_fbo[i]) glDeleteFramebuffers(1, &g_fbo[i]);
    if (g_tex[i]) glDeleteTextures(1, &g_tex[i]);
    if (g_surf[i]) CFRelease(g_surf[i]);
    g_fbo[i] = g_tex[i] = 0; g_surf[i] = NULL;
  }
  g_w = g_h = 0;
}
static int make_surfaces(int w, int h) {
  drop_surfaces();
  NSDictionary *p = @{(id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h), (id)kIOSurfaceBytesPerElement: @4,
    (id)kIOSurfacePixelFormat: @((unsigned)'BGRA')};
  CGLContextObj cgl = CGLGetCurrentContext();
  for (int i = 0; i < NBUF; i++) {
    g_surf[i] = IOSurfaceCreate((__bridge CFDictionaryRef)p);
    if (!g_surf[i]) return 0;
    glGenTextures(1, &g_tex[i]); glBindTexture(GL_TEXTURE_RECTANGLE, g_tex[i]);
    if (CGLTexImageIOSurface2D(cgl, GL_TEXTURE_RECTANGLE, GL_RGBA, w, h, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV,
        g_surf[i], 0) != kCGLNoError) return 0;
    glGenFramebuffers(1, &g_fbo[i]); glBindFramebuffer(GL_FRAMEBUFFER, g_fbo[i]);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_RECTANGLE, g_tex[i], 0);
    glClearColor(0, 0, 0, 1); glClear(GL_COLOR_BUFFER_BIT);
  }
  glBindTexture(GL_TEXTURE_RECTANGLE, 0); glBindFramebuffer(GL_FRAMEBUFFER, 0);
  g_w = w; g_h = h; return 1;
}
/* Main thread, after the live frame was composed into the default framebuffer (fbw x fbh pixels). */
void ideil_gui_livelayer_present(int fbw, int fbh) {
  NSWindow *win = IDEIL_NSWINDOW(); NSView *v = win.contentView; CALayer *L = v.layer;
  if (!L) return;
  CGFloat sc = win.backingScaleFactor;
  if (fbw > g_w || fbh > g_h) {
    NSSize s = win.screen ? win.screen.frame.size : NSMakeSize(fbw, fbh);
    int w = (int)fmax(fbw, s.width * sc), h = (int)fmax(fbh, s.height * sc);
    if (!make_surfaces(w, h)) { drop_surfaces(); return; }
  }
  int i = g_next;
  for (int k = 0; k < NBUF && IOSurfaceIsInUse(g_surf[i]); k++) i = (i + 1) % NBUF;
  g_next = (i + 1) % NBUF;
  glBindFramebuffer(GL_READ_FRAMEBUFFER, 0); glBindFramebuffer(GL_DRAW_FRAMEBUFFER, g_fbo[i]);
  glBlitFramebuffer(0, 0, fbw, fbh, 0, fbh, fbw, 0, GL_COLOR_BUFFER_BIT, GL_NEAREST);
  glBindFramebuffer(GL_FRAMEBUFFER, 0);
  if (getenv("IDEIL_LIVELAYER_FLUSH")) glFlush(); else glFinish();
  if (!g_layer) {
    g_layer = [CALayer layer]; g_layer.contentsGravity = kCAGravityTopLeft; g_layer.masksToBounds = YES;
    g_layer.opaque = YES; g_layer.anchorPoint = CGPointZero;
    g_layer.actions = @{@"contents": [NSNull null], @"bounds": [NSNull null], @"position": [NSNull null],
      @"hidden": [NSNull null], @"frame": [NSNull null]};
  }
  if (getenv("IDEIL_LIVELAYER_TX")) { [CATransaction begin]; [CATransaction setDisableActions:YES]; }
  if (g_layer.superlayer != L) [L insertSublayer:g_layer atIndex:0];
  g_layer.contentsScale = sc; g_layer.frame = L.bounds; g_layer.contents = (__bridge id)g_surf[i]; g_layer.hidden = NO;
  if (getenv("IDEIL_LIVELAYER_TX")) [CATransaction commit];
}
/* After the live resize: the GL surface shows the same frame again; the overlay goes. */
void ideil_gui_livelayer_end(void) {
  if (!g_layer || g_layer.hidden) return;
  [CATransaction begin]; [CATransaction setDisableActions:YES];
  g_layer.hidden = YES; g_layer.contents = nil;
  [CATransaction commit];
  drop_surfaces();
}
#endif
