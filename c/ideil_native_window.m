/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native window: an NSWindow with the native view (c/ideil_native_view.m) as its content, resizable,
 * with a minimum size and a title, and its delegate, which is also the app's. The close button asks, it does
 * not close (windowShouldClose: notes it for Lean), and so does a quit request of the system (the Quit
 * Apple event of the Dock and a log-out, and applicationShouldTerminate:, note the same and cancel; Lean
 * quits itself); each first commits the input method's marked text into the queue, before the request, as
 * a text view does when it loses the focus, so the quit sees it as typed text; the key window's changes are the
 * focus (a lost focus also forgets the modifier keys held); a live resize is noted between its start and
 * end, and each size the view takes calls the resized hook. A hidden window (the test programs') is opened
 * only in a background instance (IDEIL_GUI_BACKGROUND=1, c/ideil_gui_bg.m): that file keeps the app
 * from ever activating, parks every window transparent, click-through and off every screen, and
 * gives the app a private pasteboard; here the window is only marked hidden, which is what lets test
 * input reach it (c/ideil_native_inject.m). The event poll takes every event in the queue and dispatches
 * it. Closing forgets the window's state and the view's queued input. Main thread.
 * Objective-C (ARC): NSWindow and NSApplication are AppKit API. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
@interface IdeilWindowWatch : NSObject <NSWindowDelegate, NSApplicationDelegate> @end
/* The window: it can become key and main also while minimised, so Accessibility still names it a
 * standard window (AXStandardWindow) then, as it does for a window that is on the screen. */
@interface IdeilWindow : NSWindow @end
@implementation IdeilWindow
- (BOOL)canBecomeKeyWindow { return YES; }  /* also while minimised */
- (BOOL)canBecomeMainWindow { return YES; }  /* also while minimised */
@end
static NSWindow *g_win; static IdeilWindowWatch *g_watch; static IdeilView *g_view;
static int g_hidden, g_close, g_focused, g_live, g_resizes;
@implementation IdeilWindowWatch
- (BOOL)windowShouldClose:(NSWindow *)w { ideil_native_mark_commit(); g_close = 1; return NO; }  /* noted for Lean, which decides */
/* the system's quit (the Dock's Quit, a log-out): the close request Lean reads, then IDEiL quits itself */
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a { ideil_native_mark_commit(); g_close = 1; return NSTerminateCancel; }
- (void)quit:(NSAppleEventDescriptor *)e reply:(NSAppleEventDescriptor *)r { ideil_native_mark_commit(); g_close = 1; }  /* the same */
- (void)windowDidBecomeKey:(NSNotification *)n { g_focused = 1; }  /* the focus came */
- (void)windowDidResignKey:(NSNotification *)n { g_focused = 0; ideil_native_keys_reset(); }  /* the focus went */
- (void)windowWillStartLiveResize:(NSNotification *)n { g_live = 1; }  /* the user drags an edge */
- (void)windowDidEndLiveResize:(NSNotification *)n { g_live = 0; }  /* the drag ended */
- (void)windowDidResize:(NSNotification *)n { g_resizes++; }  /* any new size */
@end
/* Open the window (one at a time): w x h points of content, at least 400 x 300, the title; hidden: see the
 * header (0 outside a background instance). The app is made and launched first when no one did. 1 when open. */
int ideil_native_window_open(int w, int h, const char *title, int hidden) {
  if (g_win) return 1;
  if (hidden && !ideil_gui_background()) return 0;
  [NSApplication sharedApplication];
  [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];  /* Prohibited in a background instance */
  if (!NSRunningApplication.currentApplication.finishedLaunching) [NSApp finishLaunching];
  g_hidden = hidden;
  g_win = [[IdeilWindow alloc] initWithContentRect:NSMakeRect(200, 200, w, h) styleMask:NSWindowStyleMaskTitled |
    NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
  if (!g_win) return 0;
  g_win.releasedWhenClosed = NO; g_win.title = @(title); g_win.contentMinSize = NSMakeSize(400, 300);
  g_win.acceptsMouseMovedEvents = YES; g_watch = [IdeilWindowWatch new]; g_win.delegate = g_watch; NSApp.delegate = g_watch;
  [NSAppleEventManager.sharedAppleEventManager setEventHandler:g_watch andSelector:@selector(quit:reply:)
    forEventClass:kCoreEventClass andEventID:kAEQuitApplication];  /* after finishLaunching, which installs AppKit's */
  g_view = (__bridge_transfer IdeilView *)ideil_native_view_new(w, h);
  g_win.contentView = g_view; [g_win makeFirstResponder:g_view];
  [g_win makeKeyAndOrderFront:nil];  /* a background instance parks it as it is ordered in */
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
/* The content to w x h points, the top-left corner kept; with `keep_min` the minimum size still holds
 * (without it, AppKit's minimum binds only the user's resize). */
void ideil_native_resize(int w, int h, int keep_min) {
  if (!g_win) return;
  NSRect c = [g_win contentRectForFrameRect:g_win.frame]; NSSize m = keep_min ? g_win.contentMinSize : NSZeroSize;
  NSSize s = NSMakeSize(MAX(w, m.width), MAX(h, m.height));
  [g_win setFrame:[g_win frameRectForContentRect:NSMakeRect(c.origin.x, NSMaxY(c) - s.height, s.width, s.height)] display:YES];
}
void ideil_native_queue_reset(void);  /* c/ideil_native_queue.c */
/* Close the window and forget it, its state and the view's queued input. */
void ideil_native_close(void) {
  [g_win orderOut:nil]; g_win.delegate = nil; g_win = nil; g_view = nil; g_watch = nil;
  g_hidden = g_close = g_focused = g_live = g_resizes = 0; ideil_native_keys_reset(); ideil_native_queue_reset();
}
#endif
