/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * uncover: a test-only program over the GUI's Metal backend (c/ideil_r_metal*, linked from the built
 * archive), never linked into IDEiL; tests/tools/uncover/build.sh builds it, tests/gui/uncover_check.sh
 * runs it under the GUI lock. It shows a small window without focus (an accessory app, ordered in without
 * activation) whose layer is the backend's (`ideil_r_metal_layer`), and checks:
 *   1. the layer is untagged: its colour space is none (docs/measurements/metal-colour.md);
 *   2. a frame drawn while the window is visible is shown (red, read from a capture of the window);
 *   3. a frame drawn while the window is out of the screen list (orderOut) is not presented, and when the
 *      window is ordered in again, the window shows that frame (green), not the one drawn before it was
 *      covered (red).
 * Captures are `screencapture -x -o -l <window>` (the Screen Recording permission of the terminal's app).
 * Prints `uncover: PASS`, `uncover: FAIL <why>` or `uncover: SKIP <why>`; exit 0, 1 or 3.
 * Objective-C (ARC): AppKit, Core Animation and ImageIO have no C interface. */
#import <Cocoa/Cocoa.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/CAMetalLayer.h>
#include <spawn.h>
#include <stdio.h>
#include <sys/wait.h>
#include "../../../c/ideil_r.h"
void *ideil_r_metal_layer(void); void ideil_r_metal_view(void *view, int hidpi);
unsigned ideil_gui_trace_tag(void) { return 0; }  /* the frame trace's hooks of the backend: no trace here */
void ideil_gui_trace_presented(unsigned n, double t) { (void)n; (void)t; }
extern char **environ;
@interface UncoverView : NSView @end
@implementation UncoverView
/* makeBackingLayer: the backend's CAMetalLayer, as the GUI's native view takes it. */
- (CALayer *)makeBackingLayer { return (__bridge_transfer CALayer *)ideil_r_metal_layer(); }
@end
/* pump(s): the event queue served for `s` seconds (notifications are delivered from it). */
static void pump(double s) {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:s]; NSEvent *e;
  while ([until timeIntervalSinceNow] > 0)
    if ((e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]
        inMode:NSDefaultRunLoopMode dequeue:YES])) [NSApp sendEvent:e];
}
/* visibleAfter(w, want): whether the window's occlusion state reaches `want` within 3 s. */
static int visibleAfter(NSWindow *w, int want) {
  for (int i = 0; i < 150; i++) {
    if (!!(w.occlusionState & NSWindowOcclusionStateVisible) == want) return 1;
    pump(0.02);
  }
  return 0;
}
/* frame(rgba): one frame of one colour drawn into the window, flushed and presented. */
static void frame(uint32_t rgba) { ideil_r_frame_begin(); ideil_r_clear(rgba); ideil_r_flush(); ideil_r_present(); }
/* centre(w, path, rgb): the window captured into `path`; its centre pixel into rgb. 0 when no capture. */
static int centre(NSWindow *w, const char *path, int rgb[3]) {
  char id[32]; snprintf(id, sizeof id, "%ld", (long)w.windowNumber); pid_t pid; int st = 0;
  char *argv[] = {"/usr/sbin/screencapture", "-x", "-o", "-l", id, (char *)path, NULL};
  unlink(path);
  if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) != 0 || waitpid(pid, &st, 0) < 0 || st != 0) return 0;
  CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:@(path)], NULL);
  CGImageRef im = src ? CGImageSourceCreateImageAtIndex(src, 0, NULL) : NULL;
  if (src) CFRelease(src);
  if (!im) return 0;
  NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:im]; CGImageRelease(im);
  NSColor *c = [[rep colorAtX:rep.pixelsWide / 2 y:rep.pixelsHigh / 2] colorUsingColorSpace:NSColorSpace.genericRGBColorSpace];
  if (!c) return 0;
  rgb[0] = (int)(c.redComponent * 255 + 0.5); rgb[1] = (int)(c.greenComponent * 255 + 0.5);
  rgb[2] = (int)(c.blueComponent * 255 + 0.5); return 1;
}
/* isRed(c): whether the colour is plainly red (its red over green and blue by more than 100). */
static int isRed(const int c[3]) { return c[0] > c[1] + 100 && c[0] > c[2] + 100; }
/* isGreen(c): whether the colour is plainly green (its green over red and blue by more than 100). */
static int isGreen(const int c[3]) { return c[1] > c[0] + 100 && c[1] > c[2] + 100; }
/* main(argc, argv): the checks in order; argv[1] is the folder for the captures (default /tmp). */
int main(int argc, char **argv) { @autoreleasepool {
  const char *dir = argc > 1 ? argv[1] : "/tmp";
  char cap1[1024], cap2[1024]; snprintf(cap1, sizeof cap1, "%s/shown.png", dir); snprintf(cap2, sizeof cap2, "%s/uncovered.png", dir);
  [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory]; [NSApp finishLaunching];
  NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(60, 60, 240, 160) styleMask:NSWindowStyleMaskBorderless
    backing:NSBackingStoreBuffered defer:NO];
  w.releasedWhenClosed = NO;
  NSView *v = [[UncoverView alloc] initWithFrame:NSMakeRect(0, 0, 240, 160)];
  v.wantsLayer = YES; v.layerContentsRedrawPolicy = NSViewLayerContentsRedrawNever;
  w.contentView = v; ideil_r_metal_view((__bridge void *)v, 1);
  CAMetalLayer *layer = (CAMetalLayer *)v.layer;
  if (![layer isKindOfClass:CAMetalLayer.class]) { puts("uncover: FAIL the view's layer is not the backend's"); return 1; }
  if (layer.colorspace != NULL) { puts("uncover: FAIL the layer has a colour space (it must be untagged)"); return 1; }
  [w orderFrontRegardless]; ideil_r_init();
  if (!visibleAfter(w, 1)) { puts("uncover: SKIP the window never became visible (no display?)"); return 3; }
  frame(0xff0000ff); pump(0.3); frame(0xff0000ff); pump(0.3);
  int c[3];
  if (!centre(w, cap1, c)) { puts("uncover: SKIP no capture (Screen Recording not granted?)"); return 3; }
  if (!isRed(c)) { printf("uncover: FAIL the shown frame is not red: %d %d %d\n", c[0], c[1], c[2]); return 1; }
  [w orderOut:nil];
  if (!visibleAfter(w, 0)) { puts("uncover: SKIP the window stayed visible after orderOut"); return 3; }
  frame(0x00ff00ff); pump(0.2);  /* drawn while covered: not presented */
  [w orderFrontRegardless];
  if (!visibleAfter(w, 1)) { puts("uncover: FAIL the window did not come back"); return 1; }
  pump(0.5);
  if (!centre(w, cap2, c)) { puts("uncover: SKIP no second capture"); return 3; }
  if (!isGreen(c)) {
    printf("uncover: FAIL the uncovered window shows %s (%d %d %d), not the frame drawn while it was covered\n",
      isRed(c) ? "the frame drawn before it was covered" : "another picture", c[0], c[1], c[2]);
    return 1;
  }
  puts("uncover: PASS (untagged layer; a frame drawn while covered is shown when the window is uncovered)");
  [w orderOut:nil]; return 0;
} }
