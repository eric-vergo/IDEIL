/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * The web tabs' navigation delegate (shared by every tab):
 * - lean: / ideil: links are cancelled and pushed as `jump <url>`;
 * - a link or form in the main frame, or a target=_blank window, to an http(s) origin other than the tab's
 *   own (the origin of the last page IDEiL loaded) is cancelled and pushed as `open <url>`: Lean opens it in
 *   the system browser (IDEIL_WEB_EXTERNAL=tab: in the tab);
 * - other main-frame navigations are pushed as `nav <url>`; `done <url>` when a load finishes, then `hist
 *   <b><f>` (1 / 0: back / forward history exists) and `title <t>`; a failed provisional load goes to
 *   ideil_webview_failed. Main thread. Objective-C (ARC): WebKit's delegate protocols. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#import <objc/runtime.h>
static char kHome;
/* `scheme://host:port` of an http(s) URL; nil for any other scheme (file:, about:, data:). */
static NSString *originOf(NSURL *u) {
  NSString *s = u.scheme.lowercaseString;
  if (![s isEqualToString:@"http"] && ![s isEqualToString:@"https"]) return nil;
  NSNumber *p = u.port ?: @([s isEqualToString:@"https"] ? 443 : 80);
  return [NSString stringWithFormat:@"%@://%@:%@", s, u.host.lowercaseString ?: @"", p];
}
void ideil_webview_set_home(WKWebView *v, NSURL *u) {  /* u's origin becomes v's home ("" if not http) */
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
/* decidePolicyForNavigationAction: jump, open (cancelled) or nav (allowed), as in the header. */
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
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n {  /* done, hist, title */
  long i = ideil_webview_id(v); ideil_webview_push(@"done", i, v.URL.absoluteString);
  ideil_webview_push(@"hist", i, [NSString stringWithFormat:@"%d%d", v.canGoBack ? 1 : 0, v.canGoForward ? 1 : 0]);
  [v evaluateJavaScript:@"document.title" completionHandler:^(id t, NSError *e) {  /* once the DOM has it */
    if ([t isKindOfClass:NSString.class] && [t length]) ideil_webview_push(@"title", i, t); }];
}
/* didFailProvisionalNavigation: the error page (a cancelled load is not an error). */
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (e.code != NSURLErrorCancelled) ideil_webview_failed(v, ideil_webview_id(v), e);
}
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c  /* target=_blank: open, or load in place */
    forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
  if (external(v, a.request.URL)) ideil_webview_push(@"open", ideil_webview_id(v), a.request.URL.absoluteString);
  else [v loadRequest:a.request];
  return nil;
}
@end
id ideil_webview_delegate(void) {  /* the one delegate, made on first use */
  static IdeilTabDelegate *d; if (!d) d = [IdeilTabDelegate new];
  return d;
}
#endif
