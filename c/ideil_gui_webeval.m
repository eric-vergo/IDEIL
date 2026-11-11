/* IDEiL web tabs: run a script in a tab's page (round 5 B9), ideil-gui only. Objective-C, ARC, under 100
 * lines; docs/PURITY.md. The blueprint freshness banner (stale / rebuilding, injected by the viewer, not by
 * the site) and the reload that keeps the page and its scroll position (docs/decisions/WP5-B9-freshness.md)
 * are page scripts written in Lean (Ideil/UI/RunBlueprintFresh.lean); this only hands one to the tab's
 * WKWebView (c/ideil_gui_webview.m) on the main thread. A tab without a view (closed, not shown yet) is a
 * no-op; errors are logged with IDEIL_WEB_TRACE set. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
WKWebView *ideil_webview_get(long i);     /* c/ideil_gui_webview.m */
LEAN_EXPORT lean_obj_res ideil_gui_webview_eval(uint32_t i, b_lean_obj_arg js, lean_obj_arg wo) {
  NSString *s = @(lean_string_cstr(js));
  ideil_gui_on_main(^{ @autoreleasepool {
    WKWebView *v = ideil_webview_get(i); if (!v) return;
    [v evaluateJavaScript:s completionHandler:^(id r, NSError *e) {
      if (e && getenv("IDEIL_WEB_TRACE")) NSLog(@"ideil web eval %u: %@", i, e); }];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
