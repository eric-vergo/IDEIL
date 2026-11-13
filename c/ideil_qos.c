/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * Scheduling classes of this process's threads (Ideil.Rt.Qos). macOS sets a thread's quality-of-service
 * class only from the thread itself, the threads the Lean runtime starts for tasks begin without one, and a
 * process that is not an application in front is capped at the default class; so the calling thread gets a
 * class (the UI thread), and every thread of the process can be given a priority offset from the default
 * (the engine worker: user-initiated's priority while its file is active, utility's while it is parked).
 * SIGUSR1 parks the process and SIGUSR2 makes it active again: the handlers only set a flag that Lean reads. Which offset for which state is Lean's.
 * C: pthread_set_qos_class_self_np, task_threads with thread_policy_set, and sigaction are Darwin and POSIX C
 * APIs the toolchain does not reach. */
#include <lean/lean.h>
#include <errno.h>
#include <signal.h>
#include <string.h>
#ifdef __APPLE__
#include <mach/mach.h>
#include <mach/thread_policy.h>
#include <pthread.h>
#include <pthread/qos.h>
/* the classes by their number in Ideil.Rt.Qos.Class.code */
static const qos_class_t k[] = {QOS_CLASS_DEFAULT, QOS_CLASS_USER_INTERACTIVE, QOS_CLASS_USER_INITIATED,
                                QOS_CLASS_UTILITY, QOS_CLASS_BACKGROUND};
#endif
static volatile sig_atomic_t g_parked = 0;
#ifdef __APPLE__
static mach_port_t g_main = MACH_PORT_NULL;  /* the process's main thread, which `threads` leaves alone */
__attribute__((constructor)) static void note_main(void) { g_main = mach_thread_self(); }  /* before main() */
#endif
static void on_park(int sig) { g_parked = sig == SIGUSR1; }  /* async-signal-safe: a flag only */
/* setSelf : UInt32 → IO UInt32 -- the calling thread's class: 0 default, 1 user-interactive,
 * 2 user-initiated, 3 utility, 4 background; 0 on success, else the error number */
LEAN_EXPORT lean_obj_res ideil_qos_self(uint32_t cls, lean_obj_arg w) {
#ifdef __APPLE__
  if (cls > 4) return lean_io_result_mk_ok(lean_box_uint32(EINVAL));
  return lean_io_result_mk_ok(lean_box_uint32((uint32_t)pthread_set_qos_class_self_np(k[cls], 0)));
#else
  (void)cls; return lean_io_result_mk_ok(lean_box_uint32(0));
#endif
}
/* current : IO UInt32 -- the calling thread's class, numbered as for setSelf (5: none of those) */
LEAN_EXPORT lean_obj_res ideil_qos_current(lean_obj_arg w) {
#ifdef __APPLE__
  qos_class_t q = qos_class_self(); uint32_t i = 0;
  while (i < 5 && k[i] != q) i++;
  return lean_io_result_mk_ok(lean_box_uint32(i));
#else
  return lean_io_result_mk_ok(lean_box_uint32(0));
#endif
}
/* threads : Int32 → IO UInt32 -- every thread of this process but its main thread scheduled at the task's base
 * priority plus `importance` (THREAD_PRECEDENCE_POLICY); the number of threads set. The main thread of a Lean
 * program only waits for the thread that runs `main`, and a waiting thread lends its priority to the thread
 * it waits for: raised once, it would keep that thread up when the others are lowered. */
LEAN_EXPORT lean_obj_res ideil_qos_threads(int32_t importance, lean_obj_arg w) {
  uint32_t done = 0;
#ifdef __APPLE__
  thread_act_array_t th; mach_msg_type_number_t n = 0;
  if (task_threads(mach_task_self(), &th, &n) != KERN_SUCCESS) return lean_io_result_mk_ok(lean_box_uint32(0));
  for (mach_msg_type_number_t i = 0; i < n; i++) {
    thread_precedence_policy_data_t p = {importance};
    if (th[i] != g_main && thread_policy_set(th[i], THREAD_PRECEDENCE_POLICY, (thread_policy_t)&p,
                          THREAD_PRECEDENCE_POLICY_COUNT) == KERN_SUCCESS) done++;
    mach_port_deallocate(mach_task_self(), th[i]);
  }
  vm_deallocate(mach_task_self(), (vm_address_t)th, n * sizeof(thread_act_t));
#else
  (void)importance;
#endif
  return lean_io_result_mk_ok(lean_box_uint32(done));
}
/* installPark : IO Unit -- SIGUSR1 parks, SIGUSR2 unparks (once; the flag starts unparked) */
LEAN_EXPORT lean_obj_res ideil_qos_install_park(lean_obj_arg w) {
  struct sigaction sa; memset(&sa, 0, sizeof sa); sa.sa_handler = on_park; sa.sa_flags = SA_RESTART;
  sigemptyset(&sa.sa_mask); sigaction(SIGUSR1, &sa, NULL); sigaction(SIGUSR2, &sa, NULL);
  return lean_io_result_mk_ok(lean_box(0));
}
/* parked : IO Bool -- whether the last of SIGUSR1 / SIGUSR2 received was SIGUSR1 */
LEAN_EXPORT lean_obj_res ideil_qos_parked(lean_obj_arg w) {
  return lean_io_result_mk_ok(lean_box(g_parked ? 1 : 0));
}
