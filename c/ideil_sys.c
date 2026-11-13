/* Released under Apache 2.0 license as described in the file LICENSE.
 * Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
 * POSIX file, directory, process and clock calls for Ideil/Rt/IO.lean: one syscall per wrapper, errno ->
 * IO.Error, any thread; all policy (buffers, UTF-8, timeouts, env) is Lean. C: the toolchain's IO.FS /
 * IO.Process are the runtime's own C++ and policy; this layer keeps one syscall per wrapper, the rest Lean. */
#include <lean/lean.h>
#include <errno.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <spawn.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#ifdef __APPLE__
#define st_mtim st_mtimespec
#endif
extern char **environ;
#define ERR(p) lean_io_result_mk_error(lean_decode_io_error(errno, p))
#define OK(o) lean_io_result_mk_ok(o)
#define OKU(e, p) ({ long v_ = (e); v_ < 0 ? ERR(p) : OK(lean_box_uint64((uint64_t)v_)); }) /* e once */
#define S(o) lean_string_cstr(o)
#define RETRY(e) ({ long r_; do r_ = (e); while (r_ < 0 && errno == EINTR); r_; })
/* open(2) close-on-exec; kind: 0 read, 1 write (create, truncate), 2 append (create), 3 as 1 but 0600 and never through a symlink */
LEAN_EXPORT lean_obj_res ideil_sys_open(b_lean_obj_arg p, uint32_t kind, lean_obj_arg w) {
  int f = kind == 0 ? O_RDONLY : O_WRONLY | O_CREAT | (kind == 2 ? O_APPEND : O_TRUNC) | (kind == 3 ? O_NOFOLLOW : 0);
  return OKU(RETRY(open(S(p), f | O_CLOEXEC, kind == 3 ? 0600 : 0644)), p);
}
LEAN_EXPORT lean_obj_res ideil_sys_close(uint64_t fd, lean_obj_arg w) { return OKU(close((int)fd), NULL); }  /* close(2) of fd */
LEAN_EXPORT lean_obj_res ideil_sys_read(uint64_t fd, uint64_t n, lean_obj_arg w) {  /* read(2) of up to n bytes, a fresh ByteArray */
  lean_object *a = lean_alloc_sarray(1, 0, n);
  long r = RETRY(read((int)fd, lean_sarray_cptr(a), n));
  if (r < 0) { lean_dec(a); return ERR(NULL); }
  lean_to_sarray(a)->m_size = (size_t)r; return OK(a);
}
LEAN_EXPORT lean_obj_res ideil_sys_write(uint64_t fd, b_lean_obj_arg a, uint64_t off, lean_obj_arg w) {  /* write(2) of a from byte off; the count */
  return OKU(RETRY(write((int)fd, lean_sarray_cptr(a) + off, lean_sarray_size(a) - off)), NULL);
}
LEAN_EXPORT lean_obj_res ideil_sys_lseek(uint64_t fd, int64_t off, uint32_t wh, lean_obj_arg w) {  /* whence 0 set, 1 cur, 2 end; the offset */
  return OKU(lseek((int)fd, off, wh == 0 ? SEEK_SET : wh == 1 ? SEEK_CUR : SEEK_END), NULL); }
/* stat4: #[kind (0 file, 1 dir, 2 other), size in bytes, mtime s, mtime ns] for _stat (path) and _fstat (fd) */
static lean_obj_res stat4(int r, struct stat *s, b_lean_obj_arg p) {
  if (r < 0) return ERR(p);
  uint64_t v[4] = {S_ISREG(s->st_mode) ? 0 : S_ISDIR(s->st_mode) ? 1 : 2, (uint64_t)s->st_size,
                   (uint64_t)s->st_mtim.tv_sec, (uint64_t)s->st_mtim.tv_nsec};
  lean_object *a = lean_mk_empty_array();
  for (int i = 0; i < 4; i++) a = lean_array_push(a, lean_box_uint64(v[i]));
  return OK(a); }
