# Purity ledger

Everything IDEIL writes is Lean, except the C shims listed here. Each shim file must stay under 100 lines (`scripts/purity-check.sh` enforces it). Add a row when you add a function; remove it when a Lean replacement lands.

| File | Function | Why C | Lean caller | Replaceable by |
|---|---|---|---|---|
| c/ideil_term.c | ideil_term_enable_raw | tcsetattr has no Lean binding | Ideil.Term.Raw.enableRaw | step 3 syscall intrinsics |
| c/ideil_term.c | ideil_term_disable_raw | tcsetattr | Ideil.Term.Raw.disableRaw | same |
| c/ideil_term.c | ideil_term_win_size | ioctl TIOCGWINSZ | Ideil.Term.Raw.winSize | same |
| c/ideil_term.c | ideil_term_set_recovery | the text must be reachable from a signal handler (no Lean code may run there) | Ideil.Term.Raw.setRecovery | none while Lean has no signal API; step 3 intrinsics at best |
| c/ideil_term.c | on_fatal, install_handlers, restore_tty, write_recovery, at_exit (static, WP-08) | sigaction/atexit/dup2 have no Lean binding; a crash handler must be async-signal-safe C | installed by ideil_term_enable_raw | same |
| c/ideil_sys.c | ideil_sys_open | open(2) (kind: read / write+truncate / append); no Lean binding to the syscall | Ideil.Rt.IO.Fd.openRead, openWrite | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_close | close(2); no Lean binding to the syscall | Ideil.Rt.IO.Fd.close | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_read | read(2) into a fresh ByteArray; no Lean binding to the syscall | Ideil.Rt.IO.Fd.readSome | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_write | write(2) from a ByteArray offset; no Lean binding to the syscall | Ideil.Rt.IO.Fd.writeAll | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_lseek | lseek(2); no Lean binding to the syscall | Ideil.Rt.IO.Fd.seek | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_stat | stat(2) → #[kind, size, mtime s, mtime ns]; no Lean binding to the syscall | Ideil.Rt.IO.stat, mtime?, fileExists, isDir | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_fstat | fstat(2), same shape; no Lean binding to the syscall | Ideil.Rt.IO.Fd.stat | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_mkdir | mkdir(2), mode 0755; no Lean binding to the syscall | Ideil.Rt.IO.mkdir, mkdirAll, createTempDir | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_unlink | unlink(2); no Lean binding to the syscall | Ideil.Rt.IO.remove, removeAll | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_rmdir | rmdir(2); no Lean binding to the syscall | Ideil.Rt.IO.remove, removeAll | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_rename | rename(2); no Lean binding to the syscall | Ideil.Rt.IO.rename | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_list_dir | opendir/readdir/closedir (no . and ..); no Lean binding to the syscall | Ideil.Rt.IO.listDir | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_pipe | pipe(2) + FD_CLOEXEC on both ends; no Lean binding to the syscall | Ideil.Rt.IO.spawn | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_spawn | posix_spawnp with dup2 of fds 0-2 and addchdir_np; no Lean binding to the syscall | Ideil.Rt.IO.spawn, run | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_wait | waitpid(2), optionally WNOHANG; no Lean binding to the syscall | Ideil.Rt.IO.Child.wait, tryWait | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_kill | kill(2); no Lean binding to the syscall | Ideil.Rt.IO.Child.kill | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_environ | reads `environ`; no Lean binding to the syscall | Ideil.Rt.IO.environ, getEnv, spawn (env overrides) | step 3 syscall intrinsics |
| c/ideil_sys.c | ideil_sys_mono_ns | clock_gettime(CLOCK_MONOTONIC); no Lean binding to the syscall | Ideil.Rt.IO.monoNanos, monoMs | step 3 syscall intrinsics |

Non-Lean components we depend on but did not write (accepted tradeoffs, see docs/research section 10): the Lean 4.35.0 toolchain's C++ runtime, kernel and IR interpreter; mimalloc; GMP; the bundled clang; the terminal emulator; con-leche/con-ron/nanoda binaries bundled with the toolchain.

