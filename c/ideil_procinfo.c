/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * A process's resident memory and CPU time, read in this process (Ideil.Rt.Proc.sample): the supervised
 * engine's watchdog samples its worker every few seconds, which with a `ps` run each time cost a process
 * spawn of the editor's own while it idles. C: proc_pidinfo(PROC_PIDTASKINFO) and mach_timebase_info are
 * Darwin calls the toolchain does not reach; what to do with the numbers is Lean's. On macOS a process it
 * cannot read (gone, another user's) is answered as such and nothing else is tried; elsewhere it answers
 * nothing and Lean falls back to `ps`. */
#include <lean/lean.h>
#include <stdint.h>
#ifdef __APPLE__
#include <libproc.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <sys/proc_info.h>
#endif

#ifdef __APPLE__
static mach_timebase_info_data_t tb;
static pthread_once_t tb_once = PTHREAD_ONCE_INIT;
static void tb_init(void) { mach_timebase_info(&tb); }  /* the timebase, read once by any thread */
#endif
/* sample : UInt32 → IO UInt64 -- `pid`'s resident size in KiB (high 32 bits) and its user plus system
 * CPU time in ms (low 32 bits, so up to about 49 days of CPU); 2^64 - 2 when macOS cannot read it (no
 * such process, another user's), 2^64 - 1 when this system has no such call (not macOS) */
LEAN_EXPORT lean_obj_res ideil_proc_sample(uint32_t pid, lean_obj_arg w) {
  (void)w;
#ifdef __APPLE__
  struct proc_taskinfo ti;
  int n = proc_pidinfo((int)pid, PROC_PIDTASKINFO, 0, &ti, (int)sizeof ti);
  if (n == (int)sizeof ti) {
    pthread_once(&tb_once, tb_init);
    /* the task's times are in Mach absolute time units */
    uint64_t ns = (ti.pti_total_user + ti.pti_total_system) * (uint64_t)tb.numer / (tb.denom ? tb.denom : 1);
    uint64_t kb = ti.pti_resident_size / 1024, ms = ns / 1000000;
    if (kb > 0xFFFFFFFFu) kb = 0xFFFFFFFFu;
    if (ms > 0xFFFFFFFFu) ms = 0xFFFFFFFFu;
    return lean_io_result_mk_ok(lean_box_uint64((kb << 32) | ms));
  }
  return lean_io_result_mk_ok(lean_box_uint64(UINT64_MAX - 1));
#else
  (void)pid;
#endif
  return lean_io_result_mk_ok(lean_box_uint64(UINT64_MAX));
}
