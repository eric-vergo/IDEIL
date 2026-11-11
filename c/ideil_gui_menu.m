/* IDEiL macOS menu bar and activation (WP3-U3), linked only into ideil-gui. Objective-C, ARC.
 * Under 100 lines; see docs/PURITY.md ("Objective-C shims (macOS menu bar)").
 * - ideil_gui_cocoa_activate (from ideil_gui_init, main thread, after InitWindow): a regular
 *   Dock app, frontmost (nothing else activates a raw `ideil-gui` started from a shell).
 * - ideil_gui_menu_build: the NSMenu bar from IdeilGui.Menu.encode, one entry per line
 *   "menu\ttitle\tkeyspec\tid". keyspec: a modifier digit (1 Cmd, 2 Shift, 4 Option) and the key
 *   equivalent; id: a number (the item queues it) or a native selector ("hide:", nil target).
 *   Menus other than the first (App) and Window get a delegate that claims no key equivalent,
 *   so their keys stay visible but reach the editor through GLFW as before (Cmd-V in the find
 *   bar pastes into the query); App/Window keep Cmd-H, Cmd-Q (queued: Quit asks first), Cmd-M.
 * - -fire: runs inside glfwPollEvents (main thread) and pushes [sender tag] into a 64-slot ring;
 *   F-1: the delegate does not stop AppKit from firing items on their key equivalents, so -fire:
 *   marks those (bit 16) and Lean turns them back into the key; with a panel or a web window
 *   (B3, B8 "ideil.web*") key it ignores them but Cmd-W closes it (and Cmd-Q quits from a web
 *   window); B8: a focused page takes its edit keys; ideil_gui_menu_poll drains (g_mu). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
#include <pthread.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */
BOOL ideil_webview_key(NSMenuItem *it);   /* c/ideil_gui_webview3.m */
#define RING 64
static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static unsigned g_ring[RING], g_head = 0, g_tail = 0;
@interface IdeilMenuTarget : NSObject <NSMenuDelegate> @end
@implementation IdeilMenuTarget
- (void)fire:(NSMenuItem *)sender {  /* F-1: bit 16 = from a key equivalent (IdeilGui.Menu.eventOf) */
  BOOL key = NSApp.currentEvent.type == NSEventTypeKeyDown;
  if (key && ideil_webview_key(sender)) return;  /* B8: Cmd-C/V/X/A/Z/F in a focused page */
  NSWindow *kw = NSApp.keyWindow;  /* F-1 (QA6-106): keys typed in a panel (About) stay there */
  BOOL web = [kw.identifier hasPrefix:@"ideil.web"];  /* B3/B8: a key web window is main too */
  if (key && kw && (web || kw != NSApp.mainWindow)) {
    if ([sender.keyEquivalent isEqualToString:@"w"]) [kw performClose:nil];
    if (!web || ![sender.keyEquivalent isEqualToString:@"q"]) return;
  }
  pthread_mutex_lock(&g_mu);
  if (g_tail - g_head < RING) g_ring[g_tail++ % RING] = (unsigned)sender.tag | (key ? 1u << 16 : 0);
  pthread_mutex_unlock(&g_mu);
}
- (BOOL)menuHasKeyEquivalent:(NSMenu *)menu forEvent:(NSEvent *)event target:(id *)target
    action:(SEL *)action {
  return NO;
}
@end
static IdeilMenuTarget *g_target;
void ideil_gui_cocoa_activate(void) {
  [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
  [NSApp activateIgnoringOtherApps:YES];
}
static NSMenuItem *item(NSArray<NSString *> *f) {
  NSString *k = f[2];
  NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:f[1] action:NULL
    keyEquivalent:k.length > 1 ? [k substringFromIndex:1] : @""];
  if (k.length > 1) {
    int m = [k characterAtIndex:0] - '0';
    it.keyEquivalentModifierMask = (m & 1 ? NSEventModifierFlagCommand : 0) |
      (m & 2 ? NSEventModifierFlagShift : 0) | (m & 4 ? NSEventModifierFlagOption : 0);
  }
  if ([f[3] hasSuffix:@":"]) it.action = NSSelectorFromString(f[3]);
  else { it.action = @selector(fire:); it.target = g_target; it.tag = f[3].integerValue; }
  return it;
}

LEAN_EXPORT lean_obj_res ideil_gui_menu_build(b_lean_obj_arg items, lean_obj_arg w) {
  @autoreleasepool {
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  for (size_t i = 0; i < lean_array_size(items); i++)
    [lines addObject:@(lean_string_cstr(lean_array_get_core(items, i)))];
  ideil_gui_on_main(^{ @autoreleasepool {  /* the main thread's job loop has no pool */
    if (!g_target) g_target = [IdeilMenuTarget new];
    NSMenu *bar = [NSMenu new], *cur = nil, *win = nil, *hlp = nil;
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

LEAN_EXPORT lean_obj_res ideil_gui_menu_poll(lean_obj_arg w) {
  lean_object *a = lean_mk_empty_array();
  pthread_mutex_lock(&g_mu);
  while (g_head != g_tail) a = lean_array_push(a, lean_box(g_ring[g_head++ % RING]));
  pthread_mutex_unlock(&g_mu);
  return lean_io_result_mk_ok(a);
}
#endif
