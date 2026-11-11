/* IDEiL web tabs: the navigation delegate (round 6 A3; moved out of c/ideil_gui_webview.m), ideil-gui only.
 * Objective-C, ARC, under 100 lines; docs/PURITY.md, docs/decisions/WP6-A3-external-links.md.
 * - lean: / ideil: links are cancelled and pushed as `jump <url>` (RunWebJump);
 * - a link (or form) in the main frame, or a target=_blank window, to an http(s) origin other than the tab's own
 *   (the origin of the last page IDEiL itself loaded: ideil_webview_set_home, called by ideil_webview_load) is
 *   cancelled and pushed as `open <url>`: Lean opens it in the system browser (IDEIL_WEB_EXTERNAL=tab: in the tab);
 * - other main-frame navigations are pushed as `nav <url>` and allowed; `done <url>` when a load finishes, then
 *   `hist <b><f>` (1 / 0: back / forward history exists; the toolbar dims ◀ ▶ without it) and `title <t>`;
 * - a failed provisional load goes to ideil_webview_failed (c/ideil_gui_webview4.m). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
void ideil_webview_push(NSString *kind, long i, NSString *arg);  /* c/ideil_gui_webview.m */
long ideil_webview_id(WKWebView *v);
void ideil_webview_failed(WKWebView *v, long i, NSError *e);     /* c/ideil_gui_webview4.m */
static char kHome;
/* `scheme://host:port` of an http(s) URL; nil for any other scheme (file:, about:, data:). */
static NSString *originOf(NSURL *u) {
  NSString *s = u.scheme.lowercaseString;
  if (![s isEqualToString:@"http"] && ![s isEqualToString:@"https"]) return nil;
  NSNumber *p = u.port ?: @([s isEqualToString:@"https"] ? 443 : 80);
  return [NSString stringWithFormat:@"%@://%@:%@", s, u.host.lowercaseString ?: @"", p];
}
void ideil_webview_set_home(WKWebView *v, NSURL *u) {
  objc_setAssociatedObject(v, &kHome, originOf(u) ?: @"", OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
/* Whether `u` leaves the tab: an http(s) URL on another origin than the tab's home. */
static BOOL external(WKWebView *v, NSURL *u) {
  NSString *o = originOf(u); if (!o) return NO;
  NSString *home = objc_getAssociatedObject(v, &kHome);
  return ![o isEqualToString:home ?: @""];
}
@interface IdeilTabDelegate : NSObject <WKNavigationDelegate, WKUIDelegate> @end
@implementation IdeilTabDelegate
- (void)webView:(WKWebView *)v decidePolicyForNavigationAction:(WKNavigationAction *)a
    decisionHandler:(void (^)(WKNavigationActionPolicy))h {
  NSURL *u = a.request.URL; NSString *s = u.scheme.lowercaseString; long i = ideil_webview_id(v);
  BOOL main = !a.targetFrame || a.targetFrame.isMainFrame;
  BOOL link = a.navigationType == WKNavigationTypeLinkActivated || a.navigationType == WKNavigationTypeFormSubmitted;
  if ([s isEqualToString:@"lean"] || [s isEqualToString:@"ideil"]) {
    ideil_webview_push(@"jump", i, u.absoluteString); h(WKNavigationActionPolicyCancel); return; }
  if (main && link && external(v, u)) {
    ideil_webview_push(@"open", i, u.absoluteString); h(WKNavigationActionPolicyCancel); return; }
  if (main) ideil_webview_push(@"nav", i, u.absoluteString);
  h(WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n {
  long i = ideil_webview_id(v); ideil_webview_push(@"done", i, v.URL.absoluteString);
  ideil_webview_push(@"hist", i, [NSString stringWithFormat:@"%d%d", v.canGoBack ? 1 : 0, v.canGoForward ? 1 : 0]);
  [v evaluateJavaScript:@"document.title" completionHandler:^(id t, NSError *e) {  /* once the DOM has it */
    if ([t isKindOfClass:NSString.class] && [t length]) ideil_webview_push(@"title", i, t); }];
}
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (e.code != NSURLErrorCancelled) ideil_webview_failed(v, ideil_webview_id(v), e);
}
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c  /* target=_blank */
    forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
  if (external(v, a.request.URL)) ideil_webview_push(@"open", ideil_webview_id(v), a.request.URL.absoluteString);
  else [v loadRequest:a.request];
  return nil;
}
@end
id ideil_webview_delegate(void) {
  static IdeilTabDelegate *d; if (!d) d = [IdeilTabDelegate new];
  return d;
}
#endif
