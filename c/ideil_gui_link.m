/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The display link: the refresh clock of the frame's pace (c/ideil_gui_pace.c), which decides nothing. The
 * link is the view's (NSView's displayLinkWithTarget:selector:), so it follows the window from one display to
 * another, at that display's rate (a ProMotion display's top rate); a window on no screen (a background
 * instance) takes the main display's. It runs on a thread of its own with a run loop, because the main thread
 * serves the Lean thread's jobs and runs no run loop between them. Each tick goes to the pace (the refreshes' phase, a count
 * and a kqueue event); a tick no frame waited for in two refreshes stops the link, and the next wait starts it
 * again. Objective-C (ARC): CADisplayLink and NSScreen are AppKit and Core Animation API. */
#ifdef __APPLE__
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdatomic.h>
#include <lean/lean.h>
#include "ideil_native.h"
int ideil_gui_pace_tick(uint64_t up, uint64_t t, uint64_t p); void ideil_gui_pace_use_link(int on);  /* c/ideil_gui_pace.c */
int ideil_gui_refresh_fixed(void); void ideil_gui_on_main(void (^b)(void));  /* pace.c, c/ideil_gui_main.c */
static CADisplayLink *g_link; static CFRunLoopRef g_loop; static _Atomic int g_stopped;
@interface IdeilLinkTarget : NSObject
@end
@implementation IdeilLinkTarget
/* The link's thread, at each refresh: the tick to the pace, which says whether the link goes on. */
- (void)tick:(CADisplayLink *)l {
  double p = l.targetTimestamp - l.timestamp;
  uint64_t up = (uint64_t)(l.timestamp * 1e9);
  if (!ideil_gui_pace_tick(up, ideil_native_trace_ns(l.timestamp), (uint64_t)(p * 1e9))) { l.paused = YES; g_stopped = 1; }
}
@end
/* Any thread: a stopped link starts again (on its own thread). */
void ideil_gui_link_resume(void) {
  int one = 1;
  if (!g_loop || !atomic_compare_exchange_strong(&g_stopped, &one, 0)) return;
  CFRunLoopPerformBlock(g_loop, kCFRunLoopCommonModes, ^{ g_link.paused = NO; }); CFRunLoopWakeUp(g_loop);
}
/* The switch (IdeilGui.Native.rlPaceLink): `want` 1 starts the link on the window's view and paces by it; the
 * result is 1 when it runs. 0, or no screen at all: the pace's timer. Called once, after the window opened. */
LEAN_EXPORT lean_obj_res ideil_gui_pace_link(uint8_t want, lean_obj_arg w) {
  __block int on = 0;
  if (want) ideil_gui_on_main(^{
    NSView *v = ((__bridge NSWindow *)ideil_native_window()).contentView;
    NSScreen *s = v.window.screen; double hz = ideil_gui_refresh_fixed();  /* else the fastest display's */
    if (!hz) for (NSScreen *o in NSScreen.screens) hz = MAX(hz, o.maximumFramesPerSecond);
    CADisplayLink *l = s ? [v displayLinkWithTarget:[IdeilLinkTarget new] selector:@selector(tick:)]
      : [NSScreen.mainScreen displayLinkWithTarget:[IdeilLinkTarget new] selector:@selector(tick:)];
    if (!l || hz <= 0) return;
    l.preferredFrameRateRange = CAFrameRateRangeMake(hz, hz, hz); l.paused = YES; g_stopped = 1; g_link = l;
    dispatch_semaphore_t ready = dispatch_semaphore_create(0);
    NSThread *t = [[NSThread alloc] initWithBlock:^{
      NSRunLoop *r = NSRunLoop.currentRunLoop; [r addPort:NSMachPort.port forMode:NSDefaultRunLoopMode];  /* never empty */
      [l addToRunLoop:r forMode:NSRunLoopCommonModes]; g_loop = CFRunLoopGetCurrent();
      dispatch_semaphore_signal(ready); for (;;) [r run]; }];
    t.qualityOfService = NSQualityOfServiceUserInteractive; t.name = @"display link"; [t start];
    dispatch_semaphore_wait(ready, DISPATCH_TIME_FOREVER); ideil_gui_pace_use_link(1); on = 1;
  });
  return lean_io_result_mk_ok(lean_box(on));
}
#endif
