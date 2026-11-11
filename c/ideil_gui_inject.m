/* IDEiL GUI in-process test input (round 5 F-3: QA8-302, docs/decisions/WP5-F3-shutdown-incident.md),
 * linked only into ideil-gui. Objective-C, ARC. Under 100 lines; see docs/PURITY.md.
 * - ideil_gui_event_point: the point of the mouse event AppKit is dispatching (GLFW's button
 *   callback runs inside it), in content points from the top-left; GLFW's own cursor follows
 *   motion events only, so a press with no motion before it (a tap) had a stale point.
 * - With IDEIL_GUI_INJECT=<file>, a thread follows that file (lines appended by
 *   `scripts/mac-drive.sh itap`): `tap <x> <y> <ms> [n] [right]` = n presses and releases `ms`
 *   apart at content point (x, y) of the main window. The NSEvents go into this process's own
 *   queue ([NSApp postEvent:atStart:]), the path the window server's events take (AppKit, GLFW's
 *   view, c/ideil_gui_mbtn.c), but nothing leaves the process. Each tap logs `inject tap x y key=<0|1>`
 *   (the main window is key). Other lines (round 6: `blur`, `drag`, `anim`, ...): c/ideil_gui_inject3.m. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
int ideil_gui_inject_more(const char *line);  /* c/ideil_gui_inject3.m (A4; blur: _inject2.m) */
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
void *GetWindowHandle(void);                /* raylib */
int ideil_gui_event_point(double *x, double *y) {
  NSEvent *e = NSApp.currentEvent;
  if (!e || !e.window) return 0;
  switch (e.type) {
    case NSEventTypeLeftMouseDown: case NSEventTypeLeftMouseUp: case NSEventTypeRightMouseDown:
    case NSEventTypeRightMouseUp: case NSEventTypeOtherMouseDown: case NSEventTypeOtherMouseUp: break;
    default: return 0;
  }
  NSView *v = e.window.contentView;
  NSPoint p = [v convertPoint:e.locationInWindow fromView:nil];
  *x = p.x; *y = v.isFlipped ? p.y : v.bounds.size.height - p.y;
  return 1; }
/* round 5 R (V-4): c/ideil_gui_input.c, on the main thread (inside its MAIN) */
int ideil_gui_frame_changed(void) {
  static NSRect last; static int seen; NSWindow *w = (__bridge NSWindow *)GetWindowHandle();
  if (!w) return 0;
  NSRect f = w.frame; int ch = seen && !NSEqualRects(f, last); last = f; seen = 1; return ch;
}
int ideil_gui_pointer_now(double *x, double *y) {
  NSWindow *w = (__bridge NSWindow *)GetWindowHandle(); NSView *v = w.contentView;
  if (!v) return 0;
  NSPoint p = [v convertPoint:[w convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
  *x = p.x; *y = v.isFlipped ? p.y : v.bounds.size.height - p.y;
  return *x >= 0 && *y >= 0 && *x < v.bounds.size.width && *y < v.bounds.size.height;
}
/* the window's number and the event's window point, read on the main thread before a tap (the
 * posts below run on this thread: a press on a control starts AppKit's tracking loop on the main
 * thread, which only the posted release ends; postEvent: may be called from any thread) */
static void post1(NSEventType t, NSInteger win, NSPoint p) {
  NSEvent *e = [NSEvent mouseEventWithType:t location:p modifierFlags:0
    timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win context:nil eventNumber:0
    clickCount:1 pressure:(t == NSEventTypeLeftMouseUp || t == NSEventTypeRightMouseUp) ? 0 : 1];
  [NSApp postEvent:e atStart:NO];
}
static int where(double x, double y, NSInteger *win, NSPoint *p) {
  __block int ok = 0;
  ideil_gui_on_main(^{
    NSWindow *w = (__bridge NSWindow *)GetWindowHandle();
    if (!w) return;
    NSView *v = w.contentView;
    *p = [v convertPoint:NSMakePoint(x, v.isFlipped ? y : v.bounds.size.height - y) toView:nil];
    *win = w.windowNumber; ok = 1; fprintf(stderr, "inject tap %.0f %.0f key=%d\n", x, y, (int)w.isKeyWindow);
  });
  return ok; }
static void *follow(void *arg) {
  const char *path = arg; long off = 0; char line[256];
  for (;;) {
    FILE *f = fopen(path, "r");
    if (f) {
      fseek(f, off, SEEK_SET);
      while (fgets(line, sizeof line, f)) {
        if (!strchr(line, '\n')) break;  /* a line still being written */
        off = ftell(f);
        if (ideil_gui_inject_more(line)) continue;  /* blur, drag, anim, zoom, fullscreen (c/ideil_gui_inject3.m) */
        double x, y; int ms = 8, n = 1; char right[8] = "";
        if (sscanf(line, "tap %lf %lf %d %d %7s", &x, &y, &ms, &n, right) >= 2) {
          BOOL r = strcmp(right, "right") == 0; NSInteger win = 0; NSPoint p;
          for (int i = 1; i <= n && i <= 50 && where(x, y, &win, &p); i++) {
            post1(r ? NSEventTypeRightMouseDown : NSEventTypeLeftMouseDown, win, p);
            usleep((useconds_t)(ms > 0 ? ms : 0) * 1000);
            post1(r ? NSEventTypeRightMouseUp : NSEventTypeLeftMouseUp, win, p);
            usleep(700 * 1000);  /* apart: never a double click */
          }
        }
      }
      fclose(f);
    }
    usleep(20 * 1000);
  }
  return NULL;
}
/* After InitWindow: start following $IDEIL_GUI_INJECT (no-op without it). */
void ideil_gui_inject_start(void) {
  const char *p = getenv("IDEIL_GUI_INJECT");
  if (!p || !p[0]) return;
  pthread_t t; pthread_create(&t, NULL, follow, strdup(p)); pthread_detach(t);
}
#endif
