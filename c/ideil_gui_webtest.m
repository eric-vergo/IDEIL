/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * A test hook: the scripted GUI's page queries. The `web` and `expect page` script steps
 * (IdeilGui/Script.lean, IdeilGui/WebTest.lean) run a query in tab `id`'s page and get the answer back
 * as the event "evalr\tid\ttag\tresult" (c/ideil_gui_webview.m's queue; IdeilGui.Probe keeps it). A query is
 * a JavaScript expression evaluated in the page (its value as a string: strings as is, the rest JSON), or one
 * of the native verbs that act on the view's window instead of the page:
 *   @win            "win=<main|ideil.webtab|…> visible=<0|1> hidden=<0|1> key=<0|1> title=<window title>"
 *   @find           the in-page find bar (c/ideil_gui_webfind.m) as Cmd-F on the focused page opens it
 *   @button:<title> performClick on the detached window's strip button titled so (◀ ▶ ⟳ Lean Dock); @close its close button
 *   @hit:out|in     an old left press made AppKit's current event (posted and taken, not dispatched): outside
 *                   the page's host view (out) or at its middle (in); then hitTest: on the host as AppKit calls it
 *                   outside a click: two calls at its middle (out), or one a point beside it and two at it (in)
 *   @hit:hole       an old press at the host's middle, in a hole there (an overlay of IDEiL's): hitTest: there
 *                   (nil), then the hole gone and hitTest: there again; "old press hole"
 *   @hit:under      an old press outside the host, then the host moved under it (as IDEiL places it) and
 *                   hitTest: at the press, then the host put back; "old press under"
 *   @hit:shown|window  an old press at the host's middle, the host hidden and shown (shown) or out of its window and
 *                   back (window), then hitTest: there; "old press shown|window"
 * Tabs and newlines in an answer become spaces; answers are cut at 2000 characters. No view: "(no view)". Main thread.
 * Objective-C (ARC): WKWebView and NSWindow are WebKit / AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
