/* IDEIL web window (round 4 B3), ideil-gui only. Objective-C, ARC, under 100 lines; docs/PURITY.md and
 * docs/decisions/WP4-B3-web-window.md. ideil_gui_web_open: an NSWindow ("ideil.web", kept when closed)
 * beside the main window (w == 0 or a frame on no screen), a 24-pt strip (◀ ▶ ⟳ = the WKWebView's
 * goBack:/goForward:/reload:, Lean) over a WKWebView; later calls reuse it. Delegates queue "kind\targ"
 * (≤ 16; ideil_gui_web_poll drains them each frame; a push wakes the idle peek): nav/done/fail <url>,
 * jump <url> (Lean button; lean:/ideil: links, cancelled), closed <x y w h> (red button, Cmd-W via
 * c/ideil_gui_menu.m, ideil_gui_web_close: order out; the editor is key again). ideil_gui_web_frame: [x y w h]/0s. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
void ideil_gui_wake(void);                /* c/ideil_gui_idle.m */
static NSMutableArray<NSString *> *g_evs;  /* guarded by @synchronized (g_evs) */
static NSWindow *g_win; static WKWebView *g_view;
static void push(NSString *kind, NSString *arg) {
  @synchronized (g_evs) { if (g_evs.count < 16) [g_evs addObject:[NSString stringWithFormat:@"%@\t%@", kind, arg ?: @""]]; }
  ideil_gui_wake(); }
static NSString *frameStr(void) { NSRect f = g_win.frame;
  return [NSString stringWithFormat:@"%d %d %d %d", (int)MAX(0, f.origin.x), (int)MAX(0, f.origin.y), (int)f.size.width, (int)f.size.height]; }
@interface IdeilWebDelegate : NSObject <WKNavigationDelegate, WKUIDelegate, NSWindowDelegate> @end
@implementation IdeilWebDelegate
- (void)webView:(WKWebView *)v decidePolicyForNavigationAction:(WKNavigationAction *)a
    decisionHandler:(void (^)(WKNavigationActionPolicy))h {
  NSString *s = a.request.URL.scheme.lowercaseString; BOOL ours = [s isEqualToString:@"lean"] || [s isEqualToString:@"ideil"];
  if (ours || !a.targetFrame || a.targetFrame.isMainFrame) push(ours ? @"jump" : @"nav", a.request.URL.absoluteString);
  h(ours ? WKNavigationActionPolicyCancel : WKNavigationActionPolicyAllow);
}
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n { push(@"done", v.URL.absoluteString); }
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
  if (e.code != NSURLErrorCancelled) push(@"fail", [e.userInfo[NSURLErrorFailingURLErrorKey] absoluteString]);
}
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c  /* target=_blank */
    forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f { [v loadRequest:a.request]; return nil; }
- (void)lean:(id)sender { push(@"jump", g_view.URL.absoluteString); }
- (void)windowWillClose:(NSNotification *)n { push(@"closed", frameStr());  /* the editor window takes the keys again */
  for (NSWindow *o in NSApp.windows) if (o != g_win && o.visible && o.canBecomeKeyWindow) { [o makeKeyAndOrderFront:nil]; break; } }
@end
static IdeilWebDelegate *g_del;
static void load(NSString *u) { NSURL *url = [NSURL URLWithString:u];
  if (url.isFileURL) [g_view loadFileURL:url allowingReadAccessToURL:url.URLByDeletingLastPathComponent];
  else if (url) [g_view loadRequest:[NSURLRequest requestWithURL:url]]; }
