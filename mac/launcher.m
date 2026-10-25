/* IDEIL.app launcher (macOS only; built by scripts/bundle-app.sh, see docs/MAC-APP.md).
 * Finder starts an app with no arguments and delivers its document as an Apple Event, which
 * ideil-gui (Lean + raylib) never sees. This small Cocoa process takes the document (Open With,
 * a file dropped on the icon, `open -a IDEIL f.lean`) or asks for one, puts the Lean toolchain
 * on PATH as scripts/env.sh does, and exec()s Contents/MacOS/ideil-gui in place: same pid,
 * same Dock tile. With arguments (`open IDEIL.app --args f.lean`, or run from a shell) it
 * execs at once and Cocoa is never started. docs/PURITY.md lists this file. */
#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <mach-o/dyld.h>
#include <unistd.h>

static NSString *g_exe, *g_lean;  /* Contents/MacOS/ideil-gui; ~/.elan/bin/lean */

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

static void __attribute__((noreturn)) launch(NSArray<NSString *> *args) {
  setupPath();
  NSString *file = args.lastObject;
  if (file && ![file hasPrefix:@"-"]) chdir(file.stringByDeletingLastPathComponent.fileSystemRepresentation);
  const char *argv[args.count + 2];
  argv[0] = g_exe.fileSystemRepresentation;
  for (NSUInteger i = 0; i < args.count; i++) argv[i + 1] = args[i].fileSystemRepresentation;
  argv[args.count + 1] = NULL;
  execv(argv[0], (char *const *)argv);
  NSLog(@"IDEIL: exec %@ failed: %s", g_exe, strerror(errno));
  exit(1);
}

static void __attribute__((noreturn)) noToolchain(void) {
  NSString *msg = @"IDEIL needs the Lean toolchain (elan) on this Mac.\n\ncurl https://elan.lean-lang.org/elan-init.sh -sSf | sh\nelan default leanprover/lean4:v4.35.0";
  fprintf(stderr, "%s\n", msg.UTF8String);
  if (!isatty(STDERR_FILENO)) {
    [NSApplication sharedApplication];
    NSAlert *a = [NSAlert new]; a.messageText = @"Lean toolchain not found"; a.informativeText = msg; [a runModal];
  }
  exit(1);
}

@interface Launcher : NSObject <NSApplicationDelegate> @end
@implementation Launcher
- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)files {
  [app replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
  launch(@[files.firstObject]);
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
  [NSApp activateIgnoringOtherApps:YES];
  [self performSelector:@selector(ask) withObject:nil afterDelay:0.3];  /* openFiles: wins if a document came */
}
- (void)ask {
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
  launch(@[p.URL.path]);
}
@end

int main(int argc, char **argv) {
  @autoreleasepool {
    char buf[4096]; uint32_t n = sizeof buf;
    _NSGetExecutablePath(buf, &n);
    g_exe = [@(buf).stringByResolvingSymlinksInPath.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"ideil-gui"];
    g_lean = [NSHomeDirectory() stringByAppendingPathComponent:@".elan/bin/lean"];
    if (access(g_lean.fileSystemRepresentation, X_OK) != 0) noToolchain();
    NSMutableArray *args = [NSMutableArray array];
    for (int i = 1; i < argc; i++) if (strncmp(argv[i], "-psn_", 5) != 0) [args addObject:@(argv[i])];
    if (args.count) launch(args);
    Launcher *l = [Launcher new]; NSApplication.sharedApplication.delegate = l;
    [NSApp run];
  }
  return 0;
}
