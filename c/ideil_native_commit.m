/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's committed text (insertText:replacementRange:, and the marked text that a click, a key with
 * Command or the focus going commits: c/ideil_native_mark.m). The text is converted to code points first; then
 * the composition, if one is open, ends, and one message goes to the queue (c/ideil_native_text.c): an erase
 * message when the text replaces code points before the caret, then its code points, and outside a key event
 * each line break and tab as typed text (dictation's "new line": the editor breaks the line with its indent
 * rule; c/ideil_native_text.c). Each code point sent, break and erase is one of the view's text messages
 * (c/ideil_native_doc.m). An empty text over a range sends the erase alone, as NSTextView deletes. Text without
 * a UTF-32 form (a lone surrogate), or non-empty text of which nothing is sent, is refused: nothing sent or
 * erased, the view's copy kept, a beep (also for a commit with no room in the queue; not from a background
 * instance, which no user sees). A key's own text (no range, inside its key event; the only text that keeps
 * Control or Command, c/ideil_native_mark.m) is the key's: its word acts, nothing is refused.
 * Main thread. Objective-C (ARC): NSString and NSBeep are AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
/* Text s committed with modifiers m over the replacement range r; key: the view has a key event (a break is
 * then the key's, and text without a range is the key's own). See the header. */
void ideil_native_commit(NSString *s, NSRange r, uint32_t m, double ts, int key) {
  NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];  /* nil: a lone surrogate */
  size_t n = d.length / 4, c = ideil_native_kept(d.bytes, n, m), b = key ? 0 : ideil_native_breaks(d.bytes, n, m);
  int bad = s.length && !c && !b, own = key && r.location == NSNotFound;  /* bad: nothing to send */
  unsigned k = !bad && (c || b || r.location != NSNotFound) ? ideil_native_replaced(r, s, c + b) : 0;
  if (b) ideil_native_newline(s);  /* the copy is the text after the last break */
  ideil_native_mark_end(); int ok = ideil_native_text(d.bytes, n, k, m, !key, ts);
  if (bad ? d && own : ok) return;  /* sent, or the key's own text */
  ideil_native_refuse(s.length, k, !bad ? "room" : d ? "filter" : "convert"); if (!ideil_gui_background()) NSBeep();
}
#endif
