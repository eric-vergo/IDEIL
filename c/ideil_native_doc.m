/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's copy of the text before the caret, its count rule and the candidate rectangle; the input method's
 * answers from it are in c/ideil_native_answers.m. The view holds no document; Lean
 * sends, with the candidate window's rectangle, the caret line's text before the caret (at most 64 code points;
 * empty where the caret is not the editor's). The input method sees a document made of that text, then the marked
 * text (c/ideil_native_mark.m): the caret is at its end, the marked range after it. A replacement range that starts
 * in that text and reaches the caret (a start on the second half of a surrogate pair moves to its first half)
 * covers code points before the caret: committed text replaces them ("erase k code points before the caret",
 * press-and-hold: `e` held, then `é` chosen); marked text takes their place until it is committed (then they are
 * erased) or ends (then they stay). A range that ends before the caret is not taken, and the text goes in at the
 * caret. Committed text is added to the end of the copy, so a question in the same event poll sees it, but only
 * text that Lean sent is erased: while the copy holds text that the view added after Lean's last text, a range
 * erases nothing (Lean can drop typed text: a key that ends a chord unbound). The view counts its text messages
 * (each committed code point, break or tab sent, each erase message); with its text Lean sends how many of them
 * the editor took
 * (Ideil.UI.Composition.tookText), less one for each move of the caret that none of them made
 * (Ideil.UI.Composition.count). Lean's text replaces the copy; when the messages not taken grew since Lean's
 * last text, Lean dropped text or the caret moved, and no range is taken until a commit without a range: the
 * input method can then ask for a range over the text before the dropped key, or hold one that it took at the
 * old caret. A press in the view stops ranges so at once (ideil_native_pressed): a click can move the caret
 * before Lean's next text says so. Lean sends its text after each step with typed text, a
 * replacement, a composition or a move, also when it is the same (IdeilGui.Loop), so the calls of a later poll see
 * it; a frame without a candidate rectangle sends the empty text with a move counted (Ideil.UI.Composition.push?). The
 * view gets events in the poll at the start of a step (c/ideil_native_window.m), and Lean reads them all before it
 * sends its text; input method calls also come in the idle wait (c/ideil_gui_idle.m runs the run loop), after
 * Lean's text, for the next step. So a range is taken only at the caret where the input method took it, the
 * caret moved since the last plain commit by the view's own messages alone: the view's additions move the start
 * of the copy only right (a break to the new line), and Lean's text then moves it only right, so a range keeps
 * its place or covers less (a change of the text before the caret that moves no caret is not seen). The copy
 * holds at most ROOM UTF-16 units: text past them is not added; after a commit that breaks the line
 * (c/ideil_native_text.c), it holds the text after the break as the view's addition (the new line's indent is
 * the editor's), so a range erases nothing until Lean's text, which, when the editor took the break, is the new
 * line's. When the rectangle or the text changes, the input method is told to ask again, so the candidate window
 * follows the frame Lean drew. Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
static NSString *g_before = @"";  /* the caret line's text before the caret (Lean's) */
static NSUInteger g_cut;  /* its last UTF-16 units that the marked text takes the place of */
static int g_added, g_dropped;  /* the view added text after Lean's last text; Lean dropped some */
static uint32_t g_sent, g_gap;  /* the view's text messages; of them, not taken at Lean's last text */
enum { ROOM = 512 };  /* the most UTF-16 units of the copy */
static NSRect g_caret = {{0, 0}, {1, 16}};  /* Lean's caret rectangle in view points */
uint32_t ideil_native_owed(void) { return g_sent - g_gap; }  /* Lean's count if it took them all (tests) */
/* From Lean: the candidate window's rectangle (view points from the top-left, at least 1 x 1), the text
 * before the caret (UTF-8) and the count of the view's text messages that the editor took (modulo 2^32). */
void ideil_native_set_caret(double x, double y, double w, double h, const char *before, uint32_t taken) {
  NSRect r = NSMakeRect(x, y, MAX(w, 1), MAX(h, 1)); NSString *b = @(before ?: "") ?: @"";
  uint32_t gap = g_sent - taken; g_dropped |= (int32_t)(gap - g_gap) > 0; g_gap = gap; g_added = 0;
  if (NSEqualRects(r, g_caret) && [b isEqualToString:g_before]) return;
  g_caret = r; g_before = b; g_cut = MIN(g_cut, b.length);
  [((__bridge NSWindow *)ideil_native_window()).contentView.inputContext invalidateCharacterCoordinates];
}
static NSString *capped(NSString *t) {  /* t's first ROOM units at most; a surrogate pair at the end whole or gone */
  NSUInteger i = MIN(t.length, ROOM);
  if (i < t.length && CFStringIsSurrogateHighCharacter([t characterAtIndex:i - 1])) i--;
  return [t substringToIndex:i];
}
/* The code points before the caret that a replacement range r covers (none: the marked text's own, or
 * while the copy holds text that the view added or Lean dropped). With committed text s, of which c code
 * points, breaks and tabs go to Lean, the copy has s in their place; with s nil (marked text), the copy
 * keeps them. */
unsigned ideil_native_replaced(NSRange r, NSString *s, size_t c) {
  NSUInteger n = g_before.length, b = n - g_cut, a = r.location;
  int in = !(g_added | g_dropped) && a < b && NSMaxRange(r) >= b;
  if (in && a && CFStringIsSurrogateLowCharacter([g_before characterAtIndex:a])) a--;
  NSUInteger cut = in ? n - a : g_cut; unsigned k = ideil_native_cps(g_before, n - cut, n);
  if (!s) { g_cut = cut; return k; }
  g_dropped &= r.location != NSNotFound || !s.length;  /* a plain commit takes ranges again */
  g_sent += (uint32_t)c + (k > 0);  /* the code points, breaks and tabs sent, and its erase message */
  g_before = capped([[g_before substringToIndex:n - cut] stringByAppendingString:s]);
  g_cut = 0; g_added |= s.length > 0; return k;
}
/* A commit s broke the line (outside a key event): the copy is s after its last line break, as the view's
 * addition (the editor's indentation is not known here), so a range erases nothing until Lean's text. */
void ideil_native_newline(NSString *s) {
  NSRange b = [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\r\n"]
    options:NSBackwardsSearch];
  if (b.location == NSNotFound) return;
  g_before = capped([s substringFromIndex:NSMaxRange(b)]); g_cut = 0; g_added = 1;
}
void ideil_native_pressed(void) { g_dropped = 1; }  /* a press in the view: no range until a plain commit */
void ideil_native_uncut(void) { g_cut = 0; }  /* the marked text ended: it takes the place of nothing */
NSUInteger ideil_native_base(void) { return g_before.length - g_cut; }  /* where the marked text starts */
NSString *ideil_native_before(void) { return g_before; }  /* Lean's text before the caret, with the additions */
NSRect ideil_native_caret(void) { return g_caret; }  /* Lean's caret rectangle in view points */
#endif
