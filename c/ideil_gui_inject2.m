/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test hook of IDEIL_GUI_INJECT (c/ideil_gui_inject.m): `blur` makes a small titled window of this process,
 * at the bottom right of the screen, the key window, so the main window is not key, as when another app is
 * in front; the next `tap` then shows whether the first press on a window that is not key acts. `unblur`
 * closes it. `key <macOS key code>`: the main window made key, then a press and a release of that key posted to
 * it, as the window server delivers a key (the native view's key path and its key map); `keych <code> <cp>
 * [cmd]`: the same with the key's character (code point cp in hex, as Escape's 1b), with Command held when
 * `cmd` follows (given to the window's sendEvent:, as AppKit gives a key window a key with Command). The
 * input method's calls on the view, as an input method makes them (NSTextInputClient): `mark <start>
 * <len> <text>` (the marked text, UTF-8 to the end of the line, with code units
 * start..start+len selected), `markrep <n>` (n letters a, all selected), `commit <text>`, `unmark`,
 * `replace <k> <text>` (text committed over the k code units before the caret, as macOS press-and-hold
 * does: the range from the view's selectedRange), `markover <k> <text>` (marked text, its end selected, over
 * the k code units before the caret, as a reconversion does), `hold <text>` (text committed, and the range of
 * its code units taken from the view at once, as press-and-hold takes the held letter's), `chosen <text>` (text
 * committed over that range, the letter chosen later), `holdpick <text> <chosen>` (both in one call on the main
 * thread, so the letter is chosen before Lean's next text); each, and `rect`, logs where the candidate window goes
 * (content points from the top-left), and `replace` the text it replaced. Nothing leaves the process.
 * Objective-C (ARC): AppKit windows have no C or Lean API. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <stdio.h>
#include <string.h>
static NSWindow *g_other;
static NSRange g_held;  /* the range that `hold` took */
/* on 1: the other window key (made once); on 0: closed, the main window key again; logs the key state. */
void ideil_gui_inject_blur(int on) {
  ideil_gui_on_main(^{
    NSWindow *m = IDEIL_NSWINDOW();
    if (on && !g_other) {
      NSRect v = (m.screen ?: NSScreen.mainScreen).visibleFrame;
      g_other = [[NSWindow alloc] initWithContentRect:NSMakeRect(NSMaxX(v) - 200, NSMinY(v) + 20, 180, 40)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
      g_other.title = @"IDEiL test: another window";
      g_other.releasedWhenClosed = NO;
    }
    if (on) [g_other makeKeyAndOrderFront:nil];
    else if (g_other) { [g_other orderOut:nil]; g_other = nil; [m makeKeyAndOrderFront:nil]; }
    fprintf(stderr, "inject blur %d: main key=%d\n", on, m ? (int)m.isKeyWindow : -1);
  });
}
static void keych(int code, NSString *ch, NSEventModifierFlags f) {  /* a press and a release, characters ch */
  ideil_gui_on_main(^{
    NSWindow *m = IDEIL_NSWINDOW();
    if (!m.isKeyWindow) [m makeKeyWindow];  /* a hidden instance's window is not key until made so */
    for (int up = 0; up < 2 && m; up++) {  /* with Command to the window: AppKit gives a key equivalent */
      NSEvent *e = [NSEvent keyEventWithType:up ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:f timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:m.windowNumber context:nil
        characters:ch charactersIgnoringModifiers:ch isARepeat:NO keyCode:(unsigned short)code];
      if (f) [m sendEvent:e]; else [NSApp postEvent:e atStart:NO]; }  /* only to the key window */
    fprintf(stderr, "inject key %d key=%d\n", code, m ? (int)m.isKeyWindow : -1);
  });
}
void ideil_gui_inject_key(int code) { keych(code, @"", 0); }  /* a press and a release of key `code`, into the queue */
/* One of the lines above other than `key`; 1 when the line was one. */
int ideil_gui_inject_text(const char *line) {
  unsigned a = 0, n = 0, cp = 0; int k = 0; char t[200] = "", u[200] = "", cmd[4] = "";
  if (sscanf(line, "keych %u %x %3s", &n, &cp, cmd) >= 2) { unichar c = (unichar)cp; NSString *ch;
    ch = [NSString stringWithCharacters:&c length:1]; keych((int)n, ch, cmd[0] ? NSEventModifierFlagCommand : 0);
    return 1; }
  if (sscanf(line, "mark %u %u %199[^\n]", &a, &n, t) >= 2) k = 1;
  else if (sscanf(line, "commit %199[^\n]", t) == 1) k = 2;
  else if (!strncmp(line, "unmark", 6)) k = 3; else if (!strncmp(line, "rect", 4)) k = 4;
  else if (sscanf(line, "markrep %u", &n) == 1) k = 1; else if (sscanf(line, "replace %u %199[^\n]", &a, t) == 2) k = 5;
  else if (sscanf(line, "markover %u %199[^\n]", &a, t) == 2) k = 6;
  else if (sscanf(line, "holdpick %199s %199[^\n]", t, u) == 2) k = 9;
  else if (sscanf(line, "hold %199[^\n]", t) == 1) k = 7; else if (sscanf(line, "chosen %199[^\n]", t) == 1) k = 8;
  else return 0;
  NSString *s = k == 1 && !t[0] ? [@"" stringByPaddingToLength:n withString:@"a" startingAtIndex:0] : @(t) ?: @"";
  NSString *c2 = @(u) ?: @"";  /* the letter that `holdpick` chooses */
  ideil_gui_on_main(^{
    NSWindow *m = IDEIL_NSWINDOW(); NSView<NSTextInputClient> *v = (id)m.contentView;
    if (k == 1) [v setMarkedText:s selectedRange:NSMakeRange(a, n) replacementRange:NSMakeRange(NSNotFound, 0)];
    if (k == 2) [v insertText:s replacementRange:NSMakeRange(NSNotFound, 0)];
    if (k == 3) [v unmarkText];
    if (k == 5) { NSRange c = v.selectedRange, r = NSMakeRange(c.location - MIN(a, c.location), MIN(a, c.location));
      NSString *was = [v attributedSubstringForProposedRange:r actualRange:NULL].string;
      fprintf(stderr, "inject ime 5 replaced '%s'\n", was.UTF8String ?: ""); [v insertText:s replacementRange:r]; }
    if (k == 6) { NSUInteger c = v.selectedRange.location, u = MIN(a, c);
      [v setMarkedText:s selectedRange:NSMakeRange(s.length, 0) replacementRange:NSMakeRange(c - u, u)]; }
    if (k == 7 || k == 9) { [v insertText:s replacementRange:NSMakeRange(NSNotFound, 0)];
      NSUInteger c = v.selectedRange.location, u = MIN(s.length, c); g_held = NSMakeRange(c - u, u); }
    if (k == 8 || k == 9) [v insertText:k == 9 ? c2 : s replacementRange:g_held];
    NSRect r = [v firstRectForCharacterRange:NSMakeRange(0, 0) actualRange:NULL];
    r = [v convertRect:[m convertRectFromScreen:r] fromView:nil];
    fprintf(stderr, "inject ime %d rect %.0f %.0f %.0f %.0f marked %d\n", k, r.origin.x, r.origin.y, r.size.width,
      r.size.height, (int)v.hasMarkedText);
  });
  return 1;
}
#endif
