/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The host view of each tab's WKWebView (c/ideil_gui_webview.m): it keeps the keys, clicks and scrolls the
 * page leaves from the editor's view (its next responder: letters would type into the editor), reports a click in
 * the page ("focus id", one time for each press that AppKit dispatches there), and with the page holding the keys sends Cmd-C/V/X/A/Z/Shift-Z to the page (Cmd-F:
 * the find bar), leaves Cmd-Q/H/M/, to the menu bar and queues the other Cmd/Ctrl/F-keys for IDEiL ("key id
 * <packed>": WebKit would keep them, the editor's view never sees them). Main thread. Objective-C (ARC): NSView
 * subclassing and the responder chain are AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdint.h>
/* A key the page left, packed as IdeilGui.Keys (ASCII = the key number of IdeilGui.Keys for printable keys; bit 24
 * Ctrl or Cmd, 25 Shift, 26 Alt, 27 Cmd), pushed as "key id <n>"; 0 when it is not one for IDEiL. */
static uint32_t packed(NSEvent *e) {
  NSString *c = e.charactersIgnoringModifiers.uppercaseString; if (!c.length) return 0;
  unichar u = [c characterAtIndex:0]; NSEventModifierFlags m = e.modifierFlags; uint32_t k = 0;
  static const unichar fk[] = {0xF700, 265, 0xF701, 264, 0xF702, 263, 0xF703, 262, 0xF72C, 266, 0xF72D, 267,
    0xF729, 268, 0xF72B, 269, 0xF728, 261, '\t', 258, '\r', 257, 0x1b, 256, 0x7f, 259, 0x19, 258};
  for (unsigned j = 0; j < sizeof fk / sizeof *fk; j += 2) if (fk[j] == u) k = fk[j + 1];
  if (u >= 0xF704 && u <= 0xF70F) k = 290 + (u - 0xF704);  /* F1..F12 */
  else if (!k && u > 0x20 && u < 0x7f) k = u;
  BOOL fn = k >= 290, mod = (m & (NSEventModifierFlagCommand | NSEventModifierFlagControl)) != 0;
  if (!k || !(mod || fn)) return 0;
  return k | (mod ? 1u << 24 : 0) | (m & NSEventModifierFlagShift ? 1u << 25 : 0) |
    (m & NSEventModifierFlagOption ? 1u << 26 : 0) | (m & NSEventModifierFlagCommand ? 1u << 27 : 0);
}
@interface IdeilWebHost : NSView @property long tab; @property (copy) NSArray *holes; @property (weak) NSEvent *seen; @end
@implementation IdeilWebHost
/* YES for the left press e at p (the superview's coordinates) in this window when the host was never asked about it:
 * AppKit asks at its dispatch, wherever it lands (a hole: nil), and again outside a click (cursor updates, layout). */
- (BOOL)press:(NSEvent *)e at:(NSPoint)p {
  if (e.type != NSEventTypeLeftMouseDown || e.window != self.window || e == self.seen) return NO;
  self.seen = e; NSPoint q = [self.superview convertPoint:e.locationInWindow fromView:nil];
  return fabs(q.x - p.x) <= 0.5 && fabs(q.y - p.y) <= 0.5;
}
/* Placed, shown or moved to a window: the press current then was dispatched before, so it is not the page's. */
- (void)setFrame:(NSRect)f { [self press:NSApp.currentEvent at:NSZeroPoint]; [super setFrame:f]; }
- (void)setHidden:(BOOL)h { [self press:NSApp.currentEvent at:NSZeroPoint]; [super setHidden:h]; }  /* shown or hidden */
- (void)viewDidMoveToWindow { [super viewDidMoveToWindow]; [self press:NSApp.currentEvent at:NSZeroPoint]; }  /* moved to a window */
- (void)forward:(NSEvent *)e { uint32_t k = packed(e);  /* only from the main window */
  if (k && ideil_gui_editor_view(self.window.contentView)) ideil_webview_push(@"key", self.tab, [NSString stringWithFormat:@"%u", k]); }
- (void)keyDown:(NSEvent *)e { [self forward:e]; }  /* WebKit passes on what the page did not take */
- (BOOL)performKeyEquivalent:(NSEvent *)e {  /* before WebKit, which keeps every Cmd key the page leaves */
  NSResponder *f = self.window.firstResponder; NSString *k = e.charactersIgnoringModifiers.lowercaseString;
  if (![f isKindOfClass:NSView.class] || ![(NSView *)f isDescendantOf:self] || [@[@"q", @"h", @"m", @","] containsObject:k]) return NO;
  if (ideil_webview_edit(e.charactersIgnoringModifiers, e.modifierFlags)) return YES;
  if (!ideil_gui_editor_view(self.window.contentView)) {  /* a detached / viewer window: Cmd-W closes it */
    if ([k isEqualToString:@"w"] && (e.modifierFlags & NSEventModifierFlagCommand)) { [self.window performClose:nil]; return YES; }
    return NO;
  }
  [self forward:e];  /* IDEiL's keys, as typed in the editor */
  return YES;
}
/* keyUp:, scrollWheel:, mouseDown:, rightMouseDown: what the page left is swallowed (not the editor's). */
- (void)keyUp:(NSEvent *)e {}
- (void)scrollWheel:(NSEvent *)e {}
- (void)mouseDown:(NSEvent *)e {}
- (void)rightMouseDown:(NSEvent *)e {}
- (NSView *)hitTest:(NSPoint)p {  /* a press in an overlay's hole goes to the editor's view */
  NSPoint q = [self convertPoint:p fromView:self.superview]; BOOL fresh = [self press:NSApp.currentEvent at:p];
  for (NSValue *r in self.holes) if (NSPointInRect(q, r.rectValue)) return nil;
  NSView *h = [super hitTest:p];
  /* a press that lands on the host itself (the page view's frame not covering it) goes to the page, not
   * to mouseDown {} above; the event says which view took it ("focus <id> host|page") */
  BOOL host = h == self && self.subviews.count > 0;
  if (host) { NSView *w = self.subviews.firstObject; w.frame = self.bounds; h = [w hitTest:q] ?: w; }
  if (h && fresh) ideil_webview_push(@"focus", self.tab, host ? @"host" : @"page");
  return h;
}
@end
static NSMutableDictionary<NSNumber *, IdeilWebHost *> *g_hosts;
NSView *ideil_webview_host(long i) {  /* main thread; made on first use */
  if (!g_hosts) g_hosts = [NSMutableDictionary dictionary];
  IdeilWebHost *o = g_hosts[@(i)];
  if (!o) { o = g_hosts[@(i)] = [IdeilWebHost new]; o.tab = i; }
  return o;
}
void ideil_webview_host_drop(long i) { [g_hosts[@(i)] removeFromSuperview]; [g_hosts removeObjectForKey:@(i)]; }  /* tab i's host removed and dropped */
/* YES when the key window's first responder is inside a WKWebView. */
BOOL ideil_webview_focused(void) {
  NSResponder *f = NSApp.keyWindow.firstResponder;
  if (![f isKindOfClass:NSView.class]) return NO;
  for (NSView *v = (NSView *)f; v; v = v.superview) if ([v isKindOfClass:WKWebView.class]) return YES;
  return NO;
}
/* The page's own edit keys (Cmd + key); YES when it is one (sent to the page). */
BOOL ideil_webview_edit(NSString *key, NSEventModifierFlags m) {
  if (!ideil_webview_focused() || !(m & NSEventModifierFlagCommand) || (m & (NSEventModifierFlagOption | NSEventModifierFlagControl))) return NO;
  BOOL sh = (m & NSEventModifierFlagShift) != 0;
  NSString *k = key.lowercaseString;
  if ([k isEqualToString:@"f"] && !sh) return ideil_webview_find();  /* the page's find bar */
  NSDictionary<NSString *, NSString *> *sel = sh ? @{@"z": @"redo:"}
    : @{@"c": @"copy:", @"v": @"paste:", @"x": @"cut:", @"a": @"selectAll:", @"z": @"undo:"};
  NSString *s = sel[k];
  if (s) [NSApp sendAction:NSSelectorFromString(s) to:nil from:nil];  /* the page's: never the editor's */
  return s != nil;
}
BOOL ideil_webview_key(NSMenuItem *it) { return ideil_webview_edit(it.keyEquivalent, it.keyEquivalentModifierMask); }  /* the edit keys for a menu item's -fire: */
#endif
