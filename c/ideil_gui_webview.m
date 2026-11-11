/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * Web tabs: one WKWebView per tab id, in a host view (c/ideil_gui_webview3.m) placed in the editor window's
 * content view above the GL view (show: a frame in window points, top-left origin; hide: hidden); detached
 * tabs live in their own window (c/ideil_gui_webview2.m). Events "kind\tid\targ" for Lean (at most 64,
 * drained by ideil_gui_webview_poll each frame; a push wakes the idle wait): nav / done / fail <url>,
 * title <t>, jump <url> (lean: / ideil: links), open <url>, hist <bf> (the navigation delegate,
 * c/ideil_gui_webview5.m), focus (a click in the page), key <n>. Every page gets `<html data-lean-links>` at
 * document start (it shows the lean: jump links). Main thread, except the event queue (any thread).
 * Objective-C (ARC): WebKit and AppKit have no C or Lean API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
static NSMutableArray<NSString *> *g_evs; static NSMutableDictionary<NSNumber *, WKWebView *> *g_views;
void ideil_webview_push(NSString *kind, long i, NSString *arg) {  /* queue an event for Lean (any thread) */
  @synchronized (g_evs) { if (g_evs.count < 64) [g_evs addObject:[NSString stringWithFormat:@"%@\t%ld\t%@", kind, i, arg ?: @""]]; }
  ideil_gui_wake(); }
long ideil_webview_id(WKWebView *v) { return [g_views allKeysForObject:v].firstObject.longValue; }  /* v's tab, 0 if none */
NSWindow *ideil_webview_main(void) {  /* the raylib (GLFW) window */
  for (NSWindow *w in NSApp.windows) if ([NSStringFromClass(w.contentView.class) hasPrefix:@"GLFW"]) return w;
  return nil; }
WKWebView *ideil_webview_get(long i) { return g_views[@(i)]; }  /* tab i's view, nil if none */
/* Load URL u in v (a file URL with read access to its folder); u's origin becomes the tab's home. */
void ideil_webview_load(WKWebView *v, NSString *u) { NSURL *url = [NSURL URLWithString:u];
  if (url) ideil_webview_set_home(v, url);  /* the tab's own origin: links elsewhere open the browser */
  if (url.isFileURL) [v loadFileURL:url allowingReadAccessToURL:url.URLByDeletingLastPathComponent];
  else if (url) [v loadRequest:[NSURLRequest requestWithURL:url]]; }
WKWebView *ideil_webview_make(long i, NSString *u) {  /* main thread: tab i's view, made and loading u if new */
  if (!g_evs) { g_evs = [NSMutableArray array]; g_views = [NSMutableDictionary dictionary]; }
  WKWebView *v = g_views[@(i)]; if (v) return v;
  WKWebViewConfiguration *c = [WKWebViewConfiguration new]; c.websiteDataStore = ideil_webview_store();
  [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:
    @"document.documentElement.setAttribute('data-lean-links','')" injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
  NSView *o = ideil_webview_host(i);  /* the view lives in its host for good (moved by show / detach) */
  v = [[WKWebView alloc] initWithFrame:o.bounds configuration:c]; v.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  v.navigationDelegate = ideil_webview_delegate(); v.UIDelegate = ideil_webview_delegate(); [o addSubview:v]; g_views[@(i)] = v; ideil_webview_load(v, u); return v; }
static void unfocus(WKWebView *v) {  /* the keys go back to raylib */
  NSWindow *w = v.window; NSResponder *f = w.firstResponder;
  if ([f isKindOfClass:NSView.class] && [(NSView *)f isDescendantOf:v]) [w makeFirstResponder:w.contentView]; }
/* Show tab i (made on first use) docked in the editor window at (x, y, w, h) window points. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_show(uint32_t i, b_lean_obj_arg url, uint32_t x, uint32_t y,
    uint32_t w, uint32_t h, lean_obj_arg wo) {
  NSString *u = @(lean_string_cstr(url));
  ideil_gui_on_main(^{ @autoreleasepool {
    NSWindow *m = ideil_webview_main(); if (!m) return;
    WKWebView *v = ideil_webview_make(i, u); NSView *cv = m.contentView, *o = ideil_webview_host(i);
    if (o.superview != cv) { [o removeFromSuperview]; [cv addSubview:o positioned:NSWindowAbove relativeTo:nil]; }
    o.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;  /* follows a resize until the next frame sets it */
    CGFloat H = cv.bounds.size.height; (void)v;
    o.frame = NSMakeRect(x, cv.isFlipped ? y : H - y - h, w, h); o.hidden = NO;
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_hide(uint32_t i, lean_obj_arg wo) {  /* a docked tab hidden, keys back */
  ideil_gui_on_main(^{ WKWebView *v = g_views[@(i)];
    if (v && v.window == ideil_webview_main()) { unfocus(v); ideil_webview_host(i).hidden = YES; } });
  return lean_io_result_mk_ok(lean_box(0));
}
/* Main thread: tab i's view stopped, removed and dropped with its host. */
void ideil_webview_forget(long i) { WKWebView *v = g_views[@(i)]; if (!v) return;
  unfocus(v); [v stopLoading]; [v removeFromSuperview]; v.navigationDelegate = nil; v.UIDelegate = nil; ideil_webview_host_drop(i);
  [g_views removeObjectForKey:@(i)]; }
LEAN_EXPORT lean_obj_res ideil_gui_webview_load(uint32_t i, b_lean_obj_arg url, lean_obj_arg wo) {  /* load url in tab i */
  NSString *u = @(lean_string_cstr(url));
  ideil_gui_on_main(^{ @autoreleasepool { WKWebView *v = g_views[@(i)]; if (v) ideil_webview_load(v, u); }});
  return lean_io_result_mk_ok(lean_box(0));
}
/* back / forward / reload / focus / blur (the toolbar row Lean draws, and the tab's focus); main (raise the
 * editor window); refocus (after an overlay). */
LEAN_EXPORT lean_obj_res ideil_gui_webview_go(uint32_t i, b_lean_obj_arg verb, lean_obj_arg wo) {
  NSString *s = @(lean_string_cstr(verb));
  ideil_gui_on_main(^{ WKWebView *v = g_views[@(i)]; if (!v) return;
    if ([s isEqualToString:@"back"]) [v goBack]; else if ([s isEqualToString:@"forward"]) [v goForward];
    else if ([s isEqualToString:@"reload"]) [v reload]; else if ([s isEqualToString:@"blur"]) unfocus(v);
    else if ([s isEqualToString:@"focus"] && !v.hidden) [v.window makeFirstResponder:v]; else if ([s isEqualToString:@"main"]) ideil_webview_raise_main();
    else if ([s isEqualToString:@"refocus"]) ideil_webview_refocus(); });
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_poll(lean_obj_arg wo) {  /* the queued events, in order */
  lean_object *a = lean_mk_empty_array();
  if (g_evs) @synchronized (g_evs) { for (NSString *e in g_evs) a = lean_array_push(a, lean_mk_string(e.UTF8String));
    [g_evs removeAllObjects]; }
  return lean_io_result_mk_ok(a);
}
#endif