@interface NSView (IdeilWebHoles) @property (copy) NSArray *holes; @end  /* the host's holes (c/ideil_gui_webview3.m) */
/* Push the answer `r` to query `tag` of tab i as an evalr event (one line, at most 2000 characters). */
static void answer(long i, NSString *tag, NSString *r) {
  NSString *s = [[r ?: @"null" stringByReplacingOccurrencesOfString:@"\t" withString:@" "]
    stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
  if (s.length > 2000) s = [s substringToIndex:2000];
  ideil_webview_push(@"evalr", i, [NSString stringWithFormat:@"%@\t%@", tag, s]);
}
/* The first button titled `title` under v (depth first), or nil. */
static NSButton *buttonIn(NSView *v, NSString *title) {
  for (NSView *s in v.subviews) {
    if ([s isKindOfClass:NSButton.class] && [((NSButton *)s).title isEqualToString:title]) return (NSButton *)s;
    NSButton *b = buttonIn(s, title); if (b) return b;
  }
  return nil;
}
/* The @win answer: which window holds the view, and its visible / hidden / key state and title. */
static NSString *winInfo(WKWebView *v) {
  NSWindow *w = v.window;
  NSString *kind = !w ? @"none" : w == ideil_webview_main() ? @"main" : (w.identifier ?: @"other");
  BOOL hidden = v.hiddenOrHasHiddenAncestor;
  return [NSString stringWithFormat:@"win=%@ visible=%d hidden=%d key=%d title=%@", kind, w.isVisible ? 1 : 0,
    hidden ? 1 : 0, w.isKeyWindow ? 1 : 0, w.title ?: @""];
}
/* @hit (above) on a tab's host view h, with how = out, in, hole, under, shown or window: the press, the calls; its answer. */
static NSString *oldPress(NSView *h, NSString *how) {
  if (!h.window) return @"(no host)"; BOOL under = [how isEqualToString:@"under"], in = !under && ![how isEqualToString:@"out"];
  NSRect f = h.frame; NSPoint m = NSMakePoint(NSMidX(f), NSMidY(f));
  NSPoint p = in ? m : NSMakePoint(NSMinX(f) > 2 ? NSMinX(f) - 2 : NSMaxX(f) + 2, NSMidY(f));
  [NSApp postEvent:[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:[h.superview convertPoint:p
    toView:nil] modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:h.window.windowNumber
    context:nil eventNumber:0 clickCount:1 pressure:1] atStart:YES];
  [NSApp nextEventMatchingMask:NSEventMaskLeftMouseDown untilDate:NSDate.distantPast inMode:NSDefaultRunLoopMode dequeue:YES];
  if ([how isEqualToString:@"hole"]) {  /* a hole of 8 points around the middle, in the host's coordinates */
    NSArray *holes = h.holes; NSPoint c = [h convertPoint:m fromView:h.superview];
    h.holes = @[[NSValue valueWithRect:NSMakeRect(c.x - 4, c.y - 4, 8, 8)]];
    [h hitTest:m]; h.holes = holes; [h hitTest:m];
  } else if (under) { h.frame = NSOffsetRect(f, p.x - m.x, 0); [h hitTest:p]; h.frame = f; }
  else if ([how isEqualToString:@"shown"]) { h.hidden = YES; h.hidden = NO; [h hitTest:m]; }  /* hidden, shown again */
  else if ([how isEqualToString:@"window"]) {  /* put back in its place among its siblings */
    NSView *s = h.superview; NSArray *v = s.subviews; NSUInteger k = [v indexOfObject:h]; NSView *a = k + 1 < v.count ? v[k + 1] : nil;
    [h removeFromSuperview]; [s addSubview:h positioned:(a ? NSWindowBelow : NSWindowAbove) relativeTo:a]; [h hitTest:m]; }
  else for (int k = 0; k < (in ? 3 : 2); k++) [h hitTest:in && !k ? NSMakePoint(m.x + 1, m.y) : m];  /* in: one beside first */
  return [@"old press " stringByAppendingString:how];
}
/* Run query `js` (an expression or a native verb, above) in tab i on the main thread; answered later. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_query(uint32_t i, b_lean_obj_arg tag, b_lean_obj_arg js) {
  NSString *t = @(lean_string_cstr(tag)), *q = @(lean_string_cstr(js));
  ideil_gui_on_main(^{ @autoreleasepool {
    WKWebView *v = ideil_webview_get(i);
    if (!v) { answer(i, t, @"(no view)"); return; }
    if ([q isEqualToString:@"@win"]) { answer(i, t, winInfo(v)); return; }
    if ([q isEqualToString:@"@find"]) { ideil_webview_find_on(v); answer(i, t, @"find"); return; }
    if ([q isEqualToString:@"@close"]) {
      if (v.window && v.window != ideil_webview_main()) { [v.window performClose:nil]; answer(i, t, @"closed"); }
      else answer(i, t, @"(not detached)");
      return;
    }
    if ([q hasPrefix:@"@hit:"]) { answer(i, t, oldPress(ideil_webview_host(i), [q substringFromIndex:5])); return; }
    if ([q hasPrefix:@"@button:"]) {
      NSButton *b = v.window ? buttonIn(v.window.contentView, [q substringFromIndex:8]) : nil;
      if (b) { [b performClick:nil]; answer(i, t, @"pressed"); } else answer(i, t, @"(no button)");
      return;
    }
    [v evaluateJavaScript:q completionHandler:^(id r, NSError *e) {
      if (e) { answer(i, t, [@"error: " stringByAppendingString:e.localizedDescription]); return; }
      if ([r isKindOfClass:NSString.class]) { answer(i, t, r); return; }
      if (!r || r == NSNull.null) { answer(i, t, @"null"); return; }
      NSData *d = [NSJSONSerialization isValidJSONObject:r] ? [NSJSONSerialization dataWithJSONObject:r options:0 error:nil] : nil;
      answer(i, t, d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : [r description]);
    }];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
