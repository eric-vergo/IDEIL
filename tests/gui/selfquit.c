/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A test-only library for the `system-quit` flow of tests/gui/app-flows.sh: loaded into a hidden test instance
 * of ideil-gui (DYLD_INSERT_LIBRARIES), it waits until the file SELFQUIT_WHEN exists (the runner makes it once the
 * flow reached its state), then sends the process ITSELF, addressed by its own pid, the Quit Application Apple
 * event that the Dock's Quit and a log-out send. No other process receives anything. It logs to SELFQUIT_LOG.
 * Never part of the product: the flow compiles it into its scratch folder. C: the Apple event manager is a
 * C API, and the event must come from inside the process to reach only it. */
#include <CoreServices/CoreServices.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

/* one line `selfquit: <what> <value>` appended to SELFQUIT_LOG (stderr when unset) */
static void note(const char *what, long v) {
  const char *p = getenv("SELFQUIT_LOG");
  FILE *f = p ? fopen(p, "a") : stderr;
  if (!f) return;
  fprintf(f, "selfquit: %s %ld\n", what, v);
  if (p) fclose(f);
}

/* the waiting thread: SELFQUIT_WHEN polled every 50 ms for at most 3 minutes, then the event to this pid */
static void *run(void *arg) {
  (void)arg;
  const char *when = getenv("SELFQUIT_WHEN");
  int i = 0;
  while (access(when, F_OK) != 0) {
    if (++i > 3600) { note("no trigger file, nothing sent", 0); return NULL; }
    usleep(50000);
  }
  pid_t pid = getpid();
  AEAddressDesc target;
  AppleEvent ev, reply = {typeNull, NULL};
  OSErr e = AECreateDesc(typeKernelProcessID, &pid, sizeof pid, &target);
  if (e == noErr) e = AECreateAppleEvent(kCoreEventClass, kAEQuitApplication, &target,
                                         kAutoGenerateReturnID, kAnyTransactionID, &ev);
  note("sending the quit event to its own pid", (long)pid);
  if (e == noErr) e = AESendMessage(&ev, &reply, kAENoReply, kAEDefaultTimeout);
  note("sent, status", (long)e);
  return NULL;
}

/* at load: the thread, only when SELFQUIT_WHEN names a trigger file */
__attribute__((constructor)) static void start(void) {
  if (!getenv("SELFQUIT_WHEN")) return;
  pthread_t t;
  if (pthread_create(&t, NULL, run, NULL) == 0) pthread_detach(t);
}
