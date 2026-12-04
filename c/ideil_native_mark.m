/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text input (NSTextInputClient), its changes; c/ideil_native_answers.m answers the input method's
 * questions. Committed text (insertText:replacementRange:) goes to the queue as one message (c/ideil_native_text.c):
 * an erase message when it replaces text before the caret, then its code points (an empty text over a range sends
 * the erase alone, as NSTextView deletes). Text without a UTF-32 form (a lone surrogate) or with no code point that
 * Lean takes is refused: nothing sent or erased, the view's copy kept, a beep (also for a commit with no room in the
 * queue; not from a background instance, which no user sees). A key's own text (no range) and text with Command are
 * the key's: its word acts, nothing is refused. Marked text, the text an input method composes, is drawn by Lean
 * (IdeilGui.Compose, Ideil.UI.Composition): each change of it goes to the queue as one message, the header (bit 31,
 * the count of code points, in bits 16-28 the code points before the caret that it takes the place of), the code
 * points, then the selected part's first code point and its count of code points; the empty text, over a
 * range or not, ends the composition with the plain end (0x80000000, 0, 0) and erases nothing. Text that marked text takes the place of is erased only at the commit, so a composition that ends
 * without one leaves it. Lean gets at most CAP code points of it. A key goes to the input method after its key word;
 * the input method took the key when no command came back and, without marked text before the key, the key has
 * characters, no modifier but Shift, and no text came without a replacement range (press-and-hold's accent menu:
 * Return or a digit picks a letter over the held letter, an arrow sends nothing; docs/design/native-view.md says
 * why); then the word bit 31 + bit 30 follows the key word and Lean removes it (IdeilGui.Compose.withdraw); when a
 * command came back after the input method sent words (a dead key's accent, then Return), the key word moves after
 * them, so the text goes in before the command acts. Escape (cancelOperation:) that comes back while text is marked
 * ends the composition without text; unmarkText commits the marked text, as NSTextView does. A click, the focus
 * going and a key with Command (c/ideil_native_view.m, c/ideil_native_keys.m) commit the marked text first
 * (ideil_native_mark_commit), as VS Code does: the text goes in at the caret, then the click or the command acts.
 * Text committed while text was marked never carries Command, so a command key that ends a composition keeps its
 * text. Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
enum { CAP = 4096 };  /* the most code points of a composition that Lean shows */
static NSString *g_marked; static NSRange g_sel;  /* the marked text (nil: none), its selected UTF-16 units */
static int g_back, g_plain, g_ending, g_key;  /* for the key: a command came back, text without a range; ending; in a key */
NSString *ideil_native_marked(NSRange *sel) { if (sel) *sel = g_sel; return g_marked; }  /* nil: none */
/* The marked text is now t (nil or empty: none, the plain end, which takes the place of nothing), with the
 * UTF-16 range sel of it selected, in the place of the k code points before the caret; Lean gets it. */
static void mark(NSString *t, NSRange sel, unsigned k) {
  if (!t.length) { ideil_native_uncut(); k = 0; }
  if (!t.length && !g_marked) return;
  g_marked = t.length ? [t copy] : nil; t = g_marked ?: @"";
  NSUInteger a = sel.location == NSNotFound ? t.length : MIN(sel.location, t.length);
  g_sel = NSMakeRange(a, MIN(sel.length, t.length - a));
  NSData *d = [t dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  size_t n = MIN(d.length / 4, CAP); NSMutableData *m = [NSMutableData dataWithLength:(n + 3) * 4];
  uint32_t *w = m.mutableBytes; w[0] = 0x80000000u | MIN(k, 0x1fffu) << 16 | (uint32_t)n; memcpy(w + 1, d.bytes, n * 4);
  w[n + 1] = ideil_native_cps(t, 0, a); w[n + 2] = ideil_native_cps(t, a, NSMaxRange(g_sel));
  ideil_native_put(w, n + 3);
}
/* Text s committed with modifiers m over the replacement range r: the composition ends, then one message,
 * the erase of the code points before the caret that r covers and the code points (without Command when text
 * was marked). The text is converted first; a refusal (see the header) is counted and beeps. */
static void commit(NSString *s, NSRange r, uint32_t m, double ts) {
  NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];  /* nil: a lone surrogate */
  size_t n = d.length / 4; m = g_marked ? m & ~8u : m; size_t c = ideil_native_kept(d.bytes, n, m);
  int bad = s.length && !c, own = g_key && r.location == NSNotFound;  /* own: the key's own text */
  unsigned k = !bad && (c || r.location != NSNotFound) ? ideil_native_replaced(r, s, c) : 0;
  mark(nil, NSMakeRange(0, 0), 0); int ok = ideil_native_text(d.bytes, n, k, m, ts);  /* bad: nothing to send */
  if (bad ? d && (m & 8 || own) : ok) return;  /* sent, or the key's own text, or text with Command */
  ideil_native_refuse(s.length, k, !bad ? "room" : d ? "filter" : "convert"); if (!ideil_gui_background()) NSBeep();
}
/* The marked text committed as typed text, and the input method told to forget it (its answers to that are
 * not taken: the text is in). Nothing without marked text. */
void ideil_native_mark_commit(void) {
  if (!g_marked) return; commit(g_marked, NSMakeRange(NSNotFound, 0), 0, 0);
  NSView *v = ((__bridge NSWindow *)ideil_native_window()).contentView;
  g_ending = 1; [v.inputContext discardMarkedText]; g_ending = 0;
}
static NSString *plain(id s) {  /* the characters of a string or an attributed string */
  return [s isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)s string] : s; }
/* A key press after its key word (k: one was queued) to the input method; a taken key's word withdrawn (the
 * header says when), a command's key word after the input method's words. */
void ideil_native_interpret(NSView *v, NSEvent *e, int k) {
  int was = g_marked != nil; g_back = g_plain = 0; g_key = 1;
  ideil_native_hold(k); [v interpretKeyEvents:@[e]];
  int bare = e.characters.length && !(e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl |
    NSEventModifierFlagOption));
  ideil_native_release(k && !g_back && (was || (!g_plain && bare)) ? 0xc0000000u : 0, k && g_back); g_key = 0;
}
@implementation IdeilView (Compose)
/* Committed text, with its event's modifiers; a replacement range before the caret is erased first. */
- (void)insertText:(id)s replacementRange:(NSRange)r {
  if (g_ending) return;
  NSEvent *e = NSApp.currentEvent;
  g_plain |= r.location == NSNotFound && plain(s).length;  /* the key's own text: passed through */
  commit(plain(s), r, e ? ideil_native_mods(e.modifierFlags) : 0, e ? e.timestamp : 0);
}
/* A command back from the input method: the key's word stays, but Escape while text is marked cancels. */
- (void)doCommandBySelector:(SEL)s {
  g_back = !(g_marked && s == @selector(cancelOperation:));
  if (!g_back) { mark(nil, NSMakeRange(0, 0), 0); g_ending = 1; [self.inputContext discardMarkedText]; g_ending = 0; }
}
/* New marked text and its selected part (UTF-16 units) to Lean, in the place of the text before the caret
 * that a replacement range covers (that text stays until the commit). */
- (void)setMarkedText:(id)s selectedRange:(NSRange)a replacementRange:(NSRange)b {
  if (!g_ending) mark(plain(s), a, ideil_native_replaced(b, nil, 0));
}
- (void)unmarkText {  /* the marked text committed */
  if (g_marked && !g_ending) [self insertText:g_marked replacementRange:NSMakeRange(NSNotFound, 0)]; }
- (BOOL)hasMarkedText { return g_marked != nil; }  /* an input method composes */
@end
#endif
