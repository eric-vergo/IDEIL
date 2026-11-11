/* IDEiL GUI in-process test input, part 2 (round 6 A3, QA8-303), linked only into ideil-gui.
 * Objective-C, ARC, under 100 lines; docs/PURITY.md, docs/decisions/WP6-A3-first-click.md.
 * `blur` (a line of $IDEIL_GUI_INJECT, c/ideil_gui_inject.m): a small titled window of this process,
 * at the bottom right of the screen, becomes the key window, so the main window is not key, as when
 * another app is in front; the next `tap` (which logs the main window's key state) shows whether
 * the first press on the window that is not key acts (GLFW's content view answers YES to
 * `acceptsFirstMouse:`, so AppKit passes the activating press on). `unblur` closes it. Nothing
 * leaves the process: no other app is activated, no event is posted to the system. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <stdio.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
void *GetWindowHandle(void);                /* raylib */
static NSWindow *g_other;
void ideil_gui_inject_blur(int on) {
  ideil_gui_on_main(^{
    NSWindow *m = (__bridge NSWindow *)GetWindowHandle();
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
#endif