## C files

| File | Lines | Functions |
|---|---|---|
| c/ideil_term.c | 43 | ideil_term_enable_raw, ideil_term_disable_raw, ideil_term_win_size |
| c/ideil_sys.c | 99 | ideil_sys_open, _close, _read, _write, _lseek, _stat, _fstat, _mkdir, _unlink, _rmdir, _rename, _list_dir, _pipe, _spawn, _wait, _kill, _environ, _mono_ns |

`c/ideil_sys.c` uses one runtime function besides `lean.h` object helpers: `lean_decode_io_error` (errno → `IO.Error`, so messages match the toolchain's).

## Remaining runtime IO (WP-09)

`Ideil.Rt.IO` (over `c/ideil_sys.c`) is the IDE's file/directory/process/clock layer. The sites below still use the toolchain's runtime IO (`IO.FS.*`, `IO.Process.*`, `Std.Internal.*`). `scripts/purity-check.sh` greps `Ideil/` for those names and fails on any file not in this table, or with more hits than the count here; `Ideil/Rt/` must have none. The table is parsed by the script: keep the `| \`file\` | count |` shape.

<!-- purity-allow:begin -->
| File | Hits | Sites | Why it stays (for now) |
|---|---|---|---|
| `Ideil/Engine/External.lean` | 8 | `IO.Process.spawn` of `lean --server`, `IO.Process.Child`, `IO.FS.Stream`/`Handle` for the LSP pipes | The toolchain's LSP framing (`IO.FS.Stream.readLspMessage`/`writeLspMessage`, reused per the plan) is typed on `IO.FS.Stream`; moving needs an `Fd → IO.FS.Stream` adapter, and WP-08 is changing crash handling around this child in parallel. See `docs/decisions/WP-09-external-io.md`. |
| `Ideil/UI/App.lean` | 2 | `IO.FS.Stream` parameter type for the terminal's stdin/stdout | Terminal I/O goes through the runtime's stdin/stdout streams set up by `c/ideil_term.c`'s raw mode; replacing them is a terminal-layer change (WP-08 owns `Ideil/UI/*` tonight). |
| `Ideil/Term/Ansi.lean` | 1 | `IO.FS.Stream` parameter of `write` | Same: the terminal output stream. |
| `Ideil/UI/EngineBridge.lean` | 2 | `IO.FS.realPath` (same-file check for build errors) | `realpath(3)` is not in the shim; adding it would put `c/ideil_sys.c` over 100 lines. Follow-up: a second shim file or a Lean symlink resolver over `readlink`. |
| `Ideil/Engine/Types.lean` | 1 | `IO.FS.realPath` (file URI) | Same as above. |
| `Ideil/Project/Workspace.lean` | 2 | `IO.FS.readFile` of the lakefile and `lean-toolchain` (also `FilePath.pathExists`) | Outside WP-09's edit scope (WP-05 file); a mechanical swap to `Ideil.Rt.IO.readFile`/`fileExists`. |
| `Ideil/Kernel/Verify.lean` | 1 | `IO.FS.withIsolatedStreams` around `LeanExport.dumpConstants` | The reused exporter prints with `IO.println`; capturing it means redirecting the runtime's thread-local stdout, which only the runtime can do. File and process IO here is on `Ideil.Rt.IO`. |
| `Ideil/Kernel/Route.lean` | 1 | `IO.FS.withIsolatedStreams` around lean4lean's replay | Same: silences library output on the runtime's stdout/stderr. |
<!-- purity-allow:end -->

Not matched by the grep but still on the runtime everywhere: `IO.monoMsNow`/`IO.sleep`/`IO.getEnv`/`IO.currentDir` (UI and engines; `Ideil.Rt.IO.monoMs`/`getEnv` exist and the moved files use them), `IO.asTask` threads, allocation, `String`/`ByteArray`, and the embedded engine's own file reads inside `Lean.Elab` (toolchain code, reused by design).
