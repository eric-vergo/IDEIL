/* IDEIL test-launch Apple Event guard (round 5 F-3, docs/decisions/WP5-F3-shutdown-incident.md). Not linked
 * into any product: tests/gui/mac_tap_check.sh builds it into a dylib and starts its instance with
 * DYLD_INSERT_LIBRARIES (the binary has no hardened runtime). Under 100 lines; see docs/PURITY.md.
 * Interposes AESendMessage: every Apple Event the process would send is logged (class, id, a
 * backtrace) to $IDEIL_AEGUARD_LOG and refused, so a test instance can never ask loginwindow to
 * shut down, restart, log out or sleep. */
#ifdef __APPLE__
#include <CoreServices/CoreServices.h>
#include <execinfo.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
static OSStatus my_send(const AppleEvent *ev, AppleEvent *reply, AESendMode mode, long timeout) {
  OSType cls = 0, eid = 0; DescType t; Size sz;
  AEGetAttributePtr(ev, keyEventClassAttr, typeType, &t, &cls, sizeof cls, &sz);
  AEGetAttributePtr(ev, keyEventIDAttr, typeType, &t, &eid, sizeof eid, &sz);
  const char *p = getenv("IDEIL_AEGUARD_LOG");
  int fd = p ? open(p, O_WRONLY | O_CREAT | O_APPEND, 0644) : 2;
  char b[64]; int n = snprintf(b, sizeof b, "AE %.4s %.4s\n", (char *)&(OSType){OSSwapHostToBigInt32(cls)}, (char *)&(OSType){OSSwapHostToBigInt32(eid)});
  write(fd, b, n);
  void *bt[64]; int k = backtrace(bt, 64); backtrace_symbols_fd(bt, k, fd);
  int deny = 1;  /* every Apple Event, logged and refused */
  if (deny) write(fd, "DENIED\n", 7);
  if (fd != 2) close(fd);
  if (deny) return errAEEventNotPermitted;
  return AESendMessage(ev, reply, mode, timeout);
}
__attribute__((used)) static struct { const void *n, *o; } interposers[] __attribute__((section("__DATA,__interpose"))) = {
  {(const void *)my_send, (const void *)AESendMessage}};
#endif
