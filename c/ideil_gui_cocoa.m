/* IDEIL.app start-up (WP3-U3b; was mac/launcher.m), linked only into ideil-gui; ObjC, ARC, see
 * docs/PURITY.md. ideil_gui_entry (c/ideil_gui_main.c) calls ideil_gui_cocoa_prelaunch on the main
 * thread before the Lean thread. Outside a .app: nothing. Inside IDEIL.app: elan check, the Lean
 * toolchain on PATH (as scripts/env.sh), and with no file argument NSApp runs until the document
 * Apple Event comes or the user picks a file (Open… / New… / Quit after 0.3 s); then chdir to its
 * folder and argv for the Lean `main`. GLFW later finds NSApp finished launching and keeps it. */
#ifdef __APPLE__
#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <unistd.h>

static NSString *g_lean; static NSArray<NSString *> *g_files;  /* ~/.elan/bin/lean; the document */

static NSString *output(NSString *cmd, NSArray<NSString *> *args) {
  NSTask *t = [NSTask new]; NSPipe *p = [NSPipe pipe];
  t.executableURL = [NSURL fileURLWithPath:cmd]; t.arguments = args; t.standardOutput = p;
  t.standardError = NSFileHandle.fileHandleWithNullDevice;
  if (![t launchAndReturnError:nil]) return @"";
  NSData *d = [p.fileHandleForReading readDataToEndOfFile]; [t waitUntilExit];
  return [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

/* PATH: the real toolchain bin (con-leche, lean --server), ~/.elan/bin, Homebrew, then the old PATH. */
static void setupPath(void) {
  NSMutableArray *p = [NSMutableArray array];
  NSString *prefix = output(g_lean, @[@"--print-prefix"]);
  if (prefix.length) [p addObject:[prefix stringByAppendingPathComponent:@"bin"]];
  [p addObjectsFromArray:@[g_lean.stringByDeletingLastPathComponent, @"/opt/homebrew/bin", @"/usr/local/bin"]];
  const char *old = getenv("PATH");
  [p addObject:old ? @(old) : @"/usr/bin:/bin:/usr/sbin:/sbin"];
  setenv("PATH", [p componentsJoinedByString:@":"].UTF8String, 1);
}

static void __attribute__((noreturn)) noToolchain(void) {
  NSString *msg = @"IDEIL needs the Lean toolchain (elan) on this Mac.\n\ncurl https://elan.lean-lang.org/elan-init.sh -sSf | sh\nelan default leanprover/lean4:v4.35.0";
  fprintf(stderr, "%s\n", msg.UTF8String);
  if (!isatty(STDERR_FILENO)) {  /* Finder: stderr went to the log (c/ideil_gui_main.c) */
    [NSApplication sharedApplication];
    NSAlert *a = [NSAlert new]; a.messageText = @"Lean toolchain not found"; a.informativeText = msg; [a runModal];
  }
  exit(1);
}

@interface IdeilLaunch : NSObject <NSApplicationDelegate> @end
@implementation IdeilLaunch
- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)files {
  [app replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
  [self done:@[files.firstObject]];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {  /* openFiles: comes first when a document came */
  [NSApp activateIgnoringOtherApps:YES]; if (g_files) return;
  [self performSelector:@selector(ask) withObject:nil afterDelay:0.3];
}
- (void)done:(NSArray<NSString *> *)files {  /* leave [NSApp run]; the Lean thread starts next */
  if (g_files) return; g_files = files;
  [NSObject cancelPreviousPerformRequestsWithTarget:self]; [NSApp stop:nil];
  [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
    modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:YES];
}
- (void)ask { if (g_files) return;
  NSAlert *a = [NSAlert new];
  a.messageText = @"IDEIL"; a.informativeText = @"Open a Lean file, or start a new one.";
  [a addButtonWithTitle:@"Open…"]; [a addButtonWithTitle:@"New…"]; [a addButtonWithTitle:@"Quit"];
  NSModalResponse r = [a runModal];
  UTType *lean = [UTType typeWithFilenameExtension:@"lean"];
  NSSavePanel *p = r == NSAlertFirstButtonReturn ? [NSOpenPanel openPanel] : [NSSavePanel savePanel];
  if (r == NSAlertThirdButtonReturn) exit(0);
  if (lean) p.allowedContentTypes = @[lean];
  p.allowsOtherFileTypes = YES; p.nameFieldStringValue = @"Untitled.lean";
  if ([p runModal] != NSModalResponseOK) exit(0);
  if (r == NSAlertSecondButtonReturn)
    [NSFileManager.defaultManager createFileAtPath:p.URL.path contents:[NSData data] attributes:nil];
  [self done:@[p.URL.path]];
}
@end

/* The argv the Lean `main` gets (`*argc` updated); `argv` itself outside a .app bundle. */
char **ideil_gui_cocoa_prelaunch(int *argc, char **argv) {
  @autoreleasepool {
    if (![NSBundle.mainBundle.bundlePath hasSuffix:@".app"]) return argv;
    g_lean = [NSHomeDirectory() stringByAppendingPathComponent:@".elan/bin/lean"];
    if (access(g_lean.fileSystemRepresentation, X_OK) != 0) noToolchain();
    NSMutableArray<NSString *> *args = [NSMutableArray array];
    for (int i = 1; i < *argc; i++) if (strncmp(argv[i], "-psn_", 5) != 0) [args addObject:@(argv[i])];
    setupPath();
    if (!args.count) {
      IdeilLaunch *l = [IdeilLaunch new]; NSApplication.sharedApplication.delegate = l;
      [NSApp run]; [args addObjectsFromArray:g_files];
    }
    NSString *file = args.lastObject;
    if (file && ![file hasPrefix:@"-"]) chdir(file.stringByDeletingLastPathComponent.fileSystemRepresentation);
    char **out = calloc(args.count + 2, sizeof *out); out[0] = argv[0];
    for (NSUInteger i = 0; i < args.count; i++) out[i + 1] = strdup(args[i].fileSystemRepresentation);
    *argc = (int)args.count + 1;
    return out;
  }
}
#endif
