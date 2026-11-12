/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * IDEiL.app's start-up, on the main thread before the Lean thread (from ideil_gui_entry, c/ideil_gui_main.c).
 * Outside a .app: nothing. Inside: the elan check, the Lean toolchain on PATH (as scripts/env.sh), and with no
 * argument NSApp runs until launching finished (a document Apple Event comes first): then chdir to the first
 * folder (or the last file's folder) and every document as an argument of the Lean `main`; none: no argument
 * (the Welcome tab). GLFW later finds NSApp launched and keeps it. Objective-C (ARC): the open-document event
 * and the alert are Cocoa API, and LaunchServices delivers the document to the process it started. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#include <unistd.h>
static NSString *g_lean; static NSArray<NSString *> *g_files;  /* $ELAN_HOME/bin/lean; the document */

/* The trimmed standard output of running `cmd args` ("" when it cannot start or runs past `limit` seconds:
 * elan resolving a channel such as `stable` outside a project asks the network, 8-11 s on a slow link). */
static NSString *output(NSString *cmd, NSArray<NSString *> *args, NSTimeInterval limit) {
  NSTask *t = [NSTask new]; NSPipe *p = [NSPipe pipe];
  t.executableURL = [NSURL fileURLWithPath:cmd]; t.arguments = args; t.standardOutput = p;
  t.standardError = NSFileHandle.fileHandleWithNullDevice;
  if (![t launchAndReturnError:nil]) return @"";
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:limit];
  while (t.running && end.timeIntervalSinceNow > 0) usleep(20000);
  if (t.running) { [t terminate]; fprintf(stderr, "ideil: %s timed out; PATH without the toolchain's bin\n", cmd.UTF8String); return @""; }
  NSData *d = [p.fileHandleForReading readDataToEndOfFile]; [t waitUntilExit];
  return [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
/* Whether a lean-toolchain file is in the working directory or above it. */
static BOOL governed(void) {
  NSString *d = NSFileManager.defaultManager.currentDirectoryPath;
  for (; d.length > 1; d = d.stringByDeletingLastPathComponent)
    if ([NSFileManager.defaultManager fileExistsAtPath:[d stringByAppendingPathComponent:@"lean-toolchain"]]) return YES;
  return NO;
}
/* PATH: the real toolchain bin (con-leche, lean --server), ~/.elan/bin, Homebrew, then the old PATH. In a project
 * elan is asked in the document's folder (its lean-toolchain pins the toolchain without the network), at most 2 s;
 * outside one IDEiL's own toolchain directory is used and nothing runs (elan's default channel can mean the network,
 * and a lookup child would outlive a kill of the app). */
static void setupPath(void) {
  NSMutableArray *p = [NSMutableArray array];
  NSString *own = [g_lean.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"toolchains/" IDEIL_TOOLCHAIN_DIR];
  NSString *prefix = governed() ? output(g_lean, @[@"--print-prefix"], 2.0)
    : ([NSFileManager.defaultManager fileExistsAtPath:[own stringByAppendingPathComponent:@"bin/lean"]] ? own : @"");
  if (prefix.length) [p addObject:[prefix stringByAppendingPathComponent:@"bin"]];
  [p addObjectsFromArray:@[g_lean.stringByDeletingLastPathComponent, @"/opt/homebrew/bin", @"/usr/local/bin"]];
  const char *old = getenv("PATH"); [p addObject:old ? @(old) : @"/usr/bin:/bin:/usr/sbin:/sbin"];
  setenv("PATH", [p componentsJoinedByString:@":"].UTF8String, 1);
}
/* No elan: the install hint on stderr and, for a Finder launch, in an alert; then exit 1. */
static void __attribute__((noreturn)) noToolchain(void) {
  NSString *msg = @"IDEiL needs the Lean toolchain (elan) on this Mac.\n\ncurl https://elan.lean-lang.org/elan-init.sh -sSf | sh\nelan default leanprover/lean4:v4.35.0";
  fprintf(stderr, "%s\n", msg.UTF8String);
  if (!isatty(STDERR_FILENO)) {  /* Finder: stderr went to the log (c/ideil_gui_main.c) */
    [NSApplication sharedApplication];
    NSAlert *a = [NSAlert new]; a.messageText = @"Lean toolchain not found"; a.informativeText = msg; [a runModal];
  }
  exit(1);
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
    if (access(g_lean.fileSystemRepresentation, X_OK) != 0) noToolchain();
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
    setupPath();  /* after the chdir: a project's lean-toolchain answers at once */
    char **out = calloc(args.count + 2, sizeof *out); out[0] = argv[0];
    for (NSUInteger i = 0; i < args.count; i++) out[i + 1] = strdup(args[i].fileSystemRepresentation);
    *argc = (int)args.count + 1;
    return out;
  }
}
#endif
