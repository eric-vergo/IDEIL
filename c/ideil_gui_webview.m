/* IDEiL web tabs (round 5 B8), ideil-gui only. Objective-C, ARC, under 100 lines; docs/PURITY.md and
 * docs/decisions/WP5-B8-webview-embed.md. One WKWebView per web tab id, in a host view (webview3.m) that is a
 * subview of the raylib window's content view above the GL view (show: frame in window points, top-left
 * origin; hide: hidden). Detached
 * tabs live in their own window (c/ideil_gui_webview2.m). Events "kind\tid\targ" (≤ 64, drained by
 * ideil_gui_webview_poll each frame; a push wakes the idle peek): nav/done/fail <url>, title <t>,
 * jump <url> (lean:/ideil: links, cancelled), focus (a click in the page), key <n> (webview3.m). Every page gets
 * `<html data-lean-links>` at document start (WP5-S3 anchor contract: shows the lean: jump links). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
void ideil_gui_wake(void);                /* c/ideil_gui_idle.m */
static NSMutableArray<NSString *> *g_evs; static NSMutableDictionary<NSNumber *, WKWebView *> *g_views;
void ideil_webview_push(NSString *kind, long i, NSString *arg) {
  @synchronized (g_evs) { if (g_evs.count < 64) [g_evs addObject:[NSString stringWithFormat:@"%@\t%ld\t%@", kind, i, arg ?: @""]]; }
  ideil_gui_wake(); }
static long idOf(WKWebView *v) { return [g_views allKeysForObject:v].firstObject.longValue; }
NSView *ideil_webview_host(long i);  /* c/ideil_gui_webview3.m */ WKWebsiteDataStore *ideil_webview_store(void);
void ideil_webview_host_drop(long i); void ideil_webview_failed(WKWebView *v, long i, NSError *e); void ideil_webview_raise_main(void);
NSWindow *ideil_webview_main(void) {  /* the raylib (GLFW) window */
  for (NSWindow *w in NSApp.windows) if ([NSStringFromClass(w.contentView.class) hasPrefix:@"GLFW"]) return w;
  return nil; }
