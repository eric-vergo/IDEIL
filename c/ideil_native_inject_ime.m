/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Test input for the native view's text input (the test executables only; c/ideil_native_inject.m passes
 * the lines on): the calls an input method makes on the view (NSTextInputClient), one line each.
 *   mark <a> <n> <text> | unmark  marked text (UTF-16 units a..a+n selected), its commit
 *   markover <u> <text>           marked text, its end selected, in the place of the u UTF-16 units before
 *                                 the caret (a reconversion; press-and-hold marks the held letter so)
 *   commit <a> <n> [<text> [<c>]] committed text over the document's UTF-16 units a..a+n (a -1: no range)
 *   before [<text>]               the text before the caret that Lean sends (ideil_native_set_caret), the
 *                                 editor having taken each text message of the view
 *   took <n> [<text>]             the same, the editor having taken n text messages since Lean's last text
 *   moved [<text>]                the same as `before`, the caret having moved by other input (Lean counts
 *                                 the move as one message not taken: Ideil.UI.Composition.count)
 *   script <text>                 the next key's input method commits text, then sends insertNewline: back,
 *                                 as a dead key's accent then Return does (not AppKit's own handling)
 *   taken [<u> <text> [<c>]]      the next key's input method takes it and sends no command back: with text,
 *                                 it commits text over the u UTF-16 units before the caret, as press-and-hold's
 *                                 accent menu does on Return or a digit; without, it sends nothing (an arrow)
 * A text `u:<hex>,<hex>,...` is those UTF-16 units (a lone surrogate among them); a count c > 0 repeats the
 * text to c UTF-16 units (a commit longer than a line).
 * The document that the input method sees goes back to Lean (`doc`), and the count of the commits that the
 * view refused (`refusals`). Nothing leaves the process.
 * Objective-C (ARC): NSTextInputClient and the Objective-C runtime are AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ideil_native.h"
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
uint32_t ideil_native_owed(void), ideil_native_refused(void);  /* c/ideil_native_doc.m, c/ideil_native_text.c */
static NSString *g_script;  /* what the next key's input method commits (nil: AppKit's own handling) */
static long g_over = -1;  /* -1: then insertNewline: back; else the units before the caret that it replaces */
static uint32_t g_taken;  /* the count of taken text messages in Lean's last text */
static IMP g_appkit;  /* the interpretKeyEvents: that the view inherits (AppKit's) */
/* The view's interpretKeyEvents: once a script was set: the script, else AppKit's. */
static void scripted(id v, SEL c, NSArray *es) {
  NSString *t = g_script; long u = g_over; NSUInteger at = [v selectedRange].location; g_script = nil;
  if (!t) { ((void (*)(id, SEL, NSArray *))g_appkit)(v, c, es); return; }
  if (u < 0) { [v insertText:t replacementRange:NSMakeRange(NSNotFound, 0)]; [v doCommandBySelector:@selector(insertNewline:)]; }
  else if (t.length) [v insertText:t replacementRange:NSMakeRange(at - MIN((NSUInteger)u, at), MIN((NSUInteger)u, at))];
}
/* A line's text: `u:` and UTF-16 units in hex, else UTF-8; c > 0: repeated to c units. */
static NSString *text(const char *t, unsigned c) {
  NSMutableString *x = [NSMutableString string];
  if (!strncmp(t, "u:", 2)) for (char *e = (char *)t + 1; *e; ) {
    unichar u = (unichar)strtoul(e + 1, &e, 16); [x appendString:[NSString stringWithCharacters:&u length:1]]; }
  else [x appendString:@(t) ?: @""];
  while (c && x.length && x.length < c) [x appendString:[x copy]];
  return c && x.length > c ? [x substringToIndex:c] : x;
}
static id view(void) { return ((__bridge NSWindow *)ideil_native_window()).contentView; }  /* the native view */
/* One line (see the header); 1 when it was one. */
int ideil_native_inject_ime(const char *line) {
  unsigned a = 0, n = 0, c = 0; int s = 0, k = 0; char t[256] = "";
  if (sscanf(line, "mark %u %u %255s", &a, &n, t) == 3) k = 1; else if (!strncmp(line, "unmark", 6)) k = 2;
  else if (sscanf(line, "markover %u %255s", &a, t) == 2) k = 3;
  else if (sscanf(line, "commit %d %u %255s %u", &s, &n, t, &c) >= 2) k = 4;
  else if (!strncmp(line, "before", 6)) { sscanf(line, "before %255s", t); k = 5; }
  else if (sscanf(line, "took %u %255s", &n, t) >= 1) k = 7;
  else if (!strncmp(line, "moved", 5)) { sscanf(line, "moved %255s", t); k = 8; }
  else if (sscanf(line, "script %255s", t) == 1) k = 6;
  else if (!strncmp(line, "taken", 5)) { sscanf(line, "taken %u %255s %u", &a, t, &c); k = 9; } else return 0;
  NSString *x = text(t, c);
  ideil_gui_on_main(^{
    NSView<NSTextInputClient> *v = view(); NSUInteger c = v.selectedRange.location, u = MIN(a, c);
    if (k == 1) [v setMarkedText:x selectedRange:NSMakeRange(a, n) replacementRange:NSMakeRange(NSNotFound, 0)];
    if (k == 2) [v unmarkText];
    if (k == 3) [v setMarkedText:x selectedRange:NSMakeRange(x.length, 0) replacementRange:NSMakeRange(c - u, u)];
    if (k == 4) [v insertText:x replacementRange:s < 0 ? NSMakeRange(NSNotFound, 0) : NSMakeRange((NSUInteger)s, n)];
    if (k == 5 || k == 8) g_taken = ideil_native_owed() - (k == 8);
    if (k == 7) g_taken += n;
    if (k == 5 || k == 7 || k == 8) ideil_native_set_caret(0, 0, 1, 16, x.UTF8String, g_taken);
    if ((k == 6 || k == 9) && !g_appkit) {
      Method m = class_getInstanceMethod(IdeilView.class, @selector(interpretKeyEvents:));
      g_appkit = method_getImplementation(m);
      class_addMethod(IdeilView.class, @selector(interpretKeyEvents:), (IMP)scripted, method_getTypeEncoding(m));
    }
    if (k == 6 || k == 9) { g_script = x; g_over = k == 9 ? (long)a : -1; }
  });
  return 1;
}
/* From Lean (the test program's `doc`): the document the input method sees, its selected range and its
 * marked range, as "<text>|<location>,<length>|<location>,<length>" (no marked text: -1,0). */
LEAN_EXPORT lean_obj_res ideil_native_test_doc(lean_obj_arg world) {
  __block NSString *d = @"";
  ideil_gui_on_main(^{
    NSView<NSTextInputClient> *v = view(); NSRange s = v.selectedRange, m = v.markedRange;
    NSString *t = [v attributedSubstringForProposedRange:NSMakeRange(0, 1u << 20) actualRange:NULL].string ?: @"";
    d = [NSString stringWithFormat:@"%@|%lu,%lu|%ld,%lu", t, (unsigned long)s.location, (unsigned long)s.length,
      m.location == NSNotFound ? -1L : (long)m.location, (unsigned long)m.length];
  });
  return lean_io_result_mk_ok(lean_mk_string(d.UTF8String ?: "(not UTF-8)"));
}
/* From Lean (the test program's `refusals`): the count of the commits that the view refused. */
LEAN_EXPORT lean_obj_res ideil_native_test_refused(lean_obj_arg world) {
  __block uint32_t n = 0; ideil_gui_on_main(^{ n = ideil_native_refused(); }); return lean_io_result_mk_ok(lean_box_uint32(n)); }
#endif
