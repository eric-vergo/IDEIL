/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * The GUI's idle wait: when nothing changed, IdeilGui.Loop skips the frame (no BeginDrawing / EndDrawing,
 * so raylib neither swaps nor polls) and waits here, on the main thread, up to `ms` for a Cocoa event. The
 * event is only peeked (dequeue:NO), so raylib's next PollInputEvents takes it with its edges intact. Also
 * the wake-up and the window appearance. Objective-C (ARC): the AppKit event queue has no C or Lean API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
/* 1 when an event is waiting (the caller runs a full frame next), 0 after the timeout. */
LEAN_EXPORT lean_obj_res ideil_gui_idle(uint32_t ms, lean_obj_arg w) {
  __block int woke = 0;
  ideil_gui_on_main(^{
    NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny
                                    untilDate:[NSDate dateWithTimeIntervalSinceNow:ms / 1000.0]
                                       inMode:NSDefaultRunLoopMode
                                      dequeue:NO];
    woke = e != nil;
  });
  return lean_io_result_mk_ok(lean_box(woke));
}
/* Make a running peek return now (any thread; GLFW ignores the application-defined event). */
void ideil_gui_wake(void) {
  [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
    modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
/* The title bar follows the theme: NSApp's appearance Aqua (light) / DarkAqua; main thread via MAIN. */
LEAN_EXPORT lean_obj_res ideil_gui_set_appearance(uint8_t light, lean_obj_arg w) {
  ideil_gui_on_main(^{
    NSApp.appearance = [NSAppearance appearanceNamed:light ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
  });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
