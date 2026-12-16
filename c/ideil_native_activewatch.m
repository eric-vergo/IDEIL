/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * The native test program's activation watch (ideil-native-test only): a background instance must never
 * become the active or the frontmost app (c/ideil_gui_bg.m). When it does, the keys that the user types in
 * another app come to the hidden window and its input method session, and key checks fail for a reason that
 * is not the view's. The first call starts two observers, of the app becoming active and of the workspace
 * making an app frontmost; each call gives the count of the times they saw this process come in front,
 * plus one when the app is active or frontmost now. Main thread (through ideil_gui_on_main). Nothing leaves
 * the process. Objective-C (ARC): NSApplication's and NSWorkspace's notifications are AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
#include <unistd.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
static uint32_t g_front;  /* the times an observer saw this process come in front */
static id g_app, g_ws;  /* the two observers (nil: not started) */
/* From Lean (the test program's `activations`): the count above; 0 while the process stays behind. */
LEAN_EXPORT lean_obj_res ideil_native_test_activations(void) {
  __block uint32_t n = 0;
  ideil_gui_on_main(^{
    pid_t me = getpid();
    if (!g_app) {
      g_app = [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidBecomeActiveNotification
        object:nil queue:nil usingBlock:^(NSNotification *x) { (void)x; g_front++; }];
      g_ws = [NSWorkspace.sharedWorkspace.notificationCenter
        addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:nil
        usingBlock:^(NSNotification *x) {
          NSRunningApplication *a = x.userInfo[NSWorkspaceApplicationKey];
          if (a.processIdentifier == me) g_front++;
        }];
    }
    n = g_front + (NSApp.isActive || NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == me);
  });
  return lean_io_result_mk_ok(lean_box_uint32(n));
}
#endif
