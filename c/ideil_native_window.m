/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native window: an NSWindow with the native view (c/ideil_native_view.m) as its content, resizable,
 * with a minimum size and a title, and its delegate. The close button asks, it does not close
 * (windowShouldClose: notes it for Lean, as GLFW's WindowShouldClose); the key window's changes are the
 * focus; a live resize is noted between its start and end, and each size the view takes calls the
 * resized hook. A hidden window (the test executable's) is made for posted events only: the app stays an
 * accessory that never activates, and the window is transparent, ignores the pointer, and stays at
 * x, y < -20000, where no screen is. The event poll takes every event in the queue and dispatches it,
 * as GLFW's poll does. Main thread. Objective-C (ARC): NSWindow and NSApplication are AppKit API. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
@interface IdeilWindow : NSWindow @end
@interface IdeilWindowWatch : NSObject <NSWindowDelegate> @end
static IdeilWindow *g_win; static IdeilWindowWatch *g_watch; static IdeilView *g_view;
static int g_hidden, g_close, g_focused, g_live, g_resizes;
@implementation IdeilWindow
/* A hidden window keeps its frame off every screen (AppKit would move it back onto one). */
- (NSRect)constrainFrameRect:(NSRect)r toScreen:(NSScreen *)s { return g_hidden ? r : [super constrainFrameRect:r toScreen:s]; }
@end
@implementation IdeilWindowWatch
- (BOOL)windowShouldClose:(NSWindow *)w { g_close = 1; return NO; }  /* Lean decides; noted until read */
- (void)windowDidBecomeKey:(NSNotification *)n { g_focused = 1; }  /* the focus came */
- (void)windowDidResignKey:(NSNotification *)n { g_focused = 0; }  /* the focus went */
- (void)windowWillStartLiveResize:(NSNotification *)n { g_live = 1; }  /* the user drags an edge */
- (void)windowDidEndLiveResize:(NSNotification *)n { g_live = 0; }  /* the drag ended */
- (void)windowDidResize:(NSNotification *)n { g_resizes++; }  /* any new size */
@end
/* Open the window (one at a time): w x h points of content, at least 400 x 300, the title; hidden: see the
 * header. The app is made and launched first when no one did. 1 when open. */
int ideil_native_window_open(int w, int h, const char *title, int hidden) {
  if (g_win) return 1;
  [NSApplication sharedApplication];
  [NSApp setActivationPolicy:hidden ? NSApplicationActivationPolicyAccessory : NSApplicationActivationPolicyRegular];
  if (!NSRunningApplication.currentApplication.finishedLaunching) [NSApp finishLaunching];
  g_hidden = hidden;
  NSRect r = NSMakeRect(hidden ? -20000 - w : 200, hidden ? -20000 - h : 200, w, h);
  g_win = [[IdeilWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
    NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
  if (!g_win) return 0;
  g_win.releasedWhenClosed = NO; g_win.title = @(title); g_win.contentMinSize = NSMakeSize(400, 300);
  g_win.acceptsMouseMovedEvents = YES; g_watch = [IdeilWindowWatch new]; g_win.delegate = g_watch;
  g_view = (__bridge_transfer IdeilView *)ideil_native_view_new(w, h);
  g_win.contentView = g_view; [g_win makeFirstResponder:g_view];
  if (hidden) { g_win.alphaValue = 0; g_win.ignoresMouseEvents = YES; [g_win orderFront:nil];
    [g_win setFrameOrigin:r.origin]; [g_win makeKeyWindow]; }  /* the origin again: AppKit placed it on a screen */
  else [g_win makeKeyAndOrderFront:nil];
  return 1;
}
void *ideil_native_window(void) { return (__bridge void *)g_win; }  /* the NSWindow (NULL: none open) */
int ideil_native_hidden(void) { return g_win && g_hidden; }  /* 1 for an open hidden window */
/* The event poll: every queued event dispatched (inside it, a live resize runs AppKit's own loop). */
void ideil_native_pump(void) {
  @autoreleasepool {
    NSEvent *e;
    while ((e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantPast inMode:NSDefaultRunLoopMode dequeue:YES]))
      [NSApp sendEvent:e];
  }
}
/* The state: the view's width and height in device pixels, the backing scale in percent, focused, the
 * close asked (then cleared), in a live resize, the number of resizes, on a screen. */
void ideil_native_state(uint32_t o[8]) {
  uint32_t w = 0, h = 0; double s = 1;
  if (g_view) [g_view pixels:&w height:&h scale:&s];
  o[0] = w; o[1] = h; o[2] = (uint32_t)(s * 100 + 0.5); o[3] = g_focused || g_win.isKeyWindow; o[4] = g_close;
  o[5] = g_live; o[6] = (uint32_t)g_resizes; o[7] = g_win.screen != nil; g_close = 0;
}
/* Close the window and forget it. */
void ideil_native_close(void) { [g_win orderOut:nil]; g_win.delegate = nil; g_win = nil; g_view = nil; g_watch = nil; }
#endif
