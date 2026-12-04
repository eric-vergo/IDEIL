/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test hook of IDEIL_GUI_INJECT (c/ideil_gui_inject.m): `blur` makes a small titled window of this process,
 * at the bottom right of the screen, the key window, so the main window is not key, as when another app is
 * in front; the next `tap` then shows whether the first press on a window that is not key acts. `unblur`
 * closes it. `key <macOS key code>`: the main window made key, then a press and a release of that key posted to it,
 * as the window server delivers a key (the native view's key path and its key map). Nothing leaves the process. Objective-C (ARC): AppKit windows have no C or Lean API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdio.h>
static NSWindow *g_other;
/* on 1: the other window key (made once); on 0: closed, the main window key again; logs the key state. */
void ideil_gui_inject_blur(int on) {
  ideil_gui_on_main(^{
    NSWindow *m = IDEIL_NSWINDOW();
    if (on && !g_other) {
      NSRect v = (m.screen ?: NSScreen.mainScreen).visibleFrame;
      g_other = [[NSWindow alloc] initWithContentRect:NSMakeRect(NSMaxX(v) - 200, NSMinY(v) + 20, 180, 40)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
      g_other.title = @"IDEiL test: another window";
      g_other.releasedWhenClosed = NO;
    }
    if (on) [g_other makeKeyAndOrderFront:nil];
    else if (g_other) { [g_other orderOut:nil]; g_other = nil; [m makeKeyAndOrderFront:nil]; }
    fprintf(stderr, "inject blur %d: main key=%d\n", on, m ? (int)m.isKeyWindow : -1);
  });
}
void ideil_gui_inject_key(int code) {  /* a press and a release of key `code`, into the app's queue */
  ideil_gui_on_main(^{
    NSWindow *m = IDEIL_NSWINDOW();
    if (!m.isKeyWindow) [m makeKeyWindow];  /* a hidden instance's window is not key until made so */
    for (int up = 0; up < 2 && m; up++)
      [NSApp postEvent:[NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:m.windowNumber context:nil characters:@""
        charactersIgnoringModifiers:@"" isARepeat:NO keyCode:(unsigned short)code] atStart:NO];
    fprintf(stderr, "inject key %d key=%d\n", code, m ? (int)m.isKeyWindow : -1);
  });
}
#endif
