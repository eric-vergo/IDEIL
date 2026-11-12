/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * A test hook, the background instance (round 6 X3, docs/decisions/WP6-X3-parallel-tests.md): with
 * IDEIL_GUI_BACKGROUND=1 (the scripted launchers set it) the app never becomes the active or frontmost
 * application and none of its windows is ever on a screen, so scripted runs can go side by side and next
 * to another agent's real-input run without taking its focus, its keys or its window's place. At load:
 * NSApplication's and NSRunningApplication's activation methods do nothing, the activation policy is
 * always Accessory (no Dock tile, no menu bar), every window is made transparent and click-through and
 * is parked far off-screen before it is ordered in (and again on each update; AppKit's constraint to a
 * screen is off), the general pasteboard is a private one (another run's copy, or the user's, is never
 * read or overwritten), and App Nap is held off
 * (an inactive app with no visible window would be throttled). Without the variable nothing changes.
 * Objective-C (ARC): AppKit and the Objective-C runtime's method replacement. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <objc/runtime.h>
#include <string.h>
static int g_bg = -1;
/* 1 when IDEIL_GUI_BACKGROUND=1 (read once). */
int ideil_gui_background(void) {
  if (g_bg < 0) { const char *e = getenv("IDEIL_GUI_BACKGROUND"); g_bg = e && !strcmp(e, "1"); }
  return g_bg;
}
/* The window transparent, click-through, and its frame moved to x, y < -20000 (no screen is there). */
static void park(NSWindow *w) {
  if (![w isKindOfClass:NSWindow.class]) return;
  if (w.alphaValue != 0) w.alphaValue = 0;
  if (!w.ignoresMouseEvents) w.ignoresMouseEvents = YES;
  NSRect f = w.frame;
  if (f.origin.x > -20000 || f.origin.y > -20000)
    [w setFrameOrigin:NSMakePoint(-20000 - f.size.width, -20000 - f.size.height)];
}
static void (*g_order)(id, SEL, NSWindowOrderingMode, NSInteger);
/* -[NSWindow orderWindow:relativeTo:] (every orderFront / makeKeyAndOrderFront ends here): parked first. */
static void order(id self, SEL c, NSWindowOrderingMode m, NSInteger rel) {
  if (m != NSWindowOut) park(self);
  g_order(self, c, m, rel);
}
static BOOL (*g_policy)(id, SEL, NSApplicationActivationPolicy);
/* -[NSApplication setActivationPolicy:]: always Accessory (GLFW and the app ask for Regular). */
static BOOL policy(id self, SEL c, NSApplicationActivationPolicy p) {
  return g_policy(self, c, NSApplicationActivationPolicyAccessory);
}
/* -[NSWindow constrainFrameRect:toScreen:]: unchanged (AppKit would pull a parked window back onto a screen). */
static NSRect keep(id self, SEL c, NSRect r, NSScreen *s) { return r; }
/* noArg, noBool, noOpts, noFrom: the activation methods, doing nothing (-[NSApplication activate] and
 * activateIgnoringOtherApps:, -[NSRunningApplication activateWithOptions:] and activateFromApplication:options:). */
static void noArg(id self, SEL c) {}
static void noBool(id self, SEL c, BOOL b) {}
static BOOL noOpts(id self, SEL c, NSUInteger o) { return NO; }
static BOOL noFrom(id self, SEL c, id a, NSUInteger o) { return NO; }
static NSPasteboard *g_pb;
/* +[NSPasteboard generalPasteboard]: a private pasteboard of this process (copy / paste stay inside it). */
static id board(id self, SEL c) { if (!g_pb) g_pb = [NSPasteboard pasteboardWithUniqueName]; return g_pb; }
/* Replace the implementation of `s` in `k` (when the method exists); returns the old one. */
static IMP swap(Class k, SEL s, IMP f) { Method m = class_getInstanceMethod(k, s); return m ? method_setImplementation(m, f) : NULL; }
static id g_activity, g_observer;
/* At load (before main): the replacements, the update observer and the App Nap hold. */
__attribute__((constructor)) static void ideil_gui_bg_install(void) {
  if (!ideil_gui_background()) return;
  Class app = NSApplication.class, run = NSRunningApplication.class;
  swap(app, @selector(activate), (IMP)noArg);
  swap(app, NSSelectorFromString(@"activateIgnoringOtherApps:"), (IMP)noBool);
  swap(run, @selector(activateWithOptions:), (IMP)noOpts);
  swap(run, NSSelectorFromString(@"activateFromApplication:options:"), (IMP)noFrom);
  g_policy = (BOOL (*)(id, SEL, NSApplicationActivationPolicy))swap(app, @selector(setActivationPolicy:), (IMP)policy);
  swap(NSWindow.class, @selector(constrainFrameRect:toScreen:), (IMP)keep);
  Method pb = class_getClassMethod(NSPasteboard.class, @selector(generalPasteboard)); if (pb) method_setImplementation(pb, (IMP)board);
  g_order = (void (*)(id, SEL, NSWindowOrderingMode, NSInteger))swap(NSWindow.class, @selector(orderWindow:relativeTo:), (IMP)order);
  g_observer = [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidUpdateNotification object:nil
    queue:nil usingBlock:^(NSNotification *n) { park(n.object); }];
  g_activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep |
    NSActivityLatencyCritical reason:@"IDEiL scripted test run (IDEIL_GUI_BACKGROUND=1)"];
  fprintf(stderr, "ideil-gui: background instance (IDEIL_GUI_BACKGROUND=1): never active, windows off-screen\n");
}
#endif
