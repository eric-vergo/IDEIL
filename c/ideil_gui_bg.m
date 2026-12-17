/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * A test hook, the background instance (docs/design/testing.md): with
 * IDEIL_GUI_BACKGROUND=1 (the scripted launchers set it) the app never becomes the active or frontmost
 * application and none of its windows is ever on a screen, so scripted runs can go side by side and next
 * to another real-input run without taking its focus, its keys or its window's place. At load:
 * NSApplication's and NSRunningApplication's activation methods do nothing, AppKit's own activation
 * requests (the launch's, a window ordered in) are dropped before they reach the window server, so the
 * app never asks to be in front (each drop is counted), the activation policy is
 * always Prohibited (no Dock tile, no menu bar; an Accessory app launched from a terminal of the frontmost
 * app is made frontmost by the system for a moment, and the user's keys and the input methods then reach
 * it), every window is made transparent and click-through and
 * is parked far off-screen before it is ordered in (and again on each update; AppKit's constraint to a
 * screen is off), the general pasteboard is a private one (another run's copy, or the user's, is never
 * read or overwritten), and App Nap is held off
 * (an inactive app with no visible window would be throttled). IDEIL_GUI_BACKGROUND=watch is
 * the same instance shown on the user's display (scripts/watch.sh): the windows go to c/ideil_gui_watch.m
 * instead of being parked, and AppKit's constraint to a screen stays. Without the variable nothing changes.
 * Objective-C (ARC): AppKit and the Objective-C runtime's method replacement. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <objc/runtime.h>
#include <lean/lean.h>
#include <string.h>
static int g_bg = -1, g_watch = 0;
/* 1 when IDEIL_GUI_BACKGROUND is 1 or `watch` (read once; `watch` also sets g_watch). */
int ideil_gui_background(void) {
  if (g_bg < 0) {
    const char *e = getenv("IDEIL_GUI_BACKGROUND");
    g_watch = e && !strcmp(e, "watch"); g_bg = e && (!strcmp(e, "1") || g_watch);
  }
  return g_bg;
}
void ideil_gui_watch_show(NSWindow *w);  /* c/ideil_gui_watch.m: a watched instance's window */
/* The window transparent, click-through, and its frame moved to x, y < -20000 (no screen is there). */
static void park(NSWindow *w) {
  if (![w isKindOfClass:NSWindow.class]) return;
  if (g_watch) { ideil_gui_watch_show(w); return; }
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
/* -[NSApplication setActivationPolicy:]: always Prohibited, Accessory when watched (the app asks for
 * Regular). */
static BOOL policy(id self, SEL c, NSApplicationActivationPolicy p) {
  NSApplicationActivationPolicy q = g_watch ? NSApplicationActivationPolicyAccessory
    : NSApplicationActivationPolicyProhibited;
  return g_policy(self, c, q);
}
/* -[NSWindow constrainFrameRect:toScreen:]: unchanged (AppKit would pull a parked window back onto a screen). */
static NSRect keep(id self, SEL c, NSRect r, NSScreen *s) { return r; }
/* noArg, noBool, noOpts, noFrom: the activation methods, doing nothing (-[NSApplication activate] and
 * activateIgnoringOtherApps:, -[NSRunningApplication activateWithOptions:] and activateFromApplication:options:). */
static void noArg(id self, SEL c) {}
static void noBool(id self, SEL c, BOOL b) {}
static BOOL noOpts(id self, SEL c, NSUInteger o) { return NO; }
static BOOL noFrom(id self, SEL c, id a, NSUInteger o) { return NO; }
static uint32_t g_drops;  /* AppKit's own front requests (at launch, a window ordered in), dropped and counted: */
static BOOL noAsk(id self, SEL c, id info) { g_drops++; return NO; }  /* -[NSApplication _activateWithInfo:] */
static void noAskBare(id self, SEL c) { g_drops++; }  /* -[NSApplication _activateUnconditionally], no argument */
/* From Lean (ideil-native-test's `frontAsks`): the drops so far. Main thread. */
LEAN_EXPORT lean_obj_res ideil_gui_bg_drops(void) { return lean_io_result_mk_ok(lean_box_uint32(g_drops)); }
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
  swap(app, NSSelectorFromString(@"_activateWithInfo:"), (IMP)noAsk);
  swap(app, NSSelectorFromString(@"_activateUnconditionally"), (IMP)noAskBare);
  g_policy = (BOOL (*)(id, SEL, NSApplicationActivationPolicy))swap(app, @selector(setActivationPolicy:), (IMP)policy);
  if (!g_watch) swap(NSWindow.class, @selector(constrainFrameRect:toScreen:), (IMP)keep);
  Method pb = class_getClassMethod(NSPasteboard.class, @selector(generalPasteboard)); if (pb) method_setImplementation(pb, (IMP)board);
  g_order = (void (*)(id, SEL, NSWindowOrderingMode, NSInteger))swap(NSWindow.class, @selector(orderWindow:relativeTo:), (IMP)order);
  g_observer = [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidUpdateNotification object:nil
    queue:nil usingBlock:^(NSNotification *n) { park(n.object); }];
  g_activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep |
    NSActivityLatencyCritical reason:@"IDEiL scripted test run (IDEIL_GUI_BACKGROUND=1)"];
  fprintf(stderr, g_watch ? "ideil-gui: watched instance (IDEIL_GUI_BACKGROUND=watch): never active, windows shown\n"
    : "ideil-gui: background instance (IDEIL_GUI_BACKGROUND=1): never active, windows off-screen\n");
}
#endif