WKWebView *ideil_webview_get(long i) { return g_views[@(i)]; }
@interface IdeilTabDelegate : NSObject <WKNavigationDelegate, WKUIDelegate> @end
@implementation IdeilTabDelegate
- (void)webView:(WKWebView *)v decidePolicyForNavigationAction:(WKNavigationAction *)a
    decisionHandler:(void (^)(WKNavigationActionPolicy))h {
  NSString *s = a.request.URL.scheme.lowercaseString; BOOL ours = [s isEqualToString:@"lean"] || [s isEqualToString:@"ideil"];
  if (ours || !a.targetFrame || a.targetFrame.isMainFrame) ideil_webview_push(ours ? @"jump" : @"nav", idOf(v), a.request.URL.absoluteString);
  h(ours ? WKNavigationActionPolicyCancel : WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n {
  long i = idOf(v); ideil_webview_push(@"done", i, v.URL.absoluteString);  /* the title once the DOM has it */
  [v evaluateJavaScript:@"document.title" completionHandler:^(id t, NSError *e) {
    if ([t isKindOfClass:NSString.class] && [t length]) ideil_webview_push(@"title", i, t); }]; }
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (e.code != NSURLErrorCancelled) ideil_webview_failed(v, idOf(v), e); }  /* F-12 (QA8-107): c/ideil_gui_webview4.m */
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c  /* target=_blank */
    forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f { [v loadRequest:a.request]; return nil; }
@end
static IdeilTabDelegate *g_del;
void ideil_webview_load(WKWebView *v, NSString *u) { NSURL *url = [NSURL URLWithString:u];
  if (url.isFileURL) [v loadFileURL:url allowingReadAccessToURL:url.URLByDeletingLastPathComponent];
  else if (url) [v loadRequest:[NSURLRequest requestWithURL:url]]; }
WKWebView *ideil_webview_make(long i, NSString *u) {  /* main thread */
  if (!g_evs) { g_evs = [NSMutableArray array]; g_views = [NSMutableDictionary dictionary]; g_del = [IdeilTabDelegate new]; }
  WKWebView *v = g_views[@(i)]; if (v) return v;
  WKWebViewConfiguration *c = [WKWebViewConfiguration new]; c.websiteDataStore = ideil_webview_store();  /* QA8-109 */
  [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:
    @"document.documentElement.setAttribute('data-lean-links','')" injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
  NSView *o = ideil_webview_host(i);  /* the view lives in its host for good (moved by show / detach) */
  v = [[WKWebView alloc] initWithFrame:o.bounds configuration:c]; v.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  v.navigationDelegate = g_del; v.UIDelegate = g_del; [o addSubview:v]; g_views[@(i)] = v; ideil_webview_load(v, u); return v; }
static void unfocus(WKWebView *v) {  /* the keys go back to raylib */
  NSWindow *w = v.window; NSResponder *f = w.firstResponder;
  if ([f isKindOfClass:NSView.class] && [(NSView *)f isDescendantOf:v]) [w makeFirstResponder:w.contentView]; }
LEAN_EXPORT lean_obj_res ideil_gui_webview_show(uint32_t i, b_lean_obj_arg url, uint32_t x, uint32_t y,
    uint32_t w, uint32_t h, lean_obj_arg wo) {
  NSString *u = @(lean_string_cstr(url));
  ideil_gui_on_main(^{ @autoreleasepool {
    NSWindow *m = ideil_webview_main(); if (!m) return;
    WKWebView *v = ideil_webview_make(i, u); NSView *cv = m.contentView, *o = ideil_webview_host(i);
    if (o.superview != cv) { [o removeFromSuperview]; o.autoresizingMask = NSViewNotSizable; [cv addSubview:o positioned:NSWindowAbove relativeTo:nil]; }
    CGFloat H = cv.bounds.size.height; (void)v;
    o.frame = NSMakeRect(x, cv.isFlipped ? y : H - y - h, w, h); o.hidden = NO;
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_hide(uint32_t i, lean_obj_arg wo) {
  ideil_gui_on_main(^{ WKWebView *v = g_views[@(i)];
    if (v && v.window == ideil_webview_main()) { unfocus(v); ideil_webview_host(i).hidden = YES; } });
  return lean_io_result_mk_ok(lean_box(0));
}
void ideil_webview_forget(long i) { WKWebView *v = g_views[@(i)]; if (!v) return;
  unfocus(v); [v stopLoading]; [v removeFromSuperview]; v.navigationDelegate = nil; v.UIDelegate = nil; ideil_webview_host_drop(i);
  [g_views removeObjectForKey:@(i)]; }
LEAN_EXPORT lean_obj_res ideil_gui_webview_load(uint32_t i, b_lean_obj_arg url, lean_obj_arg wo) {
  NSString *u = @(lean_string_cstr(url));
  ideil_gui_on_main(^{ @autoreleasepool { WKWebView *v = g_views[@(i)]; if (v) ideil_webview_load(v, u); }});
  return lean_io_result_mk_ok(lean_box(0));
}
/* back / forward / reload / focus / blur (the toolbar row Lean draws, and the tab's focus); main (F-12, QA8-104). */
LEAN_EXPORT lean_obj_res ideil_gui_webview_go(uint32_t i, b_lean_obj_arg verb, lean_obj_arg wo) {
  NSString *s = @(lean_string_cstr(verb));
  ideil_gui_on_main(^{ WKWebView *v = g_views[@(i)]; if (!v) return;
    if ([s isEqualToString:@"back"]) [v goBack]; else if ([s isEqualToString:@"forward"]) [v goForward];
    else if ([s isEqualToString:@"reload"]) [v reload]; else if ([s isEqualToString:@"blur"]) unfocus(v);
    else if ([s isEqualToString:@"focus"] && !v.hidden) [v.window makeFirstResponder:v]; else if ([s isEqualToString:@"main"]) ideil_webview_raise_main(); });
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_poll(lean_obj_arg wo) {
  lean_object *a = lean_mk_empty_array();
  if (g_evs) @synchronized (g_evs) { for (NSString *e in g_evs) a = lean_array_push(a, lean_mk_string(e.UTF8String));
    [g_evs removeAllObjects]; }
  return lean_io_result_mk_ok(a);
}
#endif
