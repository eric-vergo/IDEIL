/* IDEIL Open Folder / Open File panel (WP4-W1) and documents sent to the running app (F-1,
 * QA7-101), linked only into ideil-gui. Objective-C, ARC. Under 100 lines; see docs/PURITY.md
 * ("Objective-C shims").
 * - ideil_gui_pick_path(folder, startDir): an NSOpenPanel choosing one directory (folder) or one
 *   file (any type: Markdown, TOML, images open too), starting in startDir, run modally on the main thread
 *   (ideil_gui_on_main: the Lean thread waits, no frame is drawn meanwhile; the GLFW window
 *   repaints on the next frame). Returns the chosen path, "" when cancelled.
 * - Keys typed while the panel is up go to the panel (the key window): the menu shim's -fire:
 *   ignores key equivalents when the key window is not the main window (c/ideil_gui_menu.m).
 *   F-1 (QA7-102): afterwards the editor window (the key window from before) is made key again
 *   and its view first responder, so keys reach the editor without a click.
 * - ideil_gui_open_poll(): the paths of the open-documents Apple Events (`open -a IDEIL x`, a Dock
 *   or Finder drop, Finder's Open With) received since the last call. F-1 (QA7-101): after
 *   launch GLFW's application delegate has no application:openFiles:, so AppKit gave the event
 *   to NSDocumentController, which failed and ran an error NSAlert modally inside whatever main
 *   thread job was running (the idle peek): the Lean thread waited for that job forever. The
 *   first poll installs our own kAEOpenDocuments handler (replacing NSApplication's: it covers
 *   openFile:, openFiles: and openURLs:), which only queues the paths. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */

LEAN_EXPORT lean_obj_res ideil_gui_pick_path(uint8_t folder, b_lean_obj_arg start_dir, lean_obj_arg w) {
  __block NSString *out = @"";
  @autoreleasepool {
    NSString *dir = @(lean_string_cstr(start_dir));
    ideil_gui_on_main(^{ @autoreleasepool {  /* the main thread's job loop has no pool */
      NSWindow *editor = NSApp.keyWindow ?: NSApp.mainWindow ?: NSApp.windows.firstObject;
      NSOpenPanel *p = [NSOpenPanel openPanel];
      p.canChooseDirectories = folder != 0;
      p.canChooseFiles = folder == 0;
      p.allowsMultipleSelection = NO;
      p.canCreateDirectories = folder != 0;
      p.message = folder ? @"Open a folder as the IDEIL workspace" : @"Open a file in IDEIL";
      p.prompt = @"Open";
      BOOL isDir = NO;
      if (dir.length && [NSFileManager.defaultManager fileExistsAtPath:dir isDirectory:&isDir] && isDir)
        p.directoryURL = [NSURL fileURLWithPath:dir isDirectory:YES];
      [NSApp activateIgnoringOtherApps:YES];
      if ([p runModal] == NSModalResponseOK && p.URL.path) out = [p.URL.path copy];
      [p orderOut:nil];
      [NSApp activateIgnoringOtherApps:YES];  /* the editor window takes the keys again */
      [editor makeKeyAndOrderFront:nil];
      [editor makeFirstResponder:editor.contentView];
    }});
  }
  return lean_io_result_mk_ok(lean_mk_string(out.UTF8String ? out.UTF8String : ""));
}

static NSMutableArray<NSString *> *g_docs;  /* guarded by @synchronized (g_docs) */
@interface IdeilDocs : NSObject @end
@implementation IdeilDocs
- (void)open:(NSAppleEventDescriptor *)ev reply:(NSAppleEventDescriptor *)reply {
  NSAppleEventDescriptor *l = [ev paramDescriptorForKeyword:keyDirectObject];
  NSInteger n = l.numberOfItems;  /* a list (0 for a single file descriptor) */
  for (NSInteger i = n ? 1 : 0; i <= n; i++) {
    NSAppleEventDescriptor *d = n ? [l descriptorAtIndex:i] : l;
    NSString *p = [d coerceToDescriptorType:typeFileURL].fileURLValue.path;
    if (p.length) @synchronized (g_docs) { [g_docs addObject:p]; }
  }
}
@end

LEAN_EXPORT lean_obj_res ideil_gui_open_poll(lean_obj_arg w) {
  static IdeilDocs *target;
  if (!target) {  /* the first frame's poll: GLFW has finished launching NSApp */
    g_docs = [NSMutableArray array];
    ideil_gui_on_main(^{
      target = [IdeilDocs new];
      [NSAppleEventManager.sharedAppleEventManager setEventHandler:target
        andSelector:@selector(open:reply:) forEventClass:kCoreEventClass andEventID:kAEOpenDocuments];
    });
  }
  lean_object *a = lean_mk_empty_array();
  @synchronized (g_docs) {
    for (NSString *p in g_docs) a = lean_array_push(a, lean_mk_string(p.fileSystemRepresentation));
    [g_docs removeAllObjects];
  }
  return lean_io_result_mk_ok(a);
}
#endif
