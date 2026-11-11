/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * A test hook: the scripted GUI's page queries. The `web` and `expect page` script steps
 * (IdeilGui/Script.lean, IdeilGui/WebTest.lean) run a query in tab `id`'s page and get the answer back
 * as the event "evalr\tid\ttag\tresult" (c/ideil_gui_webview.m's queue; IdeilGui.Probe keeps it). A query is
 * a JavaScript expression evaluated in the page (its value as a string: strings as is, the rest JSON), or one
 * of the native verbs that act on the view's window instead of the page:
 *   @win            "win=<main|ideil.webtab|…> visible=<0|1> hidden=<0|1> key=<0|1> title=<window title>"
 *   @find           the in-page find bar (c/ideil_gui_webfind.m) as Cmd-F on the focused page opens it
 *   @button:<title> performClick on the detached window's strip button titled so (◀ ▶ ⟳ Lean Dock)
 *   @close          the detached window's close button (performClose:)
 * Tabs and newlines in an answer become spaces; answers are cut at 2000 characters. No view: "(no view)".
 * Main thread. Objective-C (ARC): WKWebView and NSWindow are WebKit / AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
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
/* Run query `js` (an expression or a native verb, above) in tab i on the main thread; answered later. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_query(uint32_t i, b_lean_obj_arg tag, b_lean_obj_arg js, lean_obj_arg wo) {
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
