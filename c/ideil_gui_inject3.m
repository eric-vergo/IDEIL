/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Test hooks: the lines of $IDEIL_GUI_INJECT (c/ideil_gui_inject.m) that are not taps; nothing leaves the
 * process. `drag <x> <y> <dx> <dy> <steps> <ms>`: a left press at content point (x, y) (top-left origin; also
 * outside the content, e.g. on the resize edge), `steps` drags `ms` apart to (x+dx, y+dy), a release.
 * `anim <dw> <dh> <steps> <ms>`, `zoom`, `fullscreen`: run inside AppKit's event dispatch (an
 * application-defined event taken by a local monitor, inside the window's event poll, as AppKit's own resize
 * loop is): the window grows by (dw, dh) points in `steps` setFrame:display: calls `ms` apart on a grid of
 * absolute times (the time a live frame takes is not added to the next gap), its top-left fixed; the green
 * button's zoom; full screen on / off. `zoomq`: the zoom from the main run loop instead (a block on the main
 * queue: where AppKit performs a menu item chosen through Accessibility, mostly the idle wait); `close` the same way: the close
 * button (performClose:). `blur` / `unblur`: c/ideil_gui_inject2.m. And the size probe
 * (IDEIL_GUI_LIVE_MARK=1): at the bottom left, 2-point cells white, black, the canvas width and height in
 * pixels (14 bits each, most significant first, white = 1), white; read back from captures by
 * tests/gui/resize_probe.py. Objective-C (ARC): NSEvent and NSWindow are AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include "ideil_r.h"
