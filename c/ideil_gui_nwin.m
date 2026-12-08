/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The GUI's window on the native view and Metal: the window calls of IdeilGui.Native. The window opens with the Metal
 * backend's layer (set before it opens), a minimum of 640 x 420 points, centred; in a background instance
 * (IDEIL_GUI_BACKGROUND=1) it is the hidden window, which c/ideil_gui_bg.m parks. IDEIL_GUI_SCALE=1 gives it
 * a backing store of one pixel a point. The keys come from the view's
 * queue (c/ideil_native_queue.c), whose words carry their own modifiers; the close button, the poll, the
 * title and the size are the native window's; the display's refresh rate is NSScreen's; a size or scale
 * change calls the live-resize hook. The mouse, the clipboard and the pointer are c/ideil_gui_ninput.m's.
 * Every call runs on the main thread via MAIN (c/ideil_gui_main.c). Objective-C (ARC): NSWindow and
 * NSScreen are AppKit API. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_gui.h"
#include "ideil_native.h"
#include "ideil_r_metal.h"
int ideil_gui_background(void);  /* c/ideil_gui_bg.m (the product: c/ideil_gui_nohooks.c) */
void ideil_gui_trace_clock(void);  /* c/ideil_gui_trace.c */
void ideil_gui_pace_closing(void);  /* c/ideil_gui_refresh.c: the display link stops, and draws no trace */
static NSWindow *win(void) { return (__bridge NSWindow *)ideil_native_window(); }
void *ideil_gui_nswindow(void) { return ideil_native_window(); }  /* the editor window (an NSWindow) */
/* Window of cols x rows cells of cw x ch points; the editor font `font` at fs points x the DPI scale. */
LEAN_EXPORT lean_obj_res ideil_gui_init(uint32_t cols, uint32_t rows, uint32_t cw, uint32_t ch,
    uint32_t fs, b_lean_obj_arg title, b_lean_obj_arg font, lean_obj_arg w) {
  const char *sc = getenv("IDEIL_GUI_SCALE"); int hi = !(sc && sc[0] == '1' && !sc[1]);  /* =1: a 1x backing store */
  const char *t = lean_string_cstr(title), *f = lean_string_cstr(font); __block int ok = 0;
  MAIN(ideil_native_set_layer_maker(ideil_r_metal_layer);
    ok = ideil_native_window_open((int)(cols * cw), (int)(rows * ch), t, ideil_gui_background());
    if (ok) { win().contentMinSize = NSMakeSize(640, 420); if (!ideil_gui_background()) [win() center];
      ideil_r_metal_view((__bridge void *)win().contentView, hi);
      ideil_gui_inject_start(); ideil_gui_wheel_inject_start(); ideil_gui_live_hook(); ideil_gui_trace_clock();
      ideil_r_init(); ideil_gui_cocoa_activate(); ideil_gui_title_unify(); ideil_gui_cells_init(cw, ch, fs, f); });
  if (!ok) return lean_io_result_mk_error(lean_mk_io_user_error(lean_mk_string("the native window did not open")));
  return lean_io_result_mk_ok(lean_box(0));
}
/* The key and text words since the last call (IdeilGui.Keys), each with its event's modifiers. */
LEAN_EXPORT lean_obj_res ideil_gui_poll(lean_obj_arg w) {
  __block lean_object *a = lean_mk_empty_array();
  MAIN(a = ideil_native_drain_keys(a););
  return lean_io_result_mk_ok(a);
}
LEAN_EXPORT lean_obj_res ideil_gui_should_close(lean_obj_arg w) {  /* the close button was pressed (read once) */
  uint32_t o[8] = {0}, *q = o; MAIN(ideil_native_state(q);); return lean_io_result_mk_ok(lean_box(o[4] ? 1 : 0));
}
LEAN_EXPORT lean_obj_res ideil_gui_activate(lean_obj_arg w) {  /* the app in front (never in a background instance) */
  MAIN(ideil_gui_cocoa_activate();); return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_close(lean_obj_arg w) {  /* the link stopped, every texture unloaded, the window closed */
  MAIN(ideil_gui_pace_closing(); ideil_gui_unload(); ideil_native_close(););
  return lean_io_result_mk_ok(lean_box(0));
}
/* The window's display's top refresh rate in Hz (0 when unknown). */
int ideil_gui_display_hz(void) { NSScreen *s = win().screen ?: NSScreen.mainScreen; return s ? (int)s.maximumFramesPerSecond : 0; }
/* The event poll: every queued event to the window and its view (a live resize runs inside it). */
LEAN_EXPORT lean_obj_res ideil_gui_poll_events(lean_obj_arg w) {
  MAIN(ideil_gui_stamp_poll(); ideil_gui_in_poll = 1; ideil_native_pump(); ideil_gui_in_poll = 0;);
  return lean_io_result_mk_ok(lean_box(0));
}
void ideil_gui_live_attach(void (*fn)(void)) { ideil_native_set_resized(fn); }  /* after each size or scale change */
void ideil_gui_window_resize(int w, int h) { ideil_native_resize(w, h, 0); }  /* the content to w x h points */
/* The key map from Lean (IdeilGui.NativeKeys.encode): the view's key presses become key words through it. */
LEAN_EXPORT lean_obj_res ideil_gui_set_keys(b_lean_obj_arg b, lean_obj_arg w) {
  MAIN(ideil_native_set_map(lean_sarray_cptr(b), lean_sarray_size(b)););
  return lean_io_result_mk_ok(lean_box(0));
}
LEAN_EXPORT lean_obj_res ideil_gui_set_title(b_lean_obj_arg title, lean_obj_arg w) {  /* the window's title */
  NSString *t = @(lean_string_cstr(title));
  MAIN(win().title = t;);
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
