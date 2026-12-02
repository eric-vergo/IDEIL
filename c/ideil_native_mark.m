/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text input (NSTextInputClient). Committed text (insertText:replacementRange:) goes to
 * the queue (c/ideil_native_queue.c) as code points. Marked text, the text an input method composes, is
 * drawn by Lean (IdeilGui.Compose, Ideil.UI.Composition): each change of it goes to the queue as one
 * message, the header (bit 31, the count of code points), the code points, then the selected part's
 * first code point and its count of code points; the empty text ends the composition. The view keeps a copy
 * only for the input method's questions. A key goes to the input method after its key word; when text was
 * marked and the input method took the key (no command came back), the word bit 31 + bit 30 follows and
 * Lean removes the key's word. Escape (cancelOperation:) that comes back while text is marked ends the
 * composition without text; unmarkText commits the marked text, as NSTextView does. The candidate
 * window goes to the rectangle Lean set last (ideil_native_set_caret: view points from the top-left),
 * whatever range is asked. Main thread. Objective-C (ARC): NSTextInputClient is an AppKit protocol. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
static NSString *g_marked;  /* the marked text (nil: none) */
static int g_back;  /* a command came back from the input method for the key it interprets */
static NSRect g_caret = {{0, 0}, {1, 16}};  /* Lean's caret rectangle in view points */
static uint32_t cps(NSString *t, NSUInteger u) {  /* the code points in the first u UTF-16 units of t */
  uint32_t n = 0;
  for (NSUInteger i = 0; i < u && i < t.length; i++) n += !CFStringIsSurrogateLowCharacter([t characterAtIndex:i]);
  return n;
}
/* The marked text is now t (nil or empty: none), with the UTF-16 range sel of it selected; Lean gets it. */
static void mark(NSString *t, NSRange sel) {
  if (!t.length && !g_marked) return;
  g_marked = t.length ? [t copy] : nil; t = g_marked ?: @"";
  NSData *d = [t dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  size_t n = MIN(d.length / 4, 0xffff); NSMutableData *m = [NSMutableData dataWithLength:(n + 3) * 4];
  uint32_t *w = m.mutableBytes; w[0] = 0x80000000u | (uint32_t)n; memcpy(w + 1, d.bytes, n * 4);
  NSUInteger a = sel.location == NSNotFound ? t.length : MIN(sel.location, t.length), b = MIN(a + MIN(sel.length, t.length), t.length);
  w[n + 1] = cps(t, a); w[n + 2] = cps(t, b) - w[n + 1];
  ideil_native_push(w, n + 3);
}
/* The characters of a string or an attributed string. */
static NSString *plain(id s) { return [s isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)s string] : s; }
/* A key press after its key word (k: one was queued) to the input method; a taken key's word withdrawn. */
void ideil_native_interpret(NSView *v, NSEvent *e, int k) {
  int was = g_marked != nil; g_back = 0;
  [v interpretKeyEvents:@[e]];
  uint32_t taken = 0xc0000000u;
  if (was && k && !g_back) ideil_native_push(&taken, 1);
}
/* The candidate window's rectangle from Lean (view points from the top-left; at least 1 x 1). */
void ideil_native_set_caret(double x, double y, double w, double h) { g_caret = NSMakeRect(x, y, MAX(w, 1), MAX(h, 1)); }
void ideil_native_mark_reset(void) { mark(nil, NSMakeRange(0, 0)); }  /* no marked text (focus lost, closed) */
@implementation IdeilView (Compose)
/* Committed text: the composition ends, then the code points go to the queue with the event's modifiers. */
- (void)insertText:(id)s replacementRange:(NSRange)r {
  NSEvent *e = NSApp.currentEvent; mark(nil, NSMakeRange(0, 0));
  NSData *d = [plain(s) dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  ideil_native_text(d.bytes, d.length / 4, e ? ideil_native_mods(e.modifierFlags) : 0, e ? e.timestamp : 0);
}
/* A command back from the input method: the key's word stays, but Escape while text is marked cancels. */
- (void)doCommandBySelector:(SEL)s {
  g_back = !(g_marked && s == @selector(cancelOperation:));
  if (!g_back) { mark(nil, NSMakeRange(0, 0)); [self.inputContext discardMarkedText]; }
}
/* New marked text and its selected part (UTF-16 units): to Lean; the replacement range is not used. */
- (void)setMarkedText:(id)s selectedRange:(NSRange)a replacementRange:(NSRange)b { mark(plain(s), a); }
- (void)unmarkText { if (g_marked) [self insertText:g_marked replacementRange:NSMakeRange(NSNotFound, 0)]; }  /* the marked text committed */
- (BOOL)hasMarkedText { return g_marked != nil; }  /* an input method composes */
- (NSRange)markedRange { return g_marked ? NSMakeRange(0, g_marked.length) : NSMakeRange(NSNotFound, 0); }  /* all of it */
- (NSRange)selectedRange { return NSMakeRange(g_marked ? g_marked.length : 0, 0); }  /* after the marked text */
- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText { return @[]; }  /* no attributes */
/* The text of a range: only the marked text is known here. */
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a {
  if (!g_marked || r.location >= g_marked.length) return nil;
  NSRange k = NSIntersectionRange(r, NSMakeRange(0, g_marked.length)); if (a) *a = k;
  return [[NSAttributedString alloc] initWithString:[g_marked substringWithRange:k]];
}
/* Where the candidate window goes, in screen coordinates: Lean's caret rectangle. */
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a {
  if (a) *a = r;
  return self.window ? [self.window convertRectToScreen:[self convertRect:g_caret toView:nil]] : NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p { return NSNotFound; }  /* no text under the pointer */
@end
#endif
