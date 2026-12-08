/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text input (NSTextInputClient), its changes; c/ideil_native_answers.m answers the input method's
 * questions. Committed text (insertText:replacementRange:) goes to the queue as one message, its erase and its
 * text, or is refused with a beep (c/ideil_native_commit.m). Marked text, the text an input method composes, is drawn by Lean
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
 * Committed text has the modifiers of the key event that the view handles, never AppKit's current event; outside a
 * key event it has none. Only the key's own text carries Control or Command, and then nothing of it is sent (the key
 * word carries the chord); text is the key's own only when no text was marked when the key came or since, so text
 * that ends a composition on a Control or Command key keeps its text, also after the empty marked text.
 * Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
enum { CAP = 4096 };  /* the most code points of a composition that Lean shows */
static NSString *g_marked; static NSRange g_sel;  /* the marked text (nil: none), its selected UTF-16 units */
static int g_back, g_plain, g_ending, g_key;  /* for the key: a command came back, text without a range; ending; in a key */
static int g_kmark;  /* text was marked when the key came or since, in its key event */
static uint32_t g_km; static double g_kts;  /* the modifiers and the time of the key event that the view handles */
NSString *ideil_native_marked(NSRange *sel) { if (sel) *sel = g_sel; return g_marked; }  /* nil: none */
/* The marked text is now t (nil or empty: none, the plain end, which takes the place of nothing), with the
 * UTF-16 range sel of it selected, in the place of the k code points before the caret; Lean gets it. */
static void mark(NSString *t, NSRange sel, unsigned k) {
  if (!t.length) { ideil_native_uncut(); k = 0; }
  if (!t.length && !g_marked) return;
  g_kmark |= t.length != 0;
  g_marked = t.length ? [t copy] : nil; t = g_marked ?: @"";
  NSUInteger a = sel.location == NSNotFound ? t.length : MIN(sel.location, t.length);
  g_sel = NSMakeRange(a, MIN(sel.length, t.length - a));
  NSData *d = [t dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  size_t n = MIN(d.length / 4, CAP); NSMutableData *m = [NSMutableData dataWithLength:(n + 3) * 4];
  uint32_t *w = m.mutableBytes; w[0] = 0x80000000u | MIN(k, 0x1fffu) << 16 | (uint32_t)n; memcpy(w + 1, d.bytes, n * 4);
  w[n + 1] = ideil_native_cps(t, 0, a); w[n + 2] = ideil_native_cps(t, a, NSMaxRange(g_sel));
  ideil_native_put(w, n + 3);
}
void ideil_native_mark_end(void) { mark(nil, NSMakeRange(0, 0), 0); }  /* the composition ends (if one is open) */
/* Text s committed with modifiers m over the replacement range r (c/ideil_native_commit.m). Only the key's own
 * text (in a key event, no range, no text marked when the key came or since) keeps Control and Command; other
 * text has neither, also when the input method ended the composition with the empty marked text first. */
static void commit(NSString *s, NSRange r, uint32_t m, double ts) {
  int own = g_key && !g_kmark && r.location == NSNotFound;
  ideil_native_commit(s, r, own ? m : m & ~10u, ts, g_key);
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
  int was = g_kmark = g_marked != nil; g_back = g_plain = 0; g_key = 1; g_km = ideil_native_mods(e.modifierFlags); g_kts = e.timestamp;
  ideil_native_hold(k); [v interpretKeyEvents:@[e]];
  int bare = e.characters.length && !(e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl |
    NSEventModifierFlagOption));
  ideil_native_release(k && !g_back && (was || (!g_plain && bare)) ? 0xc0000000u : 0, k && g_back); g_key = 0;
}
@implementation IdeilView (Compose)
/* Committed text; a replacement range before the caret is erased first. Inside a key event it has that key's
 * modifiers and time; outside one (dictation, the Character Viewer) none and the time now: AppKit's current
 * event can then be another, with a modifier whose release went to another app (Spotlight). */
- (void)insertText:(id)s replacementRange:(NSRange)r {
  if (g_ending) return;
  g_plain |= r.location == NSNotFound && plain(s).length;  /* the key's own text: passed through */
  commit(plain(s), r, g_key ? g_km : 0, g_key ? g_kts : NSProcessInfo.processInfo.systemUptime);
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
