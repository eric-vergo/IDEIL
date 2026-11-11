/* IDEiL GUI idle wait (F-2, QA6-207), linked only into ideil-gui. Under 100 lines; see
 * docs/PURITY.md. When nothing changed, IdeilGui.Loop skips the frame (no BeginDrawing /
 * EndDrawing, so raylib neither swaps nor polls) and waits here instead: on the main thread,
 * for at most `ms`, until a Cocoa event is queued. The event is only peeked (dequeue:NO):
 * raylib's PollInputEvents, in the EndDrawing of the frame the loop then runs, takes it, so its
 * pressed/released edges and key queues work as before. Also the window appearance (F). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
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
/* F-1 (QA7-101): make a running peek return now (any thread; GLFW ignores the event). */
void ideil_gui_wake(void) {
  [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
    modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
}
/* F (QA6-112): the title bar follows the theme: NSApp's appearance Aqua (light) / DarkAqua. */
LEAN_EXPORT lean_obj_res ideil_gui_set_appearance(uint8_t light, lean_obj_arg w) {
  ideil_gui_on_main(^{
    NSApp.appearance = [NSAppearance appearanceNamed:light ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
  });
  return lean_io_result_mk_ok(lean_box(0));
}
#endif
