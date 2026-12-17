/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The display link: the refresh clock of the frame's pace (c/ideil_gui_pace.c), which decides nothing. The
 * link is the view's (NSView's displayLinkWithTarget:selector:), so it follows the window from one display to
 * another, at that display's rate (a ProMotion display's top rate); a window on no screen (a background
 * instance) takes the main display's. It runs on a thread of its own with a run loop, because the main thread
 * serves the Lean thread's jobs and runs no run loop between them. Each tick goes to c/ideil_gui_refresh.c,
 * which says whether the link goes on (its rules are Lean's); a frame's wait starts a stopped link again.
 * The thread and the link last as long as the process: the process ends with its window, and from the
 * window's close on the link stops at its next tick and draws no trace. Objective-C (ARC): CADisplayLink and
 * NSScreen are AppKit and Core Animation API. */
#ifdef __APPLE__
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <lean/lean.h>
#include "ideil_native.h"
int ideil_gui_pace_tick(uint64_t up, uint64_t t, uint64_t p);  /* c/ideil_gui_refresh.c */
void ideil_gui_link_rules(unsigned pause, unsigned window, unsigned cap);  /* c/ideil_gui_refresh.c */
void ideil_gui_trace_tick(uint64_t t, uint64_t p);  /* c/ideil_gui_trace.c */
void ideil_gui_pace_use_link(int on); int ideil_gui_refresh_fixed(void);  /* c/ideil_gui_pace.c */
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
static CADisplayLink *g_link; static CFRunLoopRef g_loop;
@interface IdeilLinkTarget : NSObject
@end
@implementation IdeilLinkTarget
/* The link's thread, at each refresh: the tick to the pace, which says whether the link goes on. */
- (void)tick:(CADisplayLink *)l {
  uint64_t up = (uint64_t)(l.timestamp * 1e9), t = ideil_native_trace_ns(l.timestamp);
  uint64_t p = (uint64_t)((l.targetTimestamp - l.timestamp) * 1e9);
  int go = ideil_gui_pace_tick(up, t, p);
  if (go >= 0) ideil_gui_trace_tick(t, p);
  if (go <= 0) l.paused = YES;
}
@end
/* Main thread, after c/ideil_gui_refresh.c's ideil_gui_link_want said so: the stopped link starts again (a
 * block on its own thread, which runs after the tick that stopped it). */
void ideil_gui_link_resume(void) {
  if (!g_loop) return;
  CFRunLoopPerformBlock(g_loop, kCFRunLoopCommonModes, ^{ g_link.paused = NO; }); CFRunLoopWakeUp(g_loop);
}
/* The switch (IdeilGui.Native.rlPaceLink): `want` 1 starts the link on the window's view and paces by it, by
 * Lean's rules (IdeilGui.Pace.Rules); the result is 1 when it runs. 0, or no screen at all: the pace's timer.
 * Called once, after the window opened. */
LEAN_EXPORT lean_obj_res ideil_gui_pace_link(uint8_t want, uint32_t pause, uint32_t window, uint32_t cap) {
  __block int on = 0;
  ideil_gui_link_rules(pause, window, cap);
  if (want) ideil_gui_on_main(^{
    NSView *v = ((__bridge NSWindow *)ideil_native_window()).contentView;
    NSScreen *s = v.window.screen; double hz = ideil_gui_refresh_fixed();  /* else the fastest display's */
    if (!hz) for (NSScreen *o in NSScreen.screens) hz = MAX(hz, o.maximumFramesPerSecond);
    CADisplayLink *l = s ? [v displayLinkWithTarget:[IdeilLinkTarget new] selector:@selector(tick:)]
      : [NSScreen.mainScreen displayLinkWithTarget:[IdeilLinkTarget new] selector:@selector(tick:)];
    if (!l || hz <= 0) return;
    l.preferredFrameRateRange = CAFrameRateRangeMake(hz, hz, hz); l.paused = YES; g_link = l;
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
