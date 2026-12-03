/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's document for the input method's questions (NSTextInputClient). The view holds no document; Lean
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
 * (each committed code point, each erase message); with its text Lean sends how many of them the editor took
 * (Ideil.UI.Composition.tookText). Lean's text replaces the copy; when the messages not taken grew since Lean's
 * last text, Lean dropped text, and no range is taken until a commit without a range: the input method can then
 * ask for a range over the text before the dropped key. Lean sends its text after each step with typed text, a
 * replacement or a composition, also when it is the same (IdeilGui.Loop), in the first frame that has a candidate
 * rectangle, so the calls of a later poll see it (without one the additions stay, and a range erases nothing). The
 * view gets events in the poll at the start of a step (c/ideil_native_window.m), and Lean reads them all before it
 * sends its text; input method calls also come in the idle wait (c/ideil_gui_idle.m runs the run loop), after
 * Lean's text, for the next step. The view's additions never move the start of the copy, so a range keeps its
 * place or, after Lean's text moved the start, covers less. The copy holds at most ROOM UTF-16 units: text past
 * them is not added. When the rectangle or the text changes, the input method is told to ask again, so the
 * candidate window follows the frame Lean drew. Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
static NSString *g_before = @"";  /* the caret line's text before the caret (Lean's) */
static NSUInteger g_cut;  /* its last UTF-16 units that the marked text takes the place of */
static int g_added, g_dropped;  /* the view added text after Lean's last text; Lean dropped some */
static uint32_t g_sent, g_gap;  /* the view's text messages; of them, not taken at Lean's last text */
enum { ROOM = 512 };  /* the most UTF-16 units of the copy */
static NSRect g_caret = {{0, 0}, {1, 16}};  /* Lean's caret rectangle in view points */
/* The code points in the UTF-16 units a..b of t (b past the end: to the end). */
uint32_t ideil_native_cps(NSString *t, NSUInteger a, NSUInteger b) {
  uint32_t n = 0;
  for (NSUInteger i = a; i < b && i < t.length; i++) n += !CFStringIsSurrogateLowCharacter([t characterAtIndex:i]);
  return n;
}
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
/* The code points before the caret that a replacement range r covers (none: the marked text's own, or
 * while the copy holds text that the view added or Lean dropped). With committed text s, the copy has s in
 * their place; with s nil (marked text), the copy keeps them. */
unsigned ideil_native_replaced(NSRange r, NSString *s) {
  NSUInteger n = g_before.length, b = n - g_cut, a = r.location;
  int in = !(g_added | g_dropped) && a < b && NSMaxRange(r) >= b;
  if (in && a && CFStringIsSurrogateLowCharacter([g_before characterAtIndex:a])) a--;
  NSUInteger cut = in ? n - a : g_cut; unsigned k = ideil_native_cps(g_before, n - cut, n);
  if (!s) { g_cut = cut; return k; }
  g_dropped &= r.location != NSNotFound || !s.length;  /* a plain commit takes ranges again */
  g_sent += ideil_native_cps(s, 0, s.length) + (k > 0);  /* its code points and its erase message */
  NSString *t = [[g_before substringToIndex:n - cut] stringByAppendingString:s];
  NSUInteger i = MIN(t.length, ROOM);  /* a surrogate pair at the end stays whole or goes */
  if (i < t.length && CFStringIsSurrogateHighCharacter([t characterAtIndex:i - 1])) i--;
  g_before = [t substringToIndex:i]; g_cut = 0; g_added |= s.length > 0; return k;
}
void ideil_native_uncut(void) { g_cut = 0; }  /* the marked text ended: it takes the place of nothing */
static NSUInteger base(void) { return g_before.length - g_cut; }  /* where the marked text starts */
@implementation IdeilView (Document)
- (NSRange)markedRange {  /* the marked text, after the text before the caret */
  NSString *m = ideil_native_marked(NULL);
  return m ? NSMakeRange(base(), m.length) : NSMakeRange(NSNotFound, 0);
}
- (NSRange)selectedRange {  /* the caret, or the marked text's selected part */
  NSRange s; NSString *m = ideil_native_marked(&s);
  return m ? NSMakeRange(base() + s.location, s.length) : NSMakeRange(g_before.length, 0);
}
- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText { return @[]; }  /* no text attributes */
/* The text of a range of the document: the text before the caret (without what the marked text takes the
 * place of), then the marked text. */
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a {
  NSString *d = [[g_before substringToIndex:base()] stringByAppendingString:ideil_native_marked(NULL) ?: @""];
  NSRange k = NSIntersectionRange(r, NSMakeRange(0, d.length));
  if (r.location >= d.length || !k.length) return nil;
  if (a) *a = k;
  return [[NSAttributedString alloc] initWithString:[d substringWithRange:k]];
}
/* Where the candidate window goes, in screen coordinates: Lean's caret rectangle, whatever range. */
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a {
  if (a) *a = r;
  return self.window ? [self.window convertRectToScreen:[self convertRect:g_caret toView:nil]] : NSZeroRect;
}
/* A screen point in the caret's rectangle is at the caret; no other point is known. */
- (NSUInteger)characterIndexForPoint:(NSPoint)p {
  NSRect c = [self firstRectForCharacterRange:NSMakeRange(0, 0) actualRange:NULL];
  return NSPointInRect(p, c) ? base() : NSNotFound;
}
@end
#endif
