/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
 * IDEiL.app's start-up, on the main thread before the Lean thread (from ideil_gui_entry, c/ideil_gui_main.c).
 * Outside a .app: nothing. Inside: IDEiL's own toolchain on PATH (nothing is run), and with no
 * argument NSApp runs until launching finished (a document Apple Event comes first): then chdir to the first
 * folder (or the last file's folder) and every document as an argument of the Lean `main`; none: no argument
 * (the Welcome tab). The native window later finds NSApp launched and keeps it. Objective-C (ARC): the open-document event
 * is a Cocoa API, and LaunchServices delivers the document to the process it started. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <unistd.h>
static NSString *g_lean; static NSArray<NSString *> *g_files;  /* $ELAN_HOME/bin/lean; the document */

/* PATH: IDEiL's own toolchain bin (con-leche, lean --server), ~/.elan/bin, Homebrew, then the old PATH. Nothing runs:
 * the start-up starts no program in the document's folder; a project's own toolchain runs by full path once the folder
 * is trusted. */
static void setupPath(void) {
  NSMutableArray *p = [NSMutableArray array];
  NSString *own = [g_lean.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"toolchains/" IDEIL_TOOLCHAIN_DIR];
  NSString *prefix = [NSFileManager.defaultManager fileExistsAtPath:[own stringByAppendingPathComponent:@"bin/lean"]] ? own : @"";
  if (prefix.length) [p addObject:[prefix stringByAppendingPathComponent:@"bin"]];
  [p addObjectsFromArray:@[g_lean.stringByDeletingLastPathComponent, @"/opt/homebrew/bin", @"/usr/local/bin"]];
  const char *old = getenv("PATH"); [p addObject:old ? @(old) : @"/usr/bin:/bin:/usr/sbin:/sbin"];
  setenv("PATH", [p componentsJoinedByString:@":"].UTF8String, 1);
}
@interface IdeilLaunch : NSObject <NSApplicationDelegate> @end
@implementation IdeilLaunch
- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)files {  /* the documents of the event */
  [app replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
  [self done:files];  /* every document of the event (a folder and a file: root + tab) */
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {  /* openFiles: comes first when a document came */
  [NSApp activateIgnoringOtherApps:YES]; if (!g_files) [self done:@[]];  /* no document: the Welcome tab */
}
- (void)done:(NSArray<NSString *> *)files {  /* leave [NSApp run]; the Lean thread starts next */
  if (g_files) return; g_files = files; [NSApp stop:nil];
  [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
    modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:YES];
}
@end

/* The argv the Lean `main` gets (`*argc` updated); `argv` itself outside a .app bundle. */
char **ideil_gui_cocoa_prelaunch(int *argc, char **argv) {
  @autoreleasepool {
    if (![NSBundle.mainBundle.bundlePath hasSuffix:@".app"]) return argv;
    const char *eh = getenv("ELAN_HOME");  /* elan's own variable, else ~/.elan (a test's HOME is a scratch one) */
    g_lean = eh && *eh ? [@(eh) stringByAppendingPathComponent:@"bin/lean"] : [NSHomeDirectory() stringByAppendingPathComponent:@".elan/bin/lean"];
    NSMutableArray<NSString *> *args = [NSMutableArray array];
    for (int i = 1; i < *argc; i++) if (strncmp(argv[i], "-psn_", 5) != 0) [args addObject:@(argv[i])];
    if (!args.count) {
      IdeilLaunch *l = [IdeilLaunch new]; NSApplication.sharedApplication.delegate = l;
      [NSApp run]; [args addObjectsFromArray:g_files];
    }
    NSString *file = args.lastObject; BOOL dir = NO;  /* a folder is the working directory */
    for (NSString *a in args) if ([NSFileManager.defaultManager fileExistsAtPath:a isDirectory:&dir] && dir) { file = a; break; }
    if (file && ![file hasPrefix:@"-"] && [NSFileManager.defaultManager fileExistsAtPath:file isDirectory:&dir])
      chdir((dir ? file : file.stringByDeletingLastPathComponent).fileSystemRepresentation);
    setupPath();
    char **out = calloc(args.count + 2, sizeof *out); out[0] = argv[0];
    for (NSUInteger i = 0; i < args.count; i++) out[i + 1] = strdup(args[i].fileSystemRepresentation);
    *argc = (int)args.count + 1;
    return out;
  }
}
#endif
