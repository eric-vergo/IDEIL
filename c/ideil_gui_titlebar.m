/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The unified title bar (unless IDEIL_TITLEBAR=native): a full-size content view under a transparent,
 * title-less title bar, so the GLFW view draws IDEiL's 32 point title row and the traffic lights sit centred
 * over its left end. A local monitor takes presses in the top 32 points first: in AppKit's resize margin
 * (where the frame view's own hit test returns the frame view), on an IDEiL control (the rectangles Lean
 * sends) or a traffic light the press goes on as usual (a resize, a press); elsewhere it drags the window
 * and a double press zooms or minimises (the user's setting). No inset in full screen. Main thread.
 * Objective-C (ARC): NSWindow style masks, standard buttons and event monitors are AppKit API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
#include <stdio.h>
#define ROW 32.0
#define NRECT 32
static NSWindow *g_win; static int g_on = 0, g_n = 0;
static NSRect g_nodrag[NRECT];
static void place(void) {  /* the traffic lights centred in the 32 point row */
  NSButton *b[3] = {[g_win standardWindowButton:NSWindowCloseButton],
    [g_win standardWindowButton:NSWindowMiniaturizeButton], [g_win standardWindowButton:NSWindowZoomButton]};
  if (!b[0] || (g_win.styleMask & NSWindowStyleMaskFullScreen)) return;
  NSView *bar = b[0].superview; CGFloat H = bar.frame.size.height;
  for (int i = 0; i < 3; i++) if (b[i]) {
    NSRect f = b[i].frame; CGFloat y = H - ROW / 2 - f.size.height / 2;
    if (bar.isFlipped) y = ROW / 2 - f.size.height / 2;
    [b[i] setFrameOrigin:NSMakePoint(17 + 23 * i - f.size.width / 2, y)];  /* centres 17, 40, 63 (VS Code) */
  }
}
static int nodrag(NSPoint p, NSEvent *ev) {  /* 1: p (top-left origin points) is a control or a light */
  for (int i = 0; i < g_n; i++) if (NSPointInRect(p, g_nodrag[i])) return 1;
  for (NSUInteger k = NSWindowCloseButton; k <= NSWindowZoomButton; k++) { NSButton *b = [g_win standardWindowButton:k];
    if (b && !b.hidden && NSPointInRect([b convertPoint:ev.locationInWindow fromView:nil], b.bounds)) return 1; }
  return 0;
}
static void logged(NSPoint p, const char *what) {  /* IDEIL_GUI_LIVE_LOG=1: the title row's decision */
  const char *e = getenv("IDEIL_GUI_LIVE_LOG"); if (e && e[0] == '1') fprintf(stderr, "title press %.0f %.0f %s\n", p.x, p.y, what); }
/* After InitWindow (main thread): 1 when the title bar was unified. */
int ideil_gui_title_unify(void) {
  const char *e = getenv("IDEIL_TITLEBAR");
  if (e && strcmp(e, "native") == 0) return 0;
  g_win = IDEIL_NSWINDOW();
  if (!g_win) return 0;
  NSRect fr = g_win.frame;
  g_win.styleMask |= NSWindowStyleMaskFullSizeContentView;
  g_win.titlebarAppearsTransparent = YES; g_win.titleVisibility = NSWindowTitleHidden;
  [g_win setFrame:fr display:YES];
  NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
  for (NSString *n in @[NSWindowDidResizeNotification, NSWindowDidExitFullScreenNotification,
       NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification])
    [nc addObserverForName:n object:g_win queue:nil usingBlock:^(NSNotification *x) { place(); }];
  [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *ev) {
    if (ev.window != g_win || (g_win.styleMask & NSWindowStyleMaskFullScreen)) return ev;
    NSView *v = g_win.contentView, *fv = v.superview; NSPoint p = [v convertPoint:ev.locationInWindow fromView:nil];
    if (!v.isFlipped) p.y = v.bounds.size.height - p.y;
    if (p.y >= ROW || p.y < 0) return ev;
    /* AppKit's resize margin, as AppKit draws it: the frame view's hit test claims the point for itself */
    if (fv && [fv hitTest:ev.locationInWindow] == fv) { logged(p, "margin"); return ev; }
    if (nodrag(p, ev)) { logged(p, "control"); return ev; }
    logged(p, ev.clickCount == 2 ? "double" : "drag");
    if (ev.clickCount == 2) {
      NSString *a = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleActionOnDoubleClick"];
      if ([a isEqualToString:@"Minimize"]) [g_win performMiniaturize:nil];
      else if (![a isEqualToString:@"None"]) [g_win performZoom:nil];
      return nil;
    }
    [g_win performWindowDragWithEvent:ev];
    return nil;
  }];
  place(); g_on = 1; return 1;
}
/* The title row's left inset for the traffic lights (points; 0: none, or full screen). */
LEAN_EXPORT lean_obj_res ideil_gui_title_inset(lean_obj_arg w) {
  __block uint32_t r = 0;
  ideil_gui_on_main(^{ if (g_on && !(g_win.styleMask & NSWindowStyleMaskFullScreen)) r = 80; });
  return lean_io_result_mk_ok(lean_box_uint32(r));
}
/* Whether the window is the key window (VS Code's inactive title bar colours when it is not). A
 * scripted run (IDEIL_GUI_SCRIPT) counts as focused, for deterministic shots, unless
 * IDEIL_GUI_UNFOCUSED=1 asks for the inactive look. */
LEAN_EXPORT lean_obj_res ideil_gui_window_focused(lean_obj_arg w) {
  __block int r = 1; const char *sc = getenv("IDEIL_GUI_SCRIPT"), *uf = getenv("IDEIL_GUI_UNFOCUSED");
  if (uf && uf[0] == '1') return lean_io_result_mk_ok(lean_box(0));
  if (sc && sc[0]) return lean_io_result_mk_ok(lean_box(1));
  ideil_gui_on_main(^{ NSWindow *x = IDEIL_NSWINDOW(); if (x) r = x.isKeyWindow; });
  return lean_io_result_mk_ok(lean_box(r));
}
/* The IDEiL controls in the title row: `a` holds x y w h (points) per rectangle. */
LEAN_EXPORT lean_obj_res ideil_gui_title_nodrag(b_lean_obj_arg a, lean_obj_arg w) {
  size_t n = lean_array_size(a) / 4; if (n > NRECT) n = NRECT;
  NSRect *rs = malloc(sizeof(NSRect) * (n ? n : 1));
  for (size_t i = 0; i < n; i++) {
    double v[4]; for (int j = 0; j < 4; j++) v[j] = (double)lean_unbox(lean_array_get_core(a, 4 * i + j));
    rs[i] = NSMakeRect(v[0], v[1], v[2], v[3]);
  }
  ideil_gui_on_main(^{ g_n = (int)n; memcpy(g_nodrag, rs, sizeof(NSRect) * n); });
  free(rs);
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
