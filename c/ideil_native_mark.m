/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The native view's text input (NSTextInputClient), its changes; c/ideil_native_doc.m answers the input
 * method's questions. Committed text (insertText:replacementRange:) goes to the queue as code points
 * (c/ideil_native_text.c), after an erase message when its replacement range covers text before the caret.
 * Marked text, the text an input method composes, is drawn by Lean (IdeilGui.Compose,
 * Ideil.UI.Composition): each change of it goes to the queue as one message, the header (bit 31, the count
 * of code points), the code points, then the selected part's first code point and its count of code points;
 * the empty text ends the composition. Lean gets at most CAP code points of it; the commit is whole. A key
 * goes to the input method after its key word; when text was marked and the input method took the key (no
 * command came back), the word bit 31 + bit 30 follows the key word and Lean removes it. Escape
 * (cancelOperation:) that comes back while text is marked ends the composition without text; unmarkText
 * commits the marked text, as NSTextView does. A click, the focus going and a key with Command commit the
 * marked text first (ideil_native_mark_commit), as VS Code does: the text goes in at the caret, then the
 * click or the command acts. Text committed while text was marked never carries Command, so a command key
 * that ends a composition keeps its text. Main thread. Objective-C (ARC): NSTextInputClient is AppKit's. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include "ideil_native.h"
enum { CAP = 4096 };  /* the most code points of a composition that Lean shows */
static NSString *g_marked;  /* the marked text (nil: none) */
static NSRange g_sel;  /* its selected part in UTF-16 units */
static int g_back, g_ending;  /* a command came back for the key; this view ends the composition */
NSString *ideil_native_marked(NSRange *sel) { if (sel) *sel = g_sel; return g_marked; }  /* nil: none */
/* The marked text is now t (nil or empty: none), with the UTF-16 range sel of it selected; Lean gets it. */
static void mark(NSString *t, NSRange sel) {
  if (!t.length && !g_marked) return;
  g_marked = t.length ? [t copy] : nil; t = g_marked ?: @"";
  NSUInteger a = sel.location == NSNotFound ? t.length : MIN(sel.location, t.length);
  g_sel = NSMakeRange(a, MIN(sel.length, t.length - a));
  NSData *d = [t dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  size_t n = MIN(d.length / 4, CAP); NSMutableData *m = [NSMutableData dataWithLength:(n + 3) * 4];
  uint32_t *w = m.mutableBytes; w[0] = 0x80000000u | (uint32_t)n; memcpy(w + 1, d.bytes, n * 4);
  w[n + 1] = ideil_native_cps(t, 0, a); w[n + 2] = ideil_native_cps(t, a, NSMaxRange(g_sel));
  ideil_native_put(w, n + 3);
}
/* Text s committed with modifiers m, replacing the k code points before the caret: the composition ends,
 * then the erase message and the code points (without Command when text was marked). */
static void commit(NSString *s, unsigned k, uint32_t m, double ts) {
  int was = g_marked != nil; mark(nil, NSMakeRange(0, 0)); ideil_native_erase(k);
  NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
  ideil_native_text(d.bytes, d.length / 4, was ? m & ~8u : m, ts);
}
/* The marked text committed as typed text, and the input method told to forget it (its answers to that are
 * not taken: the text is in). Nothing without marked text. */
void ideil_native_mark_commit(void) {
  if (!g_marked) return;
  commit(g_marked, ideil_native_replaced(NSMakeRange(NSNotFound, 0), g_marked), 0, 0);
  NSView *v = ((__bridge NSWindow *)ideil_native_window()).contentView;
  g_ending = 1; [v.inputContext discardMarkedText]; g_ending = 0;
}
static NSString *plain(id s) {  /* the characters of a string or an attributed string */
  return [s isKindOfClass:NSAttributedString.class] ? [(NSAttributedString *)s string] : s; }
/* A key press after its key word (k: one was queued) to the input method; a taken key's word withdrawn. */
void ideil_native_interpret(NSView *v, NSEvent *e, int k) {
  int was = g_marked != nil; g_back = 0;
  ideil_native_hold(); [v interpretKeyEvents:@[e]];
  ideil_native_release(was && k && !g_back ? 0xc0000000u : 0);
}
@implementation IdeilView (Compose)
/* Committed text, with its event's modifiers; a replacement range before the caret is erased first. */
- (void)insertText:(id)s replacementRange:(NSRange)r {
  if (g_ending) return;
  NSEvent *e = NSApp.currentEvent; unsigned k = ideil_native_replaced(r, plain(s));
  commit(plain(s), k, e ? ideil_native_mods(e.modifierFlags) : 0, e ? e.timestamp : 0);
}
/* A command back from the input method: the key's word stays, but Escape while text is marked cancels. */
- (void)doCommandBySelector:(SEL)s {
  g_back = !(g_marked && s == @selector(cancelOperation:));
  if (!g_back) { mark(nil, NSMakeRange(0, 0)); g_ending = 1; [self.inputContext discardMarkedText]; g_ending = 0; }
}
/* New marked text and its selected part (UTF-16 units) to Lean; a replacement range before the caret is
 * erased first. */
- (void)setMarkedText:(id)s selectedRange:(NSRange)a replacementRange:(NSRange)b {
  if (g_ending) return;
  ideil_native_erase(ideil_native_replaced(b, nil)); mark(plain(s), a);
}
- (void)unmarkText {  /* the marked text committed */
  if (g_marked && !g_ending) [self insertText:g_marked replacementRange:NSMakeRange(NSNotFound, 0)]; }
- (BOOL)hasMarkedText { return g_marked != nil; }  /* an input method composes */
/* A key with Command while text is marked (a menu's key equivalent, or a command of the key map): the
 * composition is committed first, then the key goes on its way. */
- (BOOL)performKeyEquivalent:(NSEvent *)e {
  if (g_marked && (e.modifierFlags & NSEventModifierFlagCommand)) ideil_native_mark_commit();
  return [super performKeyEquivalent:e];
}
@end
#endif
