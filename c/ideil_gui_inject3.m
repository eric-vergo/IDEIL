/* IDEiL GUI in-process test input, part 3 (round 6 A4, QA8-308), linked only into ideil-gui.
 * Objective-C, ARC, under 100 lines; docs/PURITY.md, docs/decisions/WP6-A4-resize.md. Lines of
 * $IDEIL_GUI_INJECT (c/ideil_gui_inject.m) that are not taps; nothing leaves the process:
 * - `drag <x> <y> <dx> <dy> <steps> <ms>`: a left press at content point (x, y) (top-left origin;
 *   outside the content too, e.g. on the resize edge), `steps` drags `ms` apart to (x+dx, y+dy)
 *   (window-relative positions kept on the screen point), a release; posted to this app's queue.
 * - `anim <dw> <dh> <steps> <ms>`, `zoom`, `fullscreen`: run from inside AppKit's event dispatch
 *   (an application-defined event taken by a local monitor, i.e. inside raylib's poll, as AppKit's
 *   own resize loop is): the window grows by (dw, dh) points in `steps` setFrame:display: calls
 *   `ms` apart, its top-left fixed (the run loop turns in the tracking mode in between); zoom: the
 *   green button's animated zoom; fullscreen: enter / leave full screen.
 * - `blur` / `unblur`: c/ideil_gui_inject2.m.
 * And the size probe ideil_gui_live_mark (IDEIL_GUI_LIVE_MARK=1, drawn in ideil_gui_compose): at
 * the bottom left (16 points in, 4 points high) 2-point cells: white, black, then the canvas width
 * and height in pixels, 14 bits each from the most significant (white = 1), then white. A capture
 * whose decoded size is not its own pixel size shows a frame drawn for another size (stretched). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
void ideil_gui_inject_blur(int on);       /* c/ideil_gui_inject2.m */
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
void *GetWindowHandle(void);              /* raylib (no raylib.h here: it clashes with AppKit) */
typedef struct { unsigned char r, g, b, a; } RlColor;
void DrawRectangle(int x, int y, int w, int h, RlColor c); int GetScreenHeight(void);
extern int g_w, g_h;                      /* the canvas (c/ideil_gui_win.c) */
extern int ideil_gui_in_poll;             /* c/ideil_gui_live.m */
#define SUB 0x4134
static NSWindow *win(void) { return (__bridge NSWindow *)GetWindowHandle(); }
static void post(NSEventType t, NSWindow *w, NSPoint s) {  /* s: screen point */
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
  NSRect f0 = w.frame;
  for (int i = 1; i <= n; i++) {
    CGFloat ww = f0.size.width + (CGFloat)dw * i / n, hh = f0.size.height + (CGFloat)dh * i / n;
    [w setFrame:NSMakeRect(f0.origin.x, NSMaxY(f0) - hh, ww, hh) display:YES];
    [NSRunLoop.currentRunLoop runMode:NSEventTrackingRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:ms / 1000.0]];
  }
}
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
  if (!strncmp(line, "zoom", 4)) { ask(2, 0); return 1; }
  if (!strncmp(line, "fullscreen", 10)) { ask(3, 0); return 1; }
  int dw, dh, n, ms; double x, y, dx, dy;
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
  RlColor wh = {255, 255, 255, 255}, bk = {0, 0, 0, 255};
  int y = GetScreenHeight() - 8, bits[31];
  bits[0] = 1; bits[1] = 0; bits[30] = 1;
  for (int i = 0; i < 14; i++) { bits[2 + i] = (g_w >> (13 - i)) & 1; bits[16 + i] = (g_h >> (13 - i)) & 1; }
  for (int i = 0; i < 31; i++) DrawRectangle(16 + 2 * i, y, 2, 4, bits[i] ? wh : bk);
}
#endif
