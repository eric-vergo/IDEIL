/* IDEIL web tabs, part 4 (round 5 F-12), ideil-gui only. Objective-C, ARC, under 100 lines; docs/PURITY.md.
 * ideil_webview_store (QA8-109): the website data store of every web view. An isolated run (IDEIL_CONFIG set:
 * `off` or a file, as the QA and test runs do) gets a non-persistent store, so nothing of it (localStorage,
 * cookies, the HTTP cache) lands in ~/Library/WebKit/<bundle id> or ~/Library/Caches/<bundle id>; WebKit has no
 * public API for a store in a chosen directory on macOS, so there is no store beside the config file. A normal
 * run keeps WebKit's default persistent store (a site's light/dark choice survives restarts).
 * ideil_webview_failed (QA8-107): a page that cannot load: "fail id <url>\t<reason>" and an error page in
 * the view (the URL stays in the tab: Lean keeps it; ⟳ loads it again).
 * ideil_webview_raise_main (QA8-104): the main window to the front (a jump from a detached page). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <stdlib.h>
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
  NSString *u = [e.userInfo[NSURLErrorFailingURLErrorKey] absoluteString] ?: (e.userInfo[NSURLErrorFailingURLStringErrorKey] ?: @"");
  NSString *why = e.localizedDescription ?: @"unknown error";
  ideil_webview_push(@"fail", i, [NSString stringWithFormat:@"%@\t%@", u, why]);
  NSString *h = [NSString stringWithFormat:@"<!doctype html><meta charset=utf-8><title>Cannot load page</title>"
    "<style>body{font:15px -apple-system,sans-serif;margin:3em;color:#444}code{word-break:break-all}"
    "@media(prefers-color-scheme:dark){body{background:#1e1e1e;color:#ccc}}</style>"
    "<h2>Cannot load this page</h2><p><code>%@</code></p><p>%@</p><p>Press &#x27F3; in the toolbar to try again.</p>",
    esc(u), esc(why)];
  [v loadHTMLString:h baseURL:nil]; }
void ideil_webview_raise_main(void) {
  NSWindow *m = ideil_webview_main(); if (!m) return;
  [NSApp activateIgnoringOtherApps:YES]; [m makeKeyAndOrderFront:nil]; [m makeFirstResponder:m.contentView]; }
#endif
