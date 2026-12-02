/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's calls from Lean (IdeilGui.NativeView): open the window with Lean's key map, poll its
 * events, drain the packed words and the arrival stamps, read its state, set its title and size, close it,
 * name the keyboard layout, decode an image. Each call runs on the main thread through ideil_gui_on_main (c/ideil_gui_main.c), as the
 * GUI's calls do; Lean objects are made and freed on the calling thread only where the main thread waits.
 * Objective-C (ARC): the calls reach AppKit objects. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#include <stdlib.h>
#include <string.h>
#include "ideil_native.h"
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c: run b on the main thread, wait for it */
/* Open the window (w x h points, title, hidden: 1 for the test's hidden window) after taking the key map. */
LEAN_EXPORT lean_obj_res ideil_native_open_window(uint32_t w, uint32_t h, b_lean_obj_arg title, uint8_t hidden,
    b_lean_obj_arg keys, lean_obj_arg world) {
  __block int ok = 0; const char *t = lean_string_cstr(title);
  ideil_native_set_map(lean_sarray_cptr(keys), lean_sarray_size(keys));
  ideil_gui_on_main(^{ ok = ideil_native_window_open((int)w, (int)h, t, hidden); });
  return lean_io_result_mk_ok(lean_box(ok));
}
/* The event poll: every queued event dispatched to the window and its view. */
LEAN_EXPORT lean_obj_res ideil_native_poll(lean_obj_arg world) {
  ideil_gui_on_main(^{ ideil_native_pump(); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The key and text words since the last call (IdeilGui.Keys). */
LEAN_EXPORT lean_obj_res ideil_native_keys(lean_obj_arg world) {
  __block lean_object *a = lean_mk_empty_array();
  ideil_gui_on_main(^{ a = ideil_native_drain_keys(a); });
  return lean_io_result_mk_ok(a);
}
/* The mouse words since the last call (IdeilGui.Mouse), in canvas pixels (points x the backing scale). */
LEAN_EXPORT lean_obj_res ideil_native_mouse(lean_obj_arg world) {
  __block lean_object *a = lean_mk_empty_array();
  ideil_gui_on_main(^{ NSWindow *w = (__bridge NSWindow *)ideil_native_window();
    a = ideil_native_drain_mouse(a, w ? w.backingScaleFactor : 1); });
  return lean_io_result_mk_ok(a);
}
/* The arrival stamps since the last call: the first event's time on the trace clock, the count, the wheels. */
LEAN_EXPORT lean_obj_res ideil_native_stamps(lean_obj_arg world) {
  __block lean_object *a = lean_mk_empty_array();
  ideil_gui_on_main(^{ a = ideil_native_drain_stamps(a); });
  return lean_io_result_mk_ok(a);
}
/* The window's state (ideil_native_state's eight values). */
LEAN_EXPORT lean_obj_res ideil_native_window_state(lean_obj_arg world) {
  uint32_t o[8] = {0}, *q = o;
  ideil_gui_on_main(^{ ideil_native_state(q); });
  lean_object *a = lean_mk_empty_array();
  for (int i = 0; i < 8; i++) a = lean_array_push(a, lean_box_uint32(o[i]));
  return lean_io_result_mk_ok(a);
}
/* The window's title. */
LEAN_EXPORT lean_obj_res ideil_native_set_title(b_lean_obj_arg title, lean_obj_arg world) {
  NSString *t = @(lean_string_cstr(title));
  ideil_gui_on_main(^{ NSWindow *w = (__bridge NSWindow *)ideil_native_window(); w.title = t; });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The content to w x h points (the minimum size still holds), the top-left corner kept. */
LEAN_EXPORT lean_obj_res ideil_native_set_size(uint32_t w, uint32_t h, lean_obj_arg world) {
  ideil_gui_on_main(^{ NSWindow *x = (__bridge NSWindow *)ideil_native_window(); if (!x) return;
    NSRect f = x.frame, c = [x contentRectForFrameRect:f];
    NSSize s = NSMakeSize(MAX(w, x.contentMinSize.width), MAX(h, x.contentMinSize.height));
    NSRect n = [x frameRectForContentRect:NSMakeRect(c.origin.x, NSMaxY(c) - s.height, s.width, s.height)];
    [x setFrame:n display:YES]; });
  return lean_io_result_mk_ok(lean_box(0));
}
/* Close the window. */
LEAN_EXPORT lean_obj_res ideil_native_close_window(lean_obj_arg world) {
  ideil_gui_on_main(^{ ideil_native_close(); });
  return lean_io_result_mk_ok(lean_box(0));
}
/* The id of the keyboard layout in use ("com.apple.keylayout.US"): what a key without text brings. */
LEAN_EXPORT lean_obj_res ideil_native_layout(lean_obj_arg world) {
  __block NSString *name = @"";
  ideil_gui_on_main(^{ TISInputSourceRef s = TISCopyCurrentKeyboardLayoutInputSource();
    if (s) { name = [(__bridge NSString *)TISGetInputSourceProperty(s, kTISPropertyInputSourceID) copy]; CFRelease(s); } });
  return lean_io_result_mk_ok(lean_mk_string(name.UTF8String ?: ""));
}
/* An image file's bytes decoded (any thread): some (width, height, RGBA8 straight alpha), none if not. */
LEAN_EXPORT lean_obj_res ideil_native_decode_image(b_lean_obj_arg bytes, lean_obj_arg world) {
  unsigned char *px = NULL; int w = 0, h = 0;
  if (!ideil_native_decode(lean_sarray_cptr(bytes), lean_sarray_size(bytes), &px, &w, &h))
    return lean_io_result_mk_ok(lean_box(0));
  lean_object *b = lean_alloc_sarray(1, (size_t)w * h * 4, (size_t)w * h * 4);
  memcpy(lean_sarray_cptr(b), px, (size_t)w * h * 4); free(px);
  lean_object *p = lean_alloc_ctor(0, 2, 0), *q = lean_alloc_ctor(0, 2, 0), *s = lean_alloc_ctor(1, 1, 0);
  lean_ctor_set(q, 0, lean_box_uint32((uint32_t)h)); lean_ctor_set(q, 1, b);
  lean_ctor_set(p, 0, lean_box_uint32((uint32_t)w)); lean_ctor_set(p, 1, q); lean_ctor_set(s, 0, p);
  return lean_io_result_mk_ok(s);
}
#endif