void ideil_gui_inject_blur(int on); void ideil_gui_inject_key(int code);  /* c/ideil_gui_inject2.m */
extern int g_w, g_h;                      /* the canvas (c/ideil_gui_win.c) */
extern int ideil_gui_in_poll;             /* c/ideil_gui_live.m */
#define SUB 0x4134
static NSWindow *win(void) { return IDEIL_NSWINDOW(); }  /* the editor window */
static void post(NSEventType t, NSWindow *w, NSPoint s) {  /* a mouse event at screen point s, to the queue */
  NSRect f = w.frame;  /* read off the main thread (a test hook; the main thread is in the drag) */
  NSEvent *e = [NSEvent mouseEventWithType:t location:NSMakePoint(s.x - f.origin.x, s.y - f.origin.y)
    modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber
    context:nil eventNumber:0 clickCount:1 pressure:t == NSEventTypeLeftMouseUp ? 0 : 1];
  [NSApp postEvent:e atStart:NO];
}
static void run(NSEvent *e) {  /* main thread, inside the dispatch */
  NSWindow *w = win(); long op = e.data1, a = e.data2;
  fprintf(stderr, "inject %s in-poll=%d\n", op == 1 ? "anim" : op == 2 ? "zoom" : "fullscreen", ideil_gui_in_poll);
  if (op == 2) { [w zoom:nil]; return; }
  if (op == 3) { [w toggleFullScreen:nil]; return; }
  int dw = (int)(short)(a & 0xffff), dh = (int)(short)((a >> 16) & 0xffff), n = (int)((a >> 32) & 0xffff), ms = (int)(a >> 48);
  NSRect f0 = w.frame; NSDate *t0 = NSDate.date;
  for (int i = 1; i <= n; i++) {  /* step i at t0 + (i - 1) x ms: a frame's own time is not added to the gap */
    CGFloat ww = f0.size.width + (CGFloat)dw * i / n, hh = f0.size.height + (CGFloat)dh * i / n;
    [w setFrame:NSMakeRect(f0.origin.x, NSMaxY(f0) - hh, ww, hh) display:YES];
    NSDate *due = [t0 dateByAddingTimeInterval:i * ms / 1000.0];
    while (due.timeIntervalSinceNow > 0) [NSRunLoop.currentRunLoop runMode:NSEventTrackingRunLoopMode beforeDate:due];
  }
}
/* Have run(op, a) called inside AppKit's dispatch: the local monitor (installed once), then the event. */
static void ask(long op, long a) {
  static int hooked = 0;
  if (!hooked) { hooked = 1; ideil_gui_on_main(^{
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskApplicationDefined handler:^NSEvent *(NSEvent *e) {
      if (e.subtype != SUB) return e;
      run(e); return nil; }]; }); }
  [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0
    timestamp:0 windowNumber:0 context:nil subtype:SUB data1:op data2:a] atStart:NO];
}
/* One line of the inject file; 0 when it is not one of these (a tap). Not on the main thread. */
int ideil_gui_inject_more(const char *line) {
  if (!strncmp(line, "blur", 4) || !strncmp(line, "unblur", 6)) { ideil_gui_inject_blur(line[0] == 'b'); return 1; }
  if (!strncmp(line, "zoomq", 5)) { dispatch_async(dispatch_get_main_queue(), ^{ [win() zoom:nil]; }); return 1; }
  if (!strncmp(line, "close", 5)) { dispatch_async(dispatch_get_main_queue(), ^{ [win() performClose:nil]; }); return 1; }
  if (!strncmp(line, "zoom", 4)) { ask(2, 0); return 1; }
  if (!strncmp(line, "fullscreen", 10)) { ask(3, 0); return 1; }
  int dw, dh, n, ms; double x, y, dx, dy;
  if (sscanf(line, "key %d", &n) == 1) { ideil_gui_inject_key(n); return 1; }
  if (sscanf(line, "anim %d %d %d %d", &dw, &dh, &n, &ms) == 4) {
    ask(1, (long)(dw & 0xffff) | (long)(dh & 0xffff) << 16 | (long)(n & 0xffff) << 32 | (long)(ms & 0x7fff) << 48);
    return 1;
  }
  if (sscanf(line, "drag %lf %lf %lf %lf %d %d", &x, &y, &dx, &dy, &n, &ms) != 6) return 0;
  __block NSPoint s0; NSWindow *w = win();
  ideil_gui_on_main(^{ NSView *v = w.contentView;
    NSPoint p = [v convertPoint:NSMakePoint(x, v.isFlipped ? y : v.bounds.size.height - y) toView:nil];
    s0 = [w convertPointToScreen:p]; });
  fprintf(stderr, "inject drag from %.0f %.0f (screen %.0f %.0f)\n", x, y, s0.x, s0.y);
  post(NSEventTypeLeftMouseDown, w, s0);
  for (int i = 1; i <= n && i <= 500; i++) {
    usleep((useconds_t)ms * 1000);
    post(NSEventTypeLeftMouseDragged, w, NSMakePoint(s0.x + dx * i / n, s0.y - dy * i / n));
  }
  usleep((useconds_t)ms * 1000);
  post(NSEventTypeLeftMouseUp, w, NSMakePoint(s0.x + dx, s0.y - dy));
  return 1;
}
/* The size probe (main thread, in the window's point coordinates; see the header). */
void ideil_gui_live_mark(void) {
  static int on = -1;
  if (on < 0) { const char *e = getenv("IDEIL_GUI_LIVE_MARK"); on = e && e[0] == '1'; }
  if (!on) return;
  uint32_t wh = 0xFFFFFFFFu, bk = 0x000000FFu; int pw, ph; ideil_r_window_points(&pw, &ph);
  int y = ph - 8, bits[31];
  bits[0] = 1; bits[1] = 0; bits[30] = 1;
  for (int i = 0; i < 14; i++) { bits[2 + i] = (g_w >> (13 - i)) & 1; bits[16 + i] = (g_h >> (13 - i)) & 1; }
  for (int i = 0; i < 31; i++) ideil_r_rect((IdeilRRect){16 + 2 * i, y, 2, 4}, bits[i] ? wh : bk);
}
#endif
