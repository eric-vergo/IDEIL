/* IDEiL web tabs, part 2 (round 5 B8), ideil-gui only. Objective-C, ARC, under 100 lines; docs/PURITY.md.
 * Detach: the tab's WKWebView (c/ideil_gui_webview.m), in its host view, moves into its own NSWindow
 * ("ideil.webtab", a 24-pt strip ◀ ▶ ⟳ Lean Dock over it; page state kept); Dock pushes "dock id", Lean
 * answers with ideil_gui_webview_dock (the host goes back into the main window at the next show);
 * the red button / Cmd-W push "closed id". Close: the view and its window go. Snapshot: the page as a PNG
 * (takeSnapshotWithConfiguration; the Lean thread spins the main run loop until it is written). Pump:
 * the viewer mode's event loop (`ideil-gui --viewer`: no raylib window). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));
void ideil_webview_push(NSString *kind, long i, NSString *arg);
NSWindow *ideil_webview_main(void);
WKWebView *ideil_webview_get(long i);
WKWebView *ideil_webview_make(long i, NSString *u);
NSView *ideil_webview_host(long i);
void ideil_webview_forget(long i);
static NSMutableDictionary<NSNumber *, NSWindow *> *g_wins;
@interface IdeilTabWin : NSObject <NSWindowDelegate> @property long tab; @end
@implementation IdeilTabWin
- (void)windowWillClose:(NSNotification *)n { if (self.tab) ideil_webview_push(@"closed", self.tab, @""); }
- (void)dock:(id)s { ideil_webview_push(@"dock", self.tab, @""); }
- (void)lean:(id)s { ideil_webview_push(@"jump", self.tab, ideil_webview_get(self.tab).URL.absoluteString); }
@end
static NSMutableArray *g_dels;
static void drop(long i) {  /* close the tab's window without a "closed" event */
  NSWindow *w = g_wins[@(i)]; if (!w) return;
  ((IdeilTabWin *)w.delegate).tab = 0; [w orderOut:nil]; [g_wins removeObjectForKey:@(i)];
  NSWindow *m = ideil_webview_main(); if (m) [m makeKeyAndOrderFront:nil]; }
LEAN_EXPORT lean_obj_res ideil_gui_webview_detach(uint32_t i, b_lean_obj_arg title, b_lean_obj_arg url, lean_obj_arg wo) {
  NSString *t = @(lean_string_cstr(title)), *u = @(lean_string_cstr(url));
  ideil_gui_on_main(^{ @autoreleasepool {
    if (!g_wins) { g_wins = [NSMutableDictionary dictionary]; g_dels = [NSMutableArray array]; }
    if (g_wins[@(i)]) { [g_wins[@(i)] makeKeyAndOrderFront:nil]; return; }
    WKWebView *v = ideil_webview_make(i, u); NSWindow *m = ideil_webview_main(); NSView *o = ideil_webview_host(i);
    NSRect f = m ? m.frame : NSMakeRect(120, 120, 1000, 760);
    NSRect r = NSMakeRect(f.origin.x + 40, f.origin.y - 40, MAX(f.size.width * 0.7, 640), MAX(f.size.height * 0.85, 480));
    NSWindow *w = [[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
      NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = NO; w.identifier = @"ideil.webtab"; w.title = t.length ? t : @"Web";
    IdeilTabWin *d = [IdeilTabWin new]; d.tab = i; w.delegate = d; [g_dels addObject:d];
    NSView *cv = w.contentView; NSSize b = cv.bounds.size;
    [o removeFromSuperview]; o.hidden = NO; o.frame = NSMakeRect(0, 0, b.width, b.height - 24);
    o.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; [cv addSubview:o];
    NSArray<NSString *> *ts = @[@"◀", @"▶", @"⟳", @"Lean", @"Dock"];
    SEL sel[5] = {@selector(goBack:), @selector(goForward:), @selector(reload:), @selector(lean:), @selector(dock:)}; CGFloat bx = 6;
    for (int k = 0; k < (m ? 5 : 4); k++) {  /* the viewer (no main window) has no Dock */
      NSButton *bt = [NSButton buttonWithTitle:ts[k] target:k < 3 ? (id)v : d action:sel[k]];
      bt.controlSize = NSControlSizeSmall; [bt sizeToFit];
      bt.frame = NSMakeRect(bx, b.height - 22, MAX(bt.frame.size.width, 32), 20);
      bt.autoresizingMask = NSViewMinYMargin; bx += bt.frame.size.width + 4; [cv addSubview:bt];
    }
    g_wins[@(i)] = w; [NSApp activateIgnoringOtherApps:YES]; [w makeKeyAndOrderFront:nil]; [w makeFirstResponder:v];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_dock(uint32_t i, lean_obj_arg wo) {
  ideil_gui_on_main(^{ NSView *o = ideil_webview_host(i); [o removeFromSuperview]; o.hidden = YES; drop(i); });
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_webview_close(uint32_t i, lean_obj_arg wo) {
  ideil_gui_on_main(^{ drop(i); ideil_webview_forget(i); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The page of tab i as a PNG at `path` (point size; 1 = written). Waits at most 3 s. */
LEAN_EXPORT lean_obj_res ideil_gui_webview_snapshot(uint32_t i, b_lean_obj_arg path, lean_obj_arg wo) {
  NSString *p = @(lean_string_cstr(path)); __block int st = 0;  /* 0 waiting, 1 ok, 2 failed */
  ideil_gui_on_main(^{ WKWebView *v = ideil_webview_get(i); if (!v || v.hidden) { st = 2; return; }
    WKSnapshotConfiguration *c = [WKSnapshotConfiguration new]; c.snapshotWidth = @(v.bounds.size.width);
    [v takeSnapshotWithConfiguration:c completionHandler:^(NSImage *img, NSError *e) {
      NSBitmapImageRep *r = img ? [[NSBitmapImageRep alloc] initWithData:img.TIFFRepresentation] : nil;
      NSData *d = [r representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
      st = d && [d writeToFile:p atomically:YES] ? 1 : 2; }]; });
  for (int k = 0; k < 300 && st == 0; k++)
    ideil_gui_on_main(^{ [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]]; });
  return lean_io_result_mk_ok(lean_box(st == 1));
}
/* Viewer mode: run the Cocoa event loop for `ms` (events dequeued and sent). */
LEAN_EXPORT lean_obj_res ideil_gui_webview_pump(uint32_t ms, lean_obj_arg wo) {
  ideil_gui_on_main(^{ @autoreleasepool {
    static BOOL started; if (!started) { [NSApplication sharedApplication];
      [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; [NSApp finishLaunching]; started = YES; }
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:ms / 1000.0]; NSEvent *e;
    while ((e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until inMode:NSDefaultRunLoopMode dequeue:YES]))
      [NSApp sendEvent:e];
  }});
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
