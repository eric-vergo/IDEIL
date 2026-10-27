/* IDEIL Open Folder / Open File panel (WP4-W1), linked only into ideil-gui. Objective-C, ARC.
 * Under 100 lines; see docs/PURITY.md ("Objective-C shims").
 * - ideil_gui_pick_path(folder, startDir): an NSOpenPanel choosing one directory (folder) or one
 *   file (any type: Markdown, TOML, images open too), starting in startDir, run modally on the main thread
 *   (ideil_gui_on_main: the Lean thread waits, no frame is drawn meanwhile; the GLFW window
 *   repaints on the next frame). Returns the chosen path, "" when cancelled.
 * - Keys typed while the panel is up go to the panel (the key window): the menu shim's -fire:
 *   ignores key equivalents when the key window is not the main window (c/ideil_gui_menu.m). */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <lean/lean.h>
void ideil_gui_on_main(void (^b)(void));  /* c/ideil_gui_main.c */

LEAN_EXPORT lean_obj_res ideil_gui_pick_path(uint8_t folder, b_lean_obj_arg start_dir, lean_obj_arg w) {
  __block NSString *out = @"";
  @autoreleasepool {
    NSString *dir = @(lean_string_cstr(start_dir));
    ideil_gui_on_main(^{ @autoreleasepool {  /* the main thread's job loop has no pool */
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
      [NSApp.mainWindow makeKeyAndOrderFront:nil];  /* the editor window takes the keys again */
    }});
  }
  return lean_io_result_mk_ok(lean_mk_string(out.UTF8String ? out.UTF8String : ""));
}
#endif
