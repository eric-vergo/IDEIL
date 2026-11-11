/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * The pointer seen by AppKit, and in-process test input. With IDEIL_GUI_INJECT=<file> a thread follows the
 * file (lines appended by `scripts/mac-drive.sh itap`): `tap <x> <y> [ms] [n] [right]` posts n presses and
 * releases `ms` apart at content point (x, y) into this process's own event queue, the path the window
 * server's events take; nothing leaves the process. Other lines: c/ideil_gui_inject3.m. Objective-C (ARC):
 * NSEvent and NSApp are AppKit API, and GLFW exposes neither the dispatched event nor an injection hook. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
int ideil_gui_inject_more(const char *line);  /* c/ideil_gui_inject3.m */
/* The point of the mouse event AppKit is dispatching (GLFW's button callback runs inside it), content points
 * from the top-left; 0 for no mouse event. GLFW's own cursor follows motion events only. */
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
/* For c/ideil_gui_input.c, main thread: whether the window's frame changed since the last call;
 * _pointer_now: the pointer in content points from the top-left, 1 when inside the content. */
int ideil_gui_frame_changed(void) {
  static NSRect last; static int seen; NSWindow *w = IDEIL_NSWINDOW();
  if (!w) return 0;
  NSRect f = w.frame; int ch = seen && !NSEqualRects(f, last); last = f; seen = 1; return ch;
}
int ideil_gui_pointer_now(double *x, double *y) {
  NSWindow *w = IDEIL_NSWINDOW(); NSView *v = w.contentView;
  if (!v) return 0;
  NSPoint p = [v convertPoint:[w convertPointFromScreen:NSEvent.mouseLocation] fromView:nil];
  *x = p.x; *y = v.isFlipped ? p.y : v.bounds.size.height - p.y;
  return *x >= 0 && *y >= 0 && *x < v.bounds.size.width && *y < v.bounds.size.height;
}
/* Post one mouse event of type t at window point p into the app's queue. Called on the follower thread
 * (postEvent: may be called from any thread): a press on a control starts AppKit's tracking loop on the
 * main thread, which only the posted release ends. */
static void post1(NSEventType t, NSInteger win, NSPoint p) {
  NSEvent *e = [NSEvent mouseEventWithType:t location:p modifierFlags:0
    timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win context:nil eventNumber:0
    clickCount:1 pressure:(t == NSEventTypeLeftMouseUp || t == NSEventTypeRightMouseUp) ? 0 : 1];
  [NSApp postEvent:e atStart:NO];
}
/* On the main thread before a tap: the window's number and (x, y) as a window point; logs the tap. */
static int where(double x, double y, NSInteger *win, NSPoint *p) {
  __block int ok = 0;
  ideil_gui_on_main(^{
    NSWindow *w = IDEIL_NSWINDOW();
    if (!w) return;
    NSView *v = w.contentView;
    *p = [v convertPoint:NSMakePoint(x, v.isFlipped ? y : v.bounds.size.height - y) toView:nil];
    *win = w.windowNumber; ok = 1; fprintf(stderr, "inject tap %.0f %.0f key=%d\n", x, y, (int)w.isKeyWindow);
  });
  return ok; }
static void *follow(void *arg) {  /* the follower thread: new complete lines of the file, every 20 ms */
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
