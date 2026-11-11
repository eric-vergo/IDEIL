/* Copyright (c) 2026 Eric Vergo. All rights reserved.
 * Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo
 * The Open Folder / Open File panel and the documents sent to the running app (`open -a IDEiL x`, a Dock or
 * Finder drop, Open With). After launch GLFW's application delegate has no application:openFiles:, so AppKit
 * would hand the event to NSDocumentController, whose error alert would run modally inside a main-thread job
 * and block the Lean thread; the first poll installs our own kAEOpenDocuments handler, which only queues the
 * paths. Objective-C (ARC): NSOpenPanel and the Apple Event manager are AppKit API on the main thread. */
#ifdef __APPLE__
#include "ideil_gui_mac.h"
#include <lean/lean.h>
/* An NSOpenPanel for one directory (folder) or one file of any type, starting in start_dir, run modally on
 * the main thread while the Lean thread waits; then the editor window is key again with its view first
 * responder. The chosen path, "" when cancelled. */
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
      p.message = folder ? @"Open a folder as the IDEiL workspace" : @"Open a file in IDEiL";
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
- (void)open:(NSAppleEventDescriptor *)ev reply:(NSAppleEventDescriptor *)reply {  /* queue the event's paths */
  NSAppleEventDescriptor *l = [ev paramDescriptorForKeyword:keyDirectObject];
  NSInteger n = l.numberOfItems;  /* a list (0 for a single file descriptor) */
  for (NSInteger i = n ? 1 : 0; i <= n; i++) {
    NSAppleEventDescriptor *d = n ? [l descriptorAtIndex:i] : l;
    NSString *p = [d coerceToDescriptorType:typeFileURL].fileURLValue.path;
    if (p.length) @synchronized (g_docs) { [g_docs addObject:p]; }
  }
}
@end
/* The documents received since the last call (the first call installs the handler); any thread. */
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
