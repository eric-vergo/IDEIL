/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * Runs a script written in Lean (the blueprint freshness banner, the reload that keeps the scroll position:
 * Ideil/UI/RunBlueprintFresh.lean) in a web tab's page, on the main thread; a tab without a view is a no-op;
 * errors are logged with IDEIL_WEB_TRACE set. Objective-C (ARC): WKWebView has no C or Lean API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
LEAN_EXPORT lean_obj_res ideil_gui_webview_eval(uint32_t i, b_lean_obj_arg js, lean_obj_arg wo) {  /* `js` in tab i's page */
  NSString *s = @(lean_string_cstr(js));
  ideil_gui_on_main(^{ @autoreleasepool {
    WKWebView *v = ideil_webview_get(i); if (!v) return;
    [v evaluateJavaScript:s completionHandler:^(id r, NSError *e) {
      if (e && getenv("IDEIL_WEB_TRACE")) NSLog(@"ideil web eval %u: %@", i, e); }];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
