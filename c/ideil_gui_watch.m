/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test hook, the watched instance (round 6 W1, docs/decisions/WP6-W1-watch-mode.md): with
 * IDEIL_GUI_BACKGROUND=watch (the launchers set it when scripts/watch.sh shows one suite on the owner's
 * display) c/ideil_gui_bg.m keeps everything of the background instance (never active, never key, no Dock
 * tile or menu bar, a private pasteboard, no App Nap) except the parking: it hands each window here instead.
 * A window is shown where AppKit puts it, click-through (the owner's pointer never reaches the test), and
 * raised once above the other apps' windows without taking the focus (not with IDEIL_WATCH_NORAISE=1: the
 * owner brought another app to the front). The editor window gets the one-line IDEIL_WATCH_CAPTION in a
 * small click-through panel attached below it (over its status bar when the screen has no room below).
 * Without the variable nothing here runs. Objective-C (ARC): AppKit windows and panels. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdlib.h>
#include <string.h>
static NSHashTable *g_seen;  /* the windows already shown once (weak references) */
static NSPanel *g_cap;       /* the caption panel (one per process) */
/* The caption panel for the editor window w: below its bottom-left corner, or over its status bar. */
static void caption(NSWindow *w) {
  const char *t = getenv("IDEIL_WATCH_CAPTION");
  if (g_cap || !t || !*t || ![NSStringFromClass(w.contentView.class) hasPrefix:@"GLFW"]) return;
  NSTextField *l = [NSTextField labelWithString:[NSString stringWithUTF8String:t]];
  l.font = [NSFont systemFontOfSize:11]; l.textColor = NSColor.whiteColor; [l sizeToFit];
  NSSize s = NSMakeSize(ceil(l.frame.size.width) + 16, 20);
  g_cap = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, s.width, s.height)
    styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
  [g_seen addObject:g_cap];
  g_cap.opaque = NO; g_cap.hasShadow = NO; g_cap.ignoresMouseEvents = YES; g_cap.releasedWhenClosed = NO;
  g_cap.backgroundColor = [NSColor colorWithCalibratedWhite:0.12 alpha:0.88];
  [l setFrameOrigin:NSMakePoint(8, (s.height - l.frame.size.height) / 2)];
  [g_cap.contentView addSubview:l];
  NSRect f = w.frame, v = (w.screen ?: NSScreen.mainScreen).visibleFrame;
  NSPoint o = NSMakePoint(f.origin.x, f.origin.y - s.height - 2);
  if (o.y < v.origin.y) o = NSMakePoint(NSMaxX(f) - s.width - 12, f.origin.y + 2);
  [g_cap setFrameOrigin:o];
  [w addChildWindow:g_cap ordered:NSWindowAbove];
}
/* c/ideil_gui_bg.m calls this for every window it would park (before each ordering in and on each update):
 * click-through always; the first time, after the ordering, raised once (normal windows only) and captioned. */
void ideil_gui_watch_show(NSWindow *w) {
  if (!w.ignoresMouseEvents) w.ignoresMouseEvents = YES;
  if (!g_seen) g_seen = [NSHashTable weakObjectsHashTable];
  if ([g_seen containsObject:w]) return;
  [g_seen addObject:w];
  __weak NSWindow *ww = w;
  dispatch_async(dispatch_get_main_queue(), ^{
    NSWindow *x = ww;
    if (!x || !x.visible) { if (x) [g_seen removeObject:x]; return; }
    const char *nr = getenv("IDEIL_WATCH_NORAISE");
    if (!(nr && !strcmp(nr, "1")) && x.level == NSNormalWindowLevel && ![x isKindOfClass:NSPanel.class])
      [x orderFrontRegardless];
    caption(x);
  });
}
#endif