LEAN_EXPORT lean_obj_res ideil_gui_web_open(b_lean_obj_arg url, b_lean_obj_arg title, uint32_t x,
    uint32_t y, uint32_t w, uint32_t h, lean_obj_arg world) {
  NSString *u = @(lean_string_cstr(url)), *t = @(lean_string_cstr(title));
  if (!g_evs) g_evs = [NSMutableArray array];
  ideil_gui_on_main(^{ @autoreleasepool {  /* the main thread's job loop has no pool */
    if (!g_win) {
      NSWindow *m = NSApp.mainWindow ?: NSApp.windows.firstObject;
      NSRect r = NSMakeRect(x, y, MAX(w, 320), MAX(h, 240)), f = m ? m.frame : NSMakeRect(80, 80, 900, 700);
      NSRect s = (m.screen ?: NSScreen.mainScreen).visibleFrame;
      BOOL seen = NO; for (NSScreen *sc in NSScreen.screens) seen = seen || NSIntersectsRect(r, sc.visibleFrame);
      if (w == 0 || !seen) {
        r = NSMakeRect(NSMaxX(f) + 8, f.origin.y, MAX(f.size.width * 0.75, 640), f.size.height);
        if (NSMaxX(r) > NSMaxX(s)) r.origin.x = MAX(NSMinX(s), NSMaxX(s) - r.size.width);
      }
      g_win = [[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
        NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
      [g_win setFrame:r display:NO]; g_win.releasedWhenClosed = NO; g_win.identifier = @"ideil.web";
      g_win.delegate = g_del = [IdeilWebDelegate new];
      NSView *cv = g_win.contentView; NSSize b = cv.bounds.size;
      g_view = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, b.width, b.height - 24) configuration:[WKWebViewConfiguration new]];
      g_view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
      g_view.navigationDelegate = g_del; g_view.UIDelegate = g_del; [cv addSubview:g_view];
      NSArray<NSString *> *ts = @[@"◀", @"▶", @"⟳", @"Lean"];
      SEL sel[4] = {@selector(goBack:), @selector(goForward:), @selector(reload:), @selector(lean:)}; CGFloat bx = 6;
      for (int i = 0; i < 4; i++) {
        NSButton *bt = [NSButton buttonWithTitle:ts[i] target:i < 3 ? (id)g_view : g_del action:sel[i]];
        bt.controlSize = NSControlSizeSmall; [bt sizeToFit];
        bt.frame = NSMakeRect(bx, b.height - 22, MAX(bt.frame.size.width, 32), 20);
        bt.autoresizingMask = NSViewMinYMargin; bx += bt.frame.size.width + 4; [cv addSubview:bt];
      }
    }
    g_win.title = t; load(u);
    [NSApp activateIgnoringOtherApps:YES]; [g_win makeKeyAndOrderFront:nil];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_web_load(b_lean_obj_arg url, lean_obj_arg w) {
  NSString *u = @(lean_string_cstr(url)); ideil_gui_on_main(^{ @autoreleasepool { if (g_win) load(u); }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_web_close(lean_obj_arg w) {
  ideil_gui_on_main(^{ @autoreleasepool { if (g_win.visible) { [g_del windowWillClose:(id)NSNull.null]; [g_win orderOut:nil]; } }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_web_poll(lean_obj_arg w) {
  lean_object *a = lean_mk_empty_array();
  if (g_evs) @synchronized (g_evs) { for (NSString *e in g_evs) a = lean_array_push(a, lean_mk_string(e.UTF8String));
    [g_evs removeAllObjects]; }
  return lean_io_result_mk_ok(a);
}
LEAN_EXPORT lean_obj_res ideil_gui_web_frame(lean_obj_arg w) {
  __block NSRect f = NSZeroRect; if (g_win) ideil_gui_on_main(^{ f = g_win.frame; });
  uint32_t v[4] = {(uint32_t)MAX(0, f.origin.x), (uint32_t)MAX(0, f.origin.y), (uint32_t)f.size.width, (uint32_t)f.size.height};
  lean_object *a = lean_mk_empty_array(); for (int i = 0; i < 4; i++) a = lean_array_push(a, lean_box_uint32(v[i]));
  return lean_io_result_mk_ok(a);
}
#endif
