/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The web tabs' navigation delegate (shared by every tab). It decides two things itself, by scheme and origin
 * only: it cancels every lean: / ideil: navigation and every main-frame navigation to another http(s) origin
 * or into a new window, and lets every other navigation load. Lean decides the rest from what it reports
 * (Ideil.UI.WebGate, Ideil.UI.WebScheme), and refuses a page it allowed to load by loading the tab's page again:
 * - lean: / ideil: links are pushed as `jump <url>` when WebKit says the user followed them (`userNav`), else
 *   as `blocked <url>` (a page script's navigation; Lean counts it);
 * - a main-frame navigation (a link, a form, a script, a refresh, a redirect) to an http(s) origin other than
 *   the tab's own (the origin of the last page IDEiL loaded), and every new window, is pushed as `open <url>`:
 *   Lean decides (Ideil.UI.WebScheme: the browser for http, https, mailto; refused otherwise);
 * - other main-frame navigations are pushed as `nav <url>`, which the event queue drops when 48 lines wait;
 *   `commit <url>` when the load's first content arrives and `done <url>` when it finishes, which it drops only
 *   when all 64 places are taken (the last 16 are the other events', c/ideil_gui_webq.c): Lean checks the page
 *   at each; then `hist <b><f>` (1 / 0: back / forward history exists) and `title <url>\t<t>` (the page it was
 *   read from); a load that fails before or after its commit goes to ideil_webview_failed unless a newer load
 *   superseded it (cancelled or interrupted). Main thread. Objective-C (ARC): WebKit's delegate protocols. */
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
/* Whether a lean: / ideil: navigation may be the user's: a link activation that WebKit marks user-initiated
 * (`_isUserInitiated`; a WebKit that does not answer it: not the user's). A page script's location change (type
 * other) or synthetic click (no gesture) is not. Lean decides (Ideil.UI.WebGate: only after a press in the page
 * that it recorded). With IDEIL_WEB_TRACE set every such navigation is logged. */
static BOOL userNav(WKNavigationAction *a) {
  SEL sel = NSSelectorFromString(@"_isUserInitiated");
  BOOL known = [a respondsToSelector:sel], gesture = known ? [[a valueForKey:@"_isUserInitiated"] boolValue] : NO;
  if (getenv("IDEIL_WEB_TRACE")) NSLog(@"ideil web scheme %@ type=%ld gesture=%@", a.request.URL.absoluteString,
    (long)a.navigationType, known ? (gesture ? @"1" : @"0") : @"?");
  return a.navigationType == WKNavigationTypeLinkActivated && gesture;
}
@interface IdeilTabDelegate : NSObject <WKNavigationDelegate, WKUIDelegate> @end
@implementation IdeilTabDelegate
/* decidePolicyForNavigationAction: jump, open (cancelled) or nav (allowed), as in the header. */
- (void)webView:(WKWebView *)v decidePolicyForNavigationAction:(WKNavigationAction *)a
    decisionHandler:(void (^)(WKNavigationActionPolicy))h {
  NSURL *u = a.request.URL; NSString *s = u.scheme.lowercaseString; long i = ideil_webview_id(v);
  BOOL main = !a.targetFrame || a.targetFrame.isMainFrame;
  if ([s isEqualToString:@"lean"] || [s isEqualToString:@"ideil"]) {
    ideil_webview_push(userNav(a) ? @"jump" : @"blocked", i, u.absoluteString); h(WKNavigationActionPolicyCancel); return; }
  if (main && external(v, u)) {
    ideil_webview_push(@"open", i, u.absoluteString); h(WKNavigationActionPolicyCancel); return; }
  if (main) ideil_webview_push(@"nav", i, u.absoluteString);
  h(WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n {  /* done, hist, title */
  long i = ideil_webview_id(v); NSString *u = v.URL.absoluteString ?: @""; ideil_webview_push(@"done", i, u);
  ideil_webview_push(@"hist", i, [NSString stringWithFormat:@"%d%d", v.canGoBack ? 1 : 0, v.canGoForward ? 1 : 0]);
  [v evaluateJavaScript:@"document.title" completionHandler:^(id t, NSError *e) {  /* once the DOM has it */
    if ([t isKindOfClass:NSString.class] && [t length])
      ideil_webview_push(@"title", i, [NSString stringWithFormat:@"%@\t%@", u, t]); }];
}
/* Whether a failed load was only replaced by another one: cancelled (NSURLErrorCancelled, a newer load or
 * a policy cancel) or "Frame load interrupted" (WebKitErrorDomain 102: a reload overtaken by a navigation). */
static BOOL superseded(NSError *e) {
  return ([e.domain isEqualToString:NSURLErrorDomain] && e.code == NSURLErrorCancelled)
    || ([e.domain isEqualToString:@"WebKitErrorDomain"] && e.code == 102);
}
/* didFailProvisionalNavigation: the error page, unless the load was superseded (the newer load shows). */
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (getenv("IDEIL_WEB_TRACE")) NSLog(@"ideil web provisional fail %@ %ld", e.domain, (long)e.code);
  if (!superseded(e)) ideil_webview_failed(v, ideil_webview_id(v), e);
}
/* didFailNavigation: a load that failed after its commit, as a provisional one. */
- (void)webView:(WKWebView *)v didFailNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (!superseded(e)) ideil_webview_failed(v, ideil_webview_id(v), e); }  /* didCommitNavigation: `commit` */
- (void)webView:(WKWebView *)v didCommitNavigation:(WKNavigation *)n {  /* Lean checks it as it checks `done` */
  ideil_webview_push(@"commit", ideil_webview_id(v), v.URL.absoluteString); }
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c  /* target=_blank: open */
    forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
  NSString *s = a.request.URL.scheme.lowercaseString;  /* a lean: / ideil: window: as a link in place */
  if ([s isEqualToString:@"lean"] || [s isEqualToString:@"ideil"])
    ideil_webview_push(userNav(a) ? @"jump" : @"blocked", ideil_webview_id(v), a.request.URL.absoluteString);
  else ideil_webview_push(@"open", ideil_webview_id(v), a.request.URL.absoluteString);
  return nil;
}
@end
id ideil_webview_delegate(void) {  /* the one delegate, made on first use */
  static IdeilTabDelegate *d; if (!d) d = [IdeilTabDelegate new];
  return d;
}
#endif
