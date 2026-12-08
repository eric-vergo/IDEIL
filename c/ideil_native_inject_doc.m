/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * What the test program reads back from the native view's text input (the test executables only;
 * c/ideil_native_inject_ime.m makes the input method's calls): the document that the input method sees
 * (`doc`) and the count of the commits that the view refused (`refusals`). Each read runs on the main
 * thread, where the view lives. Nothing leaves the process.
 * Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
uint32_t ideil_native_refused(void);  /* c/ideil_native_text.c */
/* From Lean (the test program's `doc`): the document the input method sees, its selected range and its
 * marked range, as "<text>|<location>,<length>|<location>,<length>" (no marked text: -1,0). */
LEAN_EXPORT lean_obj_res ideil_native_test_doc(lean_obj_arg world) {
  __block NSString *d = @"";
  ideil_gui_on_main(^{
    NSView<NSTextInputClient> *v = ((__bridge NSWindow *)ideil_native_window()).contentView;
    NSRange s = v.selectedRange, m = v.markedRange;
    NSString *t = [v attributedSubstringForProposedRange:NSMakeRange(0, 1u << 20) actualRange:NULL].string ?: @"";
    d = [NSString stringWithFormat:@"%@|%lu,%lu|%ld,%lu", t, (unsigned long)s.location, (unsigned long)s.length,
      m.location == NSNotFound ? -1L : (long)m.location, (unsigned long)m.length];
  });
  return lean_io_result_mk_ok(lean_mk_string(d.UTF8String ?: "(not UTF-8)"));
}
/* From Lean (the test program's `refusals`): the count of the commits that the view refused. */
LEAN_EXPORT lean_obj_res ideil_native_test_refused(lean_obj_arg world) {
  __block uint32_t n = 0;
  ideil_gui_on_main(^{ n = ideil_native_refused(); });
  return lean_io_result_mk_ok(lean_box_uint32(n));
}
#endif
