/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's document for the input method's questions (NSTextInputClient). The view holds no
 * document; Lean sends, with the candidate window's rectangle, the caret line's text before the caret (at
 * most 64 code points; empty where the caret is not the editor's). The input method sees a document made
 * of that text, then the marked text (c/ideil_native_mark.m): the caret is at its end, the marked range
 * after it. A replacement range that starts in that text and reaches the caret becomes "erase k code points
 * before the caret" (press-and-hold: `e` held, then `é` chosen); one that ends before the caret is not
 * taken, and the text goes in at the caret. Committed text is added to the copy here until Lean sends the
 * next. When the rectangle or the text changes, the input method is told to ask again, so the candidate
 * window follows the frame Lean drew. Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
static NSString *g_before = @"";  /* the caret line's text before the caret (Lean's) */
static NSRect g_caret = {{0, 0}, {1, 16}};  /* Lean's caret rectangle in view points */
/* The code points in the UTF-16 units a..b of t (b past the end: to the end). */
uint32_t ideil_native_cps(NSString *t, NSUInteger a, NSUInteger b) {
  uint32_t n = 0;
  for (NSUInteger i = a; i < b && i < t.length; i++) n += !CFStringIsSurrogateLowCharacter([t characterAtIndex:i]);
  return n;
}
/* From Lean: the candidate window's rectangle (view points from the top-left, at least 1 x 1) and the
 * text before the caret (UTF-8). */
void ideil_native_set_caret(double x, double y, double w, double h, const char *before) {
  NSRect r = NSMakeRect(x, y, MAX(w, 1), MAX(h, 1)); NSString *b = @(before ?: "") ?: @"";
  if (NSEqualRects(r, g_caret) && [b isEqualToString:g_before]) return;
  g_caret = r; g_before = b;
  [((__bridge NSWindow *)ideil_native_window()).contentView.inputContext invalidateCharacterCoordinates];
}
/* The code points before the caret that a replacement range r covers (0 when it does not reach the caret
 * from the text before it); the copy then has the text s (nil: none) in their place, or after it. */
unsigned ideil_native_replaced(NSRange r, NSString *s) {
  NSUInteger n = g_before.length, a = r.location;
  unsigned k = a < n && NSMaxRange(r) >= n ? ideil_native_cps(g_before, a, n) : 0;
  g_before = [(k ? [g_before substringToIndex:a] : g_before) stringByAppendingString:s ?: @""];
  return k;
}
@implementation IdeilView (Document)
- (NSRange)markedRange {  /* the marked text, after the text before the caret */
  NSString *m = ideil_native_marked(NULL);
  return m ? NSMakeRange(g_before.length, m.length) : NSMakeRange(NSNotFound, 0);
}
- (NSRange)selectedRange {  /* the caret, or the marked text's selected part */
  NSRange s; NSString *m = ideil_native_marked(&s);
  return m ? NSMakeRange(g_before.length + s.location, s.length) : NSMakeRange(g_before.length, 0);
}
- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText { return @[]; }  /* no text attributes */
/* The text of a range of the document: the text before the caret, then the marked text. */
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a {
  NSString *d = [g_before stringByAppendingString:ideil_native_marked(NULL) ?: @""];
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
  return NSPointInRect(p, c) ? g_before.length : NSNotFound;
}
@end
#endif
