/* IDEiL web tabs, part 4 (round 5 F-12), ideil-gui only. Objective-C, ARC, under 100 lines; docs/PURITY.md.
 * ideil_webview_store (QA8-109): the website data store of every web view. An isolated run (IDEIL_CONFIG set:
 * `off` or a file, as the QA and test runs do) gets a non-persistent store, so nothing of it (localStorage,
 * cookies, the HTTP cache) lands in ~/Library/WebKit/<bundle id> or ~/Library/Caches/<bundle id>; WebKit has no
 * public API for a store in a chosen directory on macOS, so there is no store beside the config file. A normal
 * run keeps WebKit's default persistent store (a site's light/dark choice survives restarts).
 * ideil_webview_failed (QA8-107): a page that cannot load: "fail id <url>\t<reason>" and an error page in
 * the view (the URL stays in the tab: Lean keeps it; ⟳ loads it again).
 * ideil_webview_raise_main (QA8-104): the main window to the front (a jump from a detached page).
 * ideil_gui_webview_holes (round 5 V4): holes in a docked page's host view (a CAShapeLayer mask, even-odd)
 * where IDEiL's pixel overlays are (rects in window points from the top-left): the GL view under the page
 * shows through, so a toast, a menu, the quick pick or a dialog is never hidden by a page; a modal one also
 * takes the keyboard back from the page. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdlib.h>
#include <lean/lean.h>
NSView *ideil_webview_host(long i);
void ideil_gui_on_main(void (^b)(void));
void ideil_webview_push(NSString *kind, long i, NSString *arg);
NSWindow *ideil_webview_main(void);
WKWebsiteDataStore *ideil_webview_store(void) {
  static WKWebsiteDataStore *s;
  if (!s) { const char *c = getenv("IDEIL_CONFIG");
    s = (c && *c) ? [WKWebsiteDataStore nonPersistentDataStore] : [WKWebsiteDataStore defaultDataStore]; }
  return s; }
static NSString *esc(NSString *t) {
  return [[[t stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
    stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"] stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"]; }
void ideil_webview_failed(WKWebView *v, long i, NSError *e) {
  NSString *u = [e.userInfo[NSURLErrorFailingURLErrorKey] absoluteString] ?: @"";  /* F-3 (QA8-320): the NSURL key only */
  NSString *why = e.localizedDescription ?: @"unknown error";
  ideil_webview_push(@"fail", i, [NSString stringWithFormat:@"%@\t%@", u, why]);
  NSString *h = [NSString stringWithFormat:@"<!doctype html><meta charset=utf-8><title>Cannot load page</title>"
    "<style>body{font:15px -apple-system,sans-serif;margin:3em;color:#444}code{word-break:break-all}"
    "@media(prefers-color-scheme:dark){body{background:#1e1e1e;color:#ccc}}</style>"
    "<h2>Cannot load this page</h2><p><code>%@</code></p><p>%@</p><p>Press &#x27F3; in the toolbar to try again.</p>",
    esc(u), esc(why)];
  [v loadHTMLString:h baseURL:nil]; }
static __weak NSView *g_refocus;  /* QA9-102: the docked page view that had the keys when an overlay took them */
void ideil_webview_raise_main(void) {
  NSWindow *m = ideil_webview_main(); if (!m) return; NSResponder *f = m.firstResponder;
  g_refocus = nil;
  if ([f isKindOfClass:NSView.class]) for (NSView *v = (NSView *)f; v; v = v.superview) if ([v isKindOfClass:WKWebView.class]) { g_refocus = v; break; }
  [NSApp activateIgnoringOtherApps:YES]; [m makeKeyAndOrderFront:nil]; [m makeFirstResponder:m.contentView]; }
void ideil_webview_refocus(void) {  /* the overlay closed: that page gets the keys back (when still shown) */
  NSView *v = g_refocus; g_refocus = nil;
  if (v && v.window == ideil_webview_main() && !v.hiddenOrHasHiddenAncestor) [v.window makeFirstResponder:v]; }
LEAN_EXPORT lean_obj_res ideil_gui_webview_holes(uint32_t i, b_lean_obj_arg a, uint32_t modal, lean_obj_arg wo) {
  size_t n = lean_array_size(a) / 4; NSMutableArray *rs = [NSMutableArray array];
  for (size_t k = 0; k < n; k++) { double v[4]; for (int j = 0; j < 4; j++) v[j] = (double)lean_unbox(lean_array_get_core(a, 4 * k + j));
    [rs addObject:[NSValue valueWithRect:NSMakeRect(v[0], v[1], v[2], v[3])]]; }
  ideil_gui_on_main(^{ NSView *o = ideil_webview_host(i), *cv = o.superview; if (!o) return;
    o.wantsLayer = YES; NSWindow *w = o.window; NSResponder *f = w.firstResponder;  /* modal: the keys to raylib */
    if (modal && [f isKindOfClass:NSView.class] && [(NSView *)f isDescendantOf:o]) [w makeFirstResponder:w.contentView];
    if (rs.count == 0 || !cv || o.window != ideil_webview_main()) { o.layer.mask = nil; [o setValue:@[] forKey:@"holes"]; return; }
    CGMutablePathRef p = CGPathCreateMutable(); CGPathAddRect(p, NULL, o.bounds); NSMutableArray *hs = [NSMutableArray array];
    for (NSValue *r in rs) { NSRect q = r.rectValue;
      if (!cv.isFlipped) q.origin.y = cv.bounds.size.height - q.origin.y - q.size.height;
      q = [o convertRect:q fromView:cv]; CGPathAddRoundedRect(p, NULL, q, 8, 8);  /* the boxes' r8 */ [hs addObject:[NSValue valueWithRect:q]]; }
    [o setValue:hs forKey:@"holes"];  /* IdeilWebHost's hitTest: presses there reach the GL view */
    CAShapeLayer *m = [CAShapeLayer layer]; m.frame = o.bounds; m.path = p; m.fillRule = kCAFillRuleEvenOdd;
    CGPathRelease(p); o.layer.mask = m; });
  return lean_io_result_mk_ok(lean_box(0)); }
#endif
