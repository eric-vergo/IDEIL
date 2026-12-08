/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's answers to the input method's questions (NSTextInputClient): the document is the text before
 * the caret that Lean sent (c/ideil_native_doc.m, without the text that the marked text takes the place of), then
 * the marked text (c/ideil_native_mark.m). The caret is at the end of the first part, or in the marked text; the
 * candidate window goes at Lean's caret rectangle, whatever range is asked; a screen point in that rectangle is at
 * the caret and no other point is known. Its code point count is used by c/ideil_native_doc.m and
 * c/ideil_native_mark.m, which also makes the linker keep this object (it holds only the protocol's methods
 * otherwise). Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
/* The code points in the UTF-16 units a..b of t (b past the end: to the end). */
uint32_t ideil_native_cps(NSString *t, NSUInteger a, NSUInteger b) {
  uint32_t n = 0;
  for (NSUInteger i = a; i < b && i < t.length; i++) n += !CFStringIsSurrogateLowCharacter([t characterAtIndex:i]);
  return n;
}
@implementation IdeilView (Document)
- (NSRange)markedRange {  /* the marked text, after the text before the caret */
  NSString *m = ideil_native_marked(NULL);
  return m ? NSMakeRange(ideil_native_base(), m.length) : NSMakeRange(NSNotFound, 0);
}
- (NSRange)selectedRange {  /* the caret, or the marked text's selected part */
  NSRange s; NSString *m = ideil_native_marked(&s);
  return m ? NSMakeRange(ideil_native_base() + s.location, s.length) : NSMakeRange(ideil_native_before().length, 0);
}
- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText { return @[]; }  /* no text attributes */
/* The text of a range of the document: the text before the caret (without what the marked text takes the
 * place of), then the marked text. */
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a {
  NSString *d = [[ideil_native_before() substringToIndex:ideil_native_base()] stringByAppendingString:ideil_native_marked(NULL) ?: @""];
  NSRange k = NSIntersectionRange(r, NSMakeRange(0, d.length));
  if (r.location >= d.length || !k.length) return nil;
  if (a) *a = k;
  return [[NSAttributedString alloc] initWithString:[d substringWithRange:k]];
}
/* Where the candidate window goes, in screen coordinates: Lean's caret rectangle, whatever range. */
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a {
  if (a) *a = r;
  return self.window ? [self.window convertRectToScreen:[self convertRect:ideil_native_caret() toView:nil]] : NSZeroRect;
}
/* A screen point in the caret's rectangle is at the caret; no other point is known. */
- (NSUInteger)characterIndexForPoint:(NSPoint)p {
  NSRect c = [self firstRectForCharacterRange:NSMakeRange(0, 0) actualRange:NULL];
  return NSPointInRect(p, c) ? ideil_native_base() : NSNotFound;
}
@end
#endif

