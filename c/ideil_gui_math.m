/* IDEiL GUI math renderer (round 6 M2, docs/decisions/WP6-M2-renderer.md), ideil-gui only. Objective-C, ARC,
 * under 100 lines; docs/PURITY.md. One WKWebView in no window (snapshots work there), non-persistent data
 * store, loading the bundled KaTeX page (vendor/katex/page.html) once. Lean queues formulas (`render`); per batch of
 * up to 16 one script call (async: after the fonts load) typesets them and returns their rectangles, then one snapshot per rectangle (all at once) at
 * the window's backing scale; the bitmap is cropped to its ink, un-premultiplied and handed to the texture
 * cache (c/ideil_gui_imgmem.c); the result line `key \t ok \t w \t h \t err` (w h in points, rounded up;
 * ok 2: evicted, ask again) waits for `poll` and wakes the idle wait. Main thread only, like WebKit. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void)); void ideil_gui_wake(void); NSWindow *ideil_webview_main(void);
int ideil_imgmem_info(const char *key, int *w, int *h, float *scale);  /* c/ideil_gui_imgmem.c */
void ideil_imgmem_put(const char *key, unsigned char *px, int w, int h, float base, float scale);
static WKWebView *g_v; static int g_state;  /* 0 none, 1 loading, 2 ready, 3 failed */ void ideil_gui_wk_scale(void *view); double ideil_gui_wk_div(double screen);  /* T0 */
static NSMutableArray *g_queue, *g_res; static BOOL g_busy;
static void push(NSString *key, int ok, double w, double h, NSString *err) {
  [g_res addObject:[NSString stringWithFormat:@"%@\t%d\t%d\t%d\t%@", key, ok, (int)ceil(w), (int)ceil(h),
    [[err ?: @"" componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "]]];
  ideil_gui_wake(); }
void ideil_gui_math_lost(const char *key) { if (g_res) push(@(key), 2, 0, 0, @""); }
static float scaleNow(void) { const char *e = getenv("IDEIL_GUI_SCALE"); if (e && !strcmp(e, "1")) return 1; if (e && !strcmp(e, "2")) return 2;
  CGFloat k = ideil_webview_main().backingScaleFactor; return k > 0 ? (float)k : (float)NSScreen.mainScreen.backingScaleFactor; }
/* The snapshot as straight-alpha RGBA cropped to its ink (a 1 px margin), to the cache. */
static void store(NSDictionary *it, NSDictionary *q, NSImage *img, float k) {
  CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
  int W = (int)ceil([q[@"w"] doubleValue] * k), H = (int)ceil([q[@"h"] doubleValue] * k), x0 = W, y0 = H, x1 = -1, y1 = -1;
  if (!cg || W <= 0 || H <= 0) { push(it[@"key"], 0, 0, 0, @""); return; }
  unsigned char *p = calloc((size_t)W * H, 4); CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
  CGContextRef cx = CGBitmapContextCreate(p, W, H, 8, W * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGContextDrawImage(cx, CGRectMake(0, 0, W, H), cg); CGContextRelease(cx); CGColorSpaceRelease(cs);
  for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) if (p[((size_t)y * W + x) * 4 + 3] > 4) {
    if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  if (x1 < 0) { free(p); push(it[@"key"], 0, 0, 0, @"empty formula"); return; }
  x0 = x0 > 0 ? x0 - 1 : 0; y0 = y0 > 0 ? y0 - 1 : 0; x1 = x1 + 1 < W ? x1 + 1 : x1; y1 = y1 + 1 < H ? y1 + 1 : y1;
  int w = x1 - x0 + 1, h = y1 - y0 + 1; unsigned char *o = malloc((size_t)w * h * 4);
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
    unsigned char *s = p + ((size_t)(y + y0) * W + x + x0) * 4, *d = o + ((size_t)y * w + x) * 4;
    for (int c = 0; c < 3; c++) d[c] = s[3] ? (unsigned char)(s[c] * 255 / s[3] > 255 ? 255 : s[c] * 255 / s[3]) : 0;
    d[3] = s[3]; }
  free(p);
  ideil_imgmem_put([it[@"key"] UTF8String], o, w, h, (float)([q[@"base"] doubleValue] * k - y0), k);
  push(it[@"key"], 1, w / k, h / k, @""); }
static void batch(void); static void shoot(NSArray *items, NSArray *rects, float k) {  /* the batch's snapshots at once */
  __block NSUInteger left = items.count;
  void (^done)(void) = ^{ if (--left == 0) { g_busy = NO; batch(); } };
  if (!left) { g_busy = NO; batch(); return; }
  for (NSUInteger i = 0; i < items.count; i++) {
    NSDictionary *it = items[i], *q = i < rects.count ? rects[i] : nil; NSString *err = q ? q[@"err"] : @"";
    if (!q || err.length) { push(it[@"key"], 0, 0, 0, err); done(); continue; }
    WKSnapshotConfiguration *c = [WKSnapshotConfiguration new]; c.afterScreenUpdates = YES;
    c.rect = NSMakeRect([q[@"x"] doubleValue], [q[@"y"] doubleValue], [q[@"w"] doubleValue], [q[@"h"] doubleValue]);
    c.snapshotWidth = @(c.rect.size.width * k / ideil_gui_wk_div(NSScreen.mainScreen.backingScaleFactor));  /* T0 */
    [g_v takeSnapshotWithConfiguration:c completionHandler:^(NSImage *img, NSError *e) {
      @autoreleasepool { store(it, q, img, k); } done(); }]; } }
static void batch(void) {
  if (g_busy || g_state != 2 || !g_queue.count) return;
  NSRange r = NSMakeRange(0, MIN((NSUInteger)16, g_queue.count)); NSArray *items = [g_queue subarrayWithRange:r];
  [g_queue removeObjectsInRange:r]; g_busy = YES; float k = scaleNow();
  [g_v callAsyncJavaScript:@"return await ideilRender(items)" arguments:@{@"items": items} inFrame:nil
    inContentWorld:WKContentWorld.pageWorld completionHandler:^(id rects, NSError *e) {
    shoot(items, [rects isKindOfClass:NSArray.class] ? rects : @[], k); }]; }
static void fail(void) {  /* no page: every formula stays a placeholder (ok 0, no message) */
  g_state = 3; g_busy = NO; for (NSDictionary *it in g_queue) push(it[@"key"], 0, 0, 0, @""); [g_queue removeAllObjects]; }
@interface IdeilMathNav : NSObject <WKNavigationDelegate> @end
@implementation IdeilMathNav
- (void)webView:(WKWebView *)v didFinishNavigation:(WKNavigation *)n { g_state = 2; batch(); }
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e { fail(); }
- (void)webView:(WKWebView *)v didFailNavigation:(WKNavigation *)n withError:(NSError *)e { fail(); }
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)v { fail(); }
@end
static IdeilMathNav *g_nav;  /* Load `dir`/page.html (once); 0 when the page is missing. */
LEAN_EXPORT lean_obj_res ideil_gui_math_init(b_lean_obj_arg dir, lean_obj_arg w) {
  NSString *p = [@(lean_string_cstr(dir)) stringByAppendingPathComponent:@"page.html"]; __block int ok = 0;
  ideil_gui_on_main(^{ @autoreleasepool {
    if (g_v) { ok = g_state != 3; return; }
    if (![NSFileManager.defaultManager fileExistsAtPath:p]) return;
    g_queue = [NSMutableArray array]; g_res = [NSMutableArray array]; g_nav = [IdeilMathNav new];
    WKWebViewConfiguration *c = [WKWebViewConfiguration new]; c.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    g_v = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 2400, 6000) configuration:c];
    [g_v setValue:@NO forKey:@"drawsBackground"]; g_v.navigationDelegate = g_nav; g_state = 1; ok = 1; ideil_gui_wk_scale((__bridge void *)g_v);  /* T0 */
    NSURL *u = [NSURL fileURLWithPath:p]; [g_v loadFileURL:u allowingReadAccessToURL:u.URLByDeletingLastPathComponent]; }});
  return lean_io_result_mk_ok(lean_box(ok)); }
/* Queue a formula (a key already cached answers at once); `rgba` 0xRRGGBBAA, `size` CSS px = points. */
LEAN_EXPORT lean_obj_res ideil_gui_math_render(b_lean_obj_arg key, b_lean_obj_arg tex, uint8_t display, uint32_t size,
    uint32_t rgba, lean_obj_arg w) {
  NSString *k = @(lean_string_cstr(key)), *t = @(lean_string_cstr(tex));
  ideil_gui_on_main(^{ @autoreleasepool { int iw, ih; float sc;
    if (!g_v) return; if (g_state == 3) { push(k, 0, 0, 0, @""); return; }
    if (ideil_imgmem_info(k.UTF8String, &iw, &ih, &sc)) { push(k, 1, iw / sc, ih / sc, @""); return; }
    NSString *col = [NSString stringWithFormat:@"rgba(%u,%u,%u,%.3f)", rgba >> 24, (rgba >> 16) & 255, (rgba >> 8) & 255, (rgba & 255) / 255.0];
    [g_queue addObject:@{@"key": k, @"tex": t, @"display": @(display != 0), @"size": @(size), @"color": col}]; batch(); }});
  return lean_io_result_mk_ok(lean_box(0)); }
/* The result lines since the last call. */
LEAN_EXPORT lean_obj_res ideil_gui_math_poll(lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array();
  ideil_gui_on_main(^{ for (NSString *l in g_res) a = lean_array_push(a, lean_mk_string(l.UTF8String)); [g_res removeAllObjects]; });
  return lean_io_result_mk_ok(a); }
#endif
