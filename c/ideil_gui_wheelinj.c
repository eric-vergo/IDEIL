/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Test hook: scroll events through the window's own input path. With IDEIL_GUI_INJECT=<file> (the file
 * c/ideil_gui_inject.m follows for taps; it ignores these lines) a thread follows the file for
 *   wheel <x> <y> <l|p> <ms> <dx>,<dy> [<dx>,<dy> ...]
 * and, on the main thread, moves the window's pointer to content point (x, y) and hands each delta to the
 * call the window's scrollWheel: ends in (GLFW's _glfwInputScroll, c/ideil_gui_mbtn.c; the native view's
 * queue, c/ideil_gui_ninput.m), so IDEiL's scroll handling runs exactly as for an OS event. `l`: the deltas are lines (a mouse
 * notch is 1); `p`: points of a precise device, multiplied by 0.1 first as scrollWheel: does for
 * hasPreciseScrollingDeltas. `ms` apart (fractions allowed: 8.333 is a 120 Hz stream) on a grid of
 * absolute times from the first, so the time a delivery waits for the main thread is not added to the
 * next gap; 0: all in one main-thread job, so they reach one frame. Not covered: AppKit's
 * routing and scrollWheel:'s reading of the NSEvent. Nothing leaves the process. C: a file follower. */
#ifdef __APPLE__
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "ideil_gui.h"
/* The window's input path (c/ideil_gui_mbtn.c on GLFW, c/ideil_gui_ninput.m on the native view), main
 * thread: the pointer to content point (x, y); one scroll event of offsets (dx, dy). */
void ideil_gui_wheel_at(double x, double y); void ideil_gui_wheel_one(double dx, double dy);
#define NV 512
static double g_dx[NV], g_dy[NV];
/* Parse one `wheel` line into the arrays; the number of deltas (0: not a wheel line). */
static int parse(const char *line, double *x, double *y, char *unit, double *ms) {
  int off = 0;
  if (sscanf(line, "wheel %lf %lf %c %lf %n", x, y, unit, ms, &off) < 4 || !off) return 0;
  int n = 0; const char *p = line + off; double a, b; int k;
  while (n < NV && sscanf(p, "%lf,%lf%n", &a, &b, &k) == 2) {
    double f = *unit == 'p' ? 0.1 : 1.0;  /* scrollWheel: (GLFW's and the native view's): precise x 0.1 */
    g_dx[n] = a * f; g_dy[n] = b * f; n++; p += k;
  }
  return n;
}
/* Main thread: the pointer, then deltas i..j-1 as the window delivers them (both zero: skipped, as GLFW
 * and AppKit skip an event without a delta). */
static void deliver(double x, double y, int i, int j) {
  __block int a = i, b = j; __block double px = x, py = y;
  MAIN(ideil_gui_wheel_at(px, py);
    for (int k = a; k < b; k++) if (g_dx[k] != 0 || g_dy[k] != 0) ideil_gui_wheel_one(g_dx[k], g_dy[k]););
}
static void *follow(void *arg) {  /* the follower thread: new complete lines, every 20 ms */
  const char *path = arg; long off = 0; char line[8192];
  for (;;) {
    FILE *f = fopen(path, "r");
    if (f) {
      fseek(f, off, SEEK_SET);
      while (fgets(line, sizeof line, f)) {
        if (!strchr(line, '\n')) break;  /* a line still being written */
        off = ftell(f);
        double x, y, ms = 0; char unit = 'l'; int n = parse(line, &x, &y, &unit, &ms);
        if (!n) continue;
        fprintf(stderr, "inject wheel %d events %c %g ms\n", n, unit, ms);
        if (ms <= 0) { deliver(x, y, 0, n); continue; }
        uint64_t t0 = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
        for (int i = 0; i < n; i++) {  /* event i at t0 + i x ms, whatever the delivery took */
          uint64_t due = t0 + (uint64_t)(i * ms * 1e6), now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
          if (due > now) usleep((useconds_t)((due - now) / 1000));
          deliver(x, y, i, i + 1);
        }
      }
      fclose(f);
    }
    usleep(20 * 1000);
  }
  return NULL;
}
/* After the mouse hooks (main thread): follow $IDEIL_GUI_INJECT's wheel lines (no-op without it). */
void ideil_gui_wheel_inject_start(void) {
  const char *p = getenv("IDEIL_GUI_INJECT");
  if (!p || !p[0]) return;
  pthread_t t; pthread_create(&t, NULL, follow, strdup(p)); pthread_detach(t);
}
#endif
