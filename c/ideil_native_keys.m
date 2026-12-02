/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's keys and text. A key press or repeat goes to the queue by its macOS key code (the map
 * from Lean turns it into GLFW's), then to AppKit's text input (interpretKeyEvents:), as in GLFW's view. A
 * release gives no word (the editor reads presses only), only an arrival stamp; a modifier key gives a press
 * when it goes down (its flag on, that key not held: GLFW's rule), and the keys held are forgotten when the
 * window loses the focus, so the first press after Cmd-Tab away and back is not lost. Text comes through NSTextInputClient: committed text (insertText:replacementRange:)
 * goes to the queue as code points, so a dead key and the key after it, or an Option sequence, give the
 * character the input source composed. Marked text (an input method's text being composed) is kept, so the
 * input method sees a consistent client, but it is not drawn and sends nothing: Lean will draw it at the
 * caret, with the candidate window there (firstRectForCharacterRange: is the view's top-left corner today).
 * Commands (insertNewline:, moveLeft:) do nothing: those keys came as key words. Main thread.
 * Objective-C (ARC): NSTextInputClient is an AppKit protocol. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
static NSString *g_marked = nil;  /* the marked text of the one view (nil: none) */
static unsigned g_held;  /* the modifier keys held: bit k for macOS key code 54 + k (54 right Command .. 63 Fn) */
@implementation IdeilView (Text)
/* A press or repeat to the queue, then to the text input; the arrival stamps it either way. */
- (void)keyDown:(NSEvent *)e {
  ideil_native_key(e.keyCode, e.ARepeat, ideil_native_mods(e.modifierFlags), e.timestamp);
  [self interpretKeyEvents:@[e]];
}
- (void)keyUp:(NSEvent *)e { ideil_native_note(e.timestamp, 0, ideil_native_mods(e.modifierFlags)); }  /* a release: stamped only */
/* A modifier key, as GLFW's view decides it: a press when its flag is on and that key was not held (so a
 * right Shift goes down while the left is held), a release otherwise. */
- (void)flagsChanged:(NSEvent *)e {
  static const NSEventModifierFlags of[10] = {NSEventModifierFlagCommand, NSEventModifierFlagCommand,
    NSEventModifierFlagShift, NSEventModifierFlagCapsLock, NSEventModifierFlagOption, NSEventModifierFlagControl,
    NSEventModifierFlagShift, NSEventModifierFlagOption, NSEventModifierFlagControl, NSEventModifierFlagFunction};
  unsigned k = e.keyCode - 54u; NSEventModifierFlags f = e.modifierFlags;
  int down = k < 10 && (f & of[k]) && !(g_held >> k & 1);
  if (k < 10) g_held = down ? g_held | 1u << k : g_held & ~(1u << k);
  if (down) ideil_native_key(e.keyCode, 0, ideil_native_mods(f), e.timestamp);
  else ideil_native_note(e.timestamp, 0, ideil_native_mods(f));
}
/* Committed text: its code points to the queue with the modifiers of the event that brought it. */
- (void)insertText:(id)s replacementRange:(NSRange)r {
  NSString *t = [s isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)s string] : s;
  NSEvent *e = NSApp.currentEvent; g_marked = nil;
  NSData *d = [t dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  ideil_native_text(d.bytes, d.length / 4, e ? ideil_native_mods(e.modifierFlags) : 0, e ? e.timestamp : 0);
}
- (void)doCommandBySelector:(SEL)s {}  /* the key came as a key word */
/* Marked text: kept for the input method, not drawn. */
- (void)setMarkedText:(id)s selectedRange:(NSRange)a replacementRange:(NSRange)b {
  NSString *t = [s isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)s string] : s;
  g_marked = t.length ? [t copy] : nil;
}
- (void)unmarkText { g_marked = nil; }  /* composition ended without text */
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
/* Where the candidate window goes, in screen coordinates: the view's top-left corner. */
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a {
  NSRect v = [self convertRect:NSMakeRect(0, 0, 1, 16) toView:nil];
  return self.window ? [self.window convertRectToScreen:v] : NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p { return NSNotFound; }  /* no text under the pointer */
@end
void ideil_native_keys_reset(void) { g_held = 0; g_marked = nil; }  /* no key held, no marked text (focus lost, closed) */
#endif