LEAN_EXPORT lean_obj_res ideil_sys_stat(b_lean_obj_arg p, lean_obj_arg w) { struct stat s; return stat4(stat(S(p), &s), &s, p); }
LEAN_EXPORT lean_obj_res ideil_sys_fstat(uint64_t fd, lean_obj_arg w) { struct stat s; return stat4(fstat((int)fd, &s), &s, NULL); }
LEAN_EXPORT lean_obj_res ideil_sys_mkdir(b_lean_obj_arg p, uint32_t mode, lean_obj_arg w) { return OKU(mkdir(S(p), (mode_t)mode), p); }  /* mkdir(2) with mode */
LEAN_EXPORT lean_obj_res ideil_sys_unlink(b_lean_obj_arg p, lean_obj_arg w) { return OKU(unlink(S(p)), p); }  /* unlink(2) of a file */
LEAN_EXPORT lean_obj_res ideil_sys_rmdir(b_lean_obj_arg p, lean_obj_arg w) { return OKU(rmdir(S(p)), p); }  /* rmdir(2) of an empty directory */
LEAN_EXPORT lean_obj_res ideil_sys_rename(b_lean_obj_arg a, b_lean_obj_arg b, lean_obj_arg w) { return OKU(rename(S(a), S(b)), a); }  /* rename(2) a to b */
LEAN_EXPORT lean_obj_res ideil_sys_list_dir(b_lean_obj_arg p, lean_obj_arg w) {  /* the entry names, without . and .. */
  DIR *d = opendir(S(p)); if (!d) return ERR(p);
  lean_object *a = lean_mk_empty_array(); struct dirent *e;
  while ((e = readdir(d)))
    if (strcmp(e->d_name, ".") && strcmp(e->d_name, "..")) a = lean_array_push(a, lean_mk_string(e->d_name));
  closedir(d); return OK(a);
}
LEAN_EXPORT lean_obj_res ideil_sys_pipe(lean_obj_arg w) {  /* pipe(2): (read end << 32) | write end, both close-on-exec */
  int p[2]; if (pipe(p) < 0) return ERR(NULL);
  fcntl(p[0], F_SETFD, FD_CLOEXEC); fcntl(p[1], F_SETFD, FD_CLOEXEC);
  return OK(lean_box_uint64(((uint64_t)p[0] << 32) | (uint32_t)p[1]));
}
/* posix_spawnp: argv (argv[0] looked up on PATH), envp (empty: inherit), cwd ("": inherit), child fds 0/1/2; the pid */
LEAN_EXPORT lean_obj_res ideil_sys_spawn(b_lean_obj_arg argv, b_lean_obj_arg envp, b_lean_obj_arg cwd,
    uint32_t f0, uint32_t f1, uint32_t f2, lean_obj_arg w) {
  size_t n = lean_array_size(argv), m = lean_array_size(envp);
  char **av = calloc(n + 1, sizeof(char *)), **ev = calloc(m + 1, sizeof(char *));
  for (size_t i = 0; i < n; i++) av[i] = (char *)S(lean_array_get_core(argv, i));
  for (size_t i = 0; i < m; i++) ev[i] = (char *)S(lean_array_get_core(envp, i));
  posix_spawn_file_actions_t fa; posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_adddup2(&fa, f0, 0); posix_spawn_file_actions_adddup2(&fa, f1, 1);
  posix_spawn_file_actions_adddup2(&fa, f2, 2);
  if (lean_string_size(cwd) > 1) posix_spawn_file_actions_addchdir_np(&fa, S(cwd));
  pid_t pid; int e = n ? posix_spawnp(&pid, av[0], &fa, NULL, av, m ? ev : environ) : EINVAL;
  posix_spawn_file_actions_destroy(&fa); free(av); free(ev);
  if (e) { errno = e; return ERR(n ? lean_array_get_core(argv, 0) : NULL); }
  return OK(lean_box_uint64((uint64_t)pid));
}
LEAN_EXPORT lean_obj_res ideil_sys_wait(uint64_t pid, uint8_t nohang, lean_obj_arg w) {  /* waitpid: 0 running, else 1 + status */
  int st = 0; long r = RETRY(waitpid((pid_t)pid, &st, nohang ? WNOHANG : 0));
  if (r <= 0) return r < 0 ? ERR(NULL) : OK(lean_box_uint64(0));
  return OK(lean_box_uint64(1 + (WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st))));
}
LEAN_EXPORT lean_obj_res ideil_sys_kill(uint64_t pid, uint32_t sig, lean_obj_arg w) { return OKU(kill((pid_t)pid, (int)sig), NULL); }  /* kill(2): signal sig to pid */
LEAN_EXPORT lean_obj_res ideil_sys_environ(lean_obj_arg w) {  /* the environment as `K=V` strings */
  lean_object *a = lean_mk_empty_array();
  for (char **e = environ; *e; e++) a = lean_array_push(a, lean_mk_string(*e));
  return OK(a); }
LEAN_EXPORT lean_obj_res ideil_sys_mono_ns(lean_obj_arg w) {  /* CLOCK_MONOTONIC in nanoseconds */
  struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
  return OK(lean_box_uint64((uint64_t)t.tv_sec * 1000000000ull + (uint64_t)t.tv_nsec)); }
