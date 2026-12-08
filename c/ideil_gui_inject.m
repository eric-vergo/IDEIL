/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * In-process test input (the test build only). With IDEIL_GUI_INJECT=<file> a thread follows the
 * file (lines appended by `scripts/mac-drive.sh itap`): `tap <x> <y> [ms] [n] [right]` posts n presses and
 * releases `ms` apart at content point (x, y) into this process's own event queue, the path the window
 * server's events take; nothing leaves the process. `menupick <menu> <item>`: Command-K pressed and dispatched
 * through AppKit (no release, so the press stays AppKit's current event; the main window made key first, as a hidden
 * instance's is not), then the item chosen as the mouse or VoiceOver chooses it (performActionForItemAtIndex:);
 * `menuact <menu> <item>` the same without the key press; `terminate` the app's terminate: (applicationShouldTerminate:).
 * Other lines: c/ideil_gui_inject3.m, c/ideil_gui_inject2.m. Objective-C (ARC): NSEvent and NSApp are AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
int ideil_gui_inject_more(const char *line); int ideil_gui_inject_text(const char *line);  /* inject3.m, inject2.m */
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
/* The `menupick`, `menuact` and `terminate` lines (see the header); 0 when the line is not one. */
static int menupick(const char *line) {
  char m[64], t[200];
  if (strncmp(line, "terminate", 9) == 0) { ideil_gui_on_main(^{ [NSApp terminate:nil]; }); return 1; }
  int key = sscanf(line, "menupick %63s %199[^\n]", m, t) == 2;
  if (!key && sscanf(line, "menuact %63s %199[^\n]", m, t) != 2) return 0;
  NSString *ms = @(m), *ts = @(t);
  ideil_gui_on_main(^{
    NSWindow *w = IDEIL_NSWINDOW(); if (!w) return;
    if (!w.isKeyWindow) [w makeKeyWindow];
    if (key) [NSApp postEvent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:NSEventModifierFlagCommand
      timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil characters:@"k"
      charactersIgnoringModifiers:@"k" isARepeat:NO keyCode:40] atStart:YES];
    if (key) [NSApp sendEvent:[NSApp nextEventMatchingMask:NSEventMaskKeyDown untilDate:NSDate.distantPast inMode:NSDefaultRunLoopMode dequeue:YES]];
    NSMenu *u = nil; for (NSMenuItem *it in NSApp.mainMenu.itemArray) if ([it.submenu.title isEqualToString:ms]) u = it.submenu;
    NSInteger i = u ? [u indexOfItemWithTitle:ts] : -1;
    fprintf(stderr, "inject menupick %s / %s: item %ld, current event %lu\n", ms.UTF8String, ts.UTF8String, (long)i,
      (unsigned long)NSApp.currentEvent.type);
    if (i >= 0) [u performActionForItemAtIndex:i];
  });
  return 1;
}
static void *follow(void *arg) {  /* the follower thread: new complete lines of the file, every 20 ms */
  const char *path = arg; long off = 0; char line[256];
  for (;;) {
    FILE *f = fopen(path, "r");
    if (f) {
      fseek(f, off, SEEK_SET);
      while (fgets(line, sizeof line, f)) {
        if (!strchr(line, '\n')) break;  /* a line still being written */
        off = ftell(f);
        if (ideil_gui_inject_more(line) || ideil_gui_inject_text(line) || menupick(line)) continue;  /* inject3.m, inject2.m */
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
/* After the window opened: start following $IDEIL_GUI_INJECT (no-op without it). */
void ideil_gui_inject_start(void) {
  const char *p = getenv("IDEIL_GUI_INJECT");
  if (!p || !p[0]) return;
  pthread_t t; pthread_create(&t, NULL, follow, strdup(p)); pthread_detach(t);
}
#endif
