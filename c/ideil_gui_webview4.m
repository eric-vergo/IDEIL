/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * Web tabs: the website data store, the failed-load page, raising the editor window and the keys after an
 * overlay, and the holes in a docked page where IDEiL's pixel overlays are (so a toast, menu, quick pick or
 * dialog is never hidden by a page). Main thread. Objective-C (ARC): WebKit, AppKit and Core Animation. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#import <QuartzCore/QuartzCore.h>
#include <stdlib.h>
#include <lean/lean.h>
/* Every web view's data store: non-persistent in an isolated run (IDEIL_CONFIG or IDEIL_HOME set, as tests and
 * QA do: the settings directory moved, Ideil/Project/ConfigDir.lean), so nothing lands in ~/Library/WebKit or
 * ~/Library/Caches (WebKit has no public API for a store in a chosen directory on macOS); WebKit's default
 * persistent store otherwise. */
WKWebsiteDataStore *ideil_webview_store(void) {
  static WKWebsiteDataStore *s;
  if (!s) { const char *c = getenv("IDEIL_CONFIG"), *h = getenv("IDEIL_HOME");
    s = ((c && *c) || (h && *h)) ? [WKWebsiteDataStore nonPersistentDataStore] : [WKWebsiteDataStore defaultDataStore]; }
  return s; }
static NSString *esc(NSString *t) {  /* t escaped for HTML text */
  return [[[t stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
    stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"] stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"]; }
/* A page that cannot load: "fail id <url>\t<reason>" for Lean (which keeps the URL; ⟳ retries) and an error
 * page in the view. */
void ideil_webview_failed(WKWebView *v, long i, NSError *e) {
  NSString *u = [e.userInfo[NSURLErrorFailingURLErrorKey] absoluteString] ?: @"";  /* the NSURL key only */
  NSString *why = e.localizedDescription ?: @"unknown error";
  ideil_webview_push(@"fail", i, [NSString stringWithFormat:@"%@\t%@", u, why]);
  NSString *h = [NSString stringWithFormat:@"<!doctype html><meta charset=utf-8><title>Cannot load page</title>"
    "<style>body{font:15px -apple-system,sans-serif;margin:3em;color:#444}code{word-break:break-all}"
    "@media(prefers-color-scheme:dark){body{background:#1e1e1e;color:#ccc}}</style>"
    "<h2>Cannot load this page</h2><p><code>%@</code></p><p>%@</p><p>Press &#x27F3; in the toolbar to try again.</p>",
    esc(u), esc(why)];
  [v loadHTMLString:h baseURL:nil]; }
static __weak NSView *g_refocus;  /* the docked page view that had the keys when an overlay took them */
/* The editor window to the front with its view first responder (a jump from a detached page, an overlay);
 * remembers the page that had the keys for ideil_webview_refocus. */
void ideil_webview_raise_main(void) {
  NSWindow *m = ideil_webview_main(); if (!m) return; NSResponder *f = m.firstResponder;
  g_refocus = nil;
  if ([f isKindOfClass:NSView.class]) for (NSView *v = (NSView *)f; v; v = v.superview) if ([v isKindOfClass:WKWebView.class]) { g_refocus = v; break; }
  [NSApp activateIgnoringOtherApps:YES]; [m makeKeyAndOrderFront:nil]; [m makeFirstResponder:m.contentView]; }
void ideil_webview_refocus(void) {  /* the overlay closed: that page gets the keys back (when still shown) */
  NSView *v = g_refocus; g_refocus = nil;
  if (v && v.window == ideil_webview_main() && !v.hiddenOrHasHiddenAncestor) [v.window makeFirstResponder:v]; }
/* Tab i's host gets a CAShapeLayer mask (even-odd) with rounded holes at the rects `a` (x y w h, window points
 * from the top-left), and those rects for its hitTest; `modal`: the keys back to the editor; none: no mask. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_holes(uint32_t i, b_lean_obj_arg a, uint32_t modal) {
  size_t n = lean_array_size(a) / 4; NSMutableArray *rs = [NSMutableArray array];
  for (size_t k = 0; k < n; k++) { double v[4]; for (int j = 0; j < 4; j++) v[j] = (double)lean_unbox(lean_array_get_core(a, 4 * k + j));
    [rs addObject:[NSValue valueWithRect:NSMakeRect(v[0], v[1], v[2], v[3])]]; }
  ideil_gui_on_main(^{ NSView *o = ideil_webview_host(i), *cv = o.superview; if (!o) return;
    o.wantsLayer = YES; NSWindow *w = o.window; NSResponder *f = w.firstResponder;  /* modal: the keys to the editor's view */
    if (modal && [f isKindOfClass:NSView.class] && [(NSView *)f isDescendantOf:o]) [w makeFirstResponder:w.contentView];
    if (rs.count == 0 || !cv || o.window != ideil_webview_main()) { o.layer.mask = nil; [o setValue:@[] forKey:@"holes"]; return; }
    CGMutablePathRef p = CGPathCreateMutable(); CGPathAddRect(p, NULL, o.bounds); NSMutableArray *hs = [NSMutableArray array];
    for (NSValue *r in rs) { NSRect q = r.rectValue;
      if (!cv.isFlipped) q.origin.y = cv.bounds.size.height - q.origin.y - q.size.height;
      q = [o convertRect:q fromView:cv]; CGPathAddRoundedRect(p, NULL, q, 8, 8);  /* the boxes' r8 */ [hs addObject:[NSValue valueWithRect:q]]; }
    [o setValue:hs forKey:@"holes"];  /* IdeilWebHost's hitTest: presses there reach the editor's view */
    CAShapeLayer *m = [CAShapeLayer layer]; m.frame = o.bounds; m.path = p; m.fillRule = kCAFillRuleEvenOdd;
    CGPathRelease(p); o.layer.mask = m; });
  return lean_io_result_mk_ok(lean_box(0)); }
#endif
