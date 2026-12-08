/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * The macOS menu bar and activation. The bar is built from IdeilGui.Menu.encode's lines
 * "menu\ttitle\tkeyspec\tid" (keyspec: a modifier character, '0' + 1 Cmd 2 Shift 4 Option 8 Control,
 * then the key; id: a number the item queues, or a native selector such as "hide:" with a nil target).
 * Menus other than the App and Window menus claim no key equivalent, so their keys reach the editor through the
 * native view; AppKit still fires items on their equivalents, so those are marked (bit 16) and Lean turns them back
 * into the key. An item is fired by its key only inside the bar's key-equivalent dispatch (performKeyEquivalent:),
 * never because AppKit's current event is a key press: an item chosen by the mouse, VoiceOver or Help's search while
 * an old key press is current is its command. With a panel or a web window key, keys fire no item but Cmd-W closes
 * it (and Cmd-Q quits from a web window); a focused page gets its edit keys first. Items fire on the main thread
 * into a 64-slot ring that ideil_gui_menu_poll drains (any thread, under g_mu), after the input method's marked text
 * is committed (as after a key with Command). Menus and items are Lean's. Objective-C (ARC): NSMenu, target/action. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
#include <pthread.h>
#define RING 64
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static unsigned g_ring[RING], g_head = 0, g_tail = 0;
static int g_bykey;  /* inside the bar's key-equivalent dispatch (main thread) */
@interface IdeilMenuBar : NSMenu @end
@implementation IdeilMenuBar  /* the items that AppKit fires inside it are fired by their key equivalent */
- (BOOL)performKeyEquivalent:(NSEvent *)e { g_bykey++; BOOL r = [super performKeyEquivalent:e]; g_bykey--; return r; }
@end
@interface IdeilMenuTarget : NSObject <NSMenuDelegate> @end
@implementation IdeilMenuTarget
- (void)fire:(NSMenuItem *)sender {  /* queue the item's id; bit 16 = from a key equivalent (Menu.eventOf) */
  BOOL key = g_bykey > 0;
  if (key && ideil_webview_key(sender)) return;  /* Cmd-C/V/X/A/Z/F in a focused page */
  NSWindow *kw = NSApp.keyWindow;  /* keys typed in a panel (About) stay there */
  BOOL web = [kw.identifier hasPrefix:@"ideil.web"];  /* a key web window is main too */
  if (key && kw && (web || kw != NSApp.mainWindow)) {
    if ([sender.keyEquivalent isEqualToString:@"w"]) [kw performClose:nil];
    if (!web || ![sender.keyEquivalent isEqualToString:@"q"]) return;
  }
  ideil_native_mark_commit(); pthread_mutex_lock(&g_mu);  /* marked text goes in first, as before a key */
  if (g_tail - g_head < RING) g_ring[g_tail++ % RING] = (unsigned)sender.tag | (key ? 1u << 16 : 0);
  pthread_mutex_unlock(&g_mu);
}
/* menuHasKeyEquivalent: the menu claims none, so the key goes on to the editor's view. */
- (BOOL)menuHasKeyEquivalent:(NSMenu *)menu forEvent:(NSEvent *)event target:(id *)target action:(SEL *)action { return NO; }
@end
static IdeilMenuTarget *g_target;
int ideil_gui_background(void);  /* c/ideil_gui_bg.m: a test instance that never activates */
void ideil_gui_cocoa_activate(void) {  /* main thread: a regular Dock app, frontmost (never under IDEIL_GUI_BACKGROUND=1) */
  if (ideil_gui_background()) return;
  [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; [NSApp activateIgnoringOtherApps:YES];
}
static NSMenuItem *item(NSArray<NSString *> *f) {  /* one item from a line's fields */
  NSString *k = f[2];
  NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:f[1] action:NULL keyEquivalent:k.length > 1 ? [k substringFromIndex:1] : @""];
  if (k.length > 1) {
    int m = [k characterAtIndex:0] - '0';
    it.keyEquivalentModifierMask = (m & 1 ? NSEventModifierFlagCommand : 0) |
      (m & 2 ? NSEventModifierFlagShift : 0) | (m & 4 ? NSEventModifierFlagOption : 0) |
      (m & 8 ? NSEventModifierFlagControl : 0);
  }
  if ([f[3] hasSuffix:@":"]) it.action = NSSelectorFromString(f[3]);
  else { it.action = @selector(fire:); it.target = g_target; it.tag = f[3].integerValue; }
  return it;
}
/* The whole bar from the encoded lines, on the main thread (replaces the previous bar). */
LEAN_EXPORT lean_obj_res ideil_gui_menu_build(b_lean_obj_arg items, lean_obj_arg w) {
  @autoreleasepool {
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  for (size_t i = 0; i < lean_array_size(items); i++)
    [lines addObject:@(lean_string_cstr(lean_array_get_core(items, i)))];
  ideil_gui_on_main(^{ @autoreleasepool {
    if (!g_target) g_target = [IdeilMenuTarget new];
    NSMenu *bar = [IdeilMenuBar new], *cur = nil, *win = nil, *hlp = nil;
    NSString *name = nil;
    for (NSString *l in lines) {
      NSArray<NSString *> *f = [l componentsSeparatedByString:@"\t"];
      if (f.count < 4) continue;
      if (![f[0] isEqualToString:name]) {
        name = f[0]; cur = [[NSMenu alloc] initWithTitle:name];
        NSMenuItem *top = [NSMenuItem new]; top.submenu = cur; [bar addItem:top];
        if ([name isEqualToString:@"Window"]) win = cur;
        else if (bar.numberOfItems > 1) cur.delegate = g_target;
        if ([name isEqualToString:@"Help"]) hlp = cur;
      }
      [cur addItem:f[1].length ? item(f) : NSMenuItem.separatorItem];
    }
    NSApp.mainMenu = bar;
    if (win) NSApp.windowsMenu = win; if (hlp) NSApp.helpMenu = hlp;  /* Help: + search field */
  }});
  }
  return lean_io_result_mk_ok(lean_box(0));
}
/* The item ids fired since the last call, in order. */
LEAN_EXPORT lean_obj_res ideil_gui_menu_poll(lean_obj_arg w) {
  lean_object *a = lean_mk_empty_array();
  pthread_mutex_lock(&g_mu);
  while (g_head != g_tail) a = lean_array_push(a, lean_box(g_ring[g_head++ % RING]));
  pthread_mutex_unlock(&g_mu);
  return lean_io_result_mk_ok(a);
}
#endif
