# Purity ledger

Everything IDEIL writes is Lean, except the C shims listed here. Each shim file must stay under 100 lines (`scripts/purity-check.sh` enforces it). Add a row when you add a function; remove it when a Lean replacement lands.

| File | Function | Why C | Lean caller | Replaceable by |
|---|---|---|---|---|
| c/ideil_term.c | ideil_term_enable_raw | tcsetattr has no Lean binding | Ideil.Term.Raw.enableRaw | step 3 syscall intrinsics |
| c/ideil_term.c | ideil_term_disable_raw | tcsetattr | Ideil.Term.Raw.disableRaw | same |
| c/ideil_term.c | ideil_term_win_size | ioctl TIOCGWINSZ | Ideil.Term.Raw.winSize | same |
| c/ideil_term.c | ideil_term_set_recovery | the text must be reachable from a signal handler (no Lean code may run there) | Ideil.Term.Raw.setRecovery | none while Lean has no signal API; step 3 intrinsics at best |
| c/ideil_term.c | on_fatal, install_handlers, restore_tty, write_recovery, at_exit (static, WP-08) | sigaction/atexit/dup2 have no Lean binding; a crash handler must be async-signal-safe C | installed by ideil_term_enable_raw | same |
| c/ideil_term.c | ideil_term_winched, on_winch (static) (WP-13) | SIGWINCH needs a C handler; it only sets a flag that the main loop polls each tick (QA1-12) | Ideil.Term.Raw.winched | same |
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
| c/ideil_pty.c | ideil_pty_spawn | posix_openpt/grantpt/unlockpt/ptsname_r, TIOCSWINSZ + termios (IUTF8, VERASE 0x7f) on the slave, fork; child: setsid, TIOCSCTTY, dup2, signal mask/dispositions reset, chdir, execve. `posix_spawn` cannot make the slave the controlling tty, so Ctrl-C would never become SIGINT (WP3-T1) | Ideil.Rt.Pty.spawn | step 3 syscall intrinsics |
| c/ideil_pty.c | ideil_pty_resize | ioctl TIOCSWINSZ on the master | Ideil.Rt.Pty.resize | step 3 syscall intrinsics |
| c/ideil_pty.c | ideil_pty_fg | tcgetpgrp on the master: the foreground process group, 0 on error (F-1, QA6-121: `Pty.busy`, a command other than the shell holds the terminal) | Ideil.Rt.Pty.busy | step 3 syscall intrinsics |
| c/ideil_pty.c | ideil_pty_poll | poll(2) over ≤ 64 fds (`fd \| events << 32`) → ready bit mask; HUP/ERR count as ready, EINTR → nothing ready | Ideil.Rt.poll (Pty.write/flush/readAvailable, the TUI's readInput) | step 3 syscall intrinsics |
| c/ideil_net.c | ideil_net_listen | socket/setsockopt/bind/listen/getsockname on 127.0.0.1 (round 5 B8, the in-process site server); no Lean binding to the syscalls (the toolchain's libuv TCP is `Std.Internal`, off limits under `Ideil/`) | Ideil.Rt.Net.listen (Ideil.Project.Serve) | step 3 syscall intrinsics |
| c/ideil_net.c | ideil_net_accept | accept(2) + fcntl (blocking, close-on-exec), SO_NOSIGPIPE, 10 s SO_RCVTIMEO/SO_SNDTIMEO; reads/writes reuse ideil_sys_read/_write, readiness Rt.poll | Ideil.Rt.Net.accept | step 3 syscall intrinsics |

Non-Lean components we depend on but did not write (accepted tradeoffs, see docs/research section 10): the Lean 4.35.0 toolchain's C++ runtime, kernel and IR interpreter; mimalloc; GMP; the bundled clang; the terminal emulator; con-leche/con-ron/nanoda binaries bundled with the toolchain.

## C files

| File | Lines | Functions |
|---|---|---|
| c/ideil_term.c | 99 | ideil_term_enable_raw, ideil_term_disable_raw, ideil_term_win_size, ideil_term_set_recovery, ideil_term_winched (WP-13); static on_fatal, install_handlers, restore_tty, write_recovery, at_exit (WP-08), on_winch (WP-13). stderr goes to `$TMPDIR/ideil-stderr-<pid>.log` (O_NOFOLLOW, removed when empty; WP-13) |
| c/ideil_sys.c | 99 | ideil_sys_open, _close, _read, _write, _lseek, _stat, _fstat, _mkdir, _unlink, _rmdir, _rename, _list_dir, _pipe, _spawn, _wait, _kill, _environ, _mono_ns |
| c/ideil_pty.c | 78 | ideil_pty_spawn, ideil_pty_resize, ideil_pty_fg (F-1), ideil_pty_poll (WP3-T1; target < 80 lines). F-1 (QA6-118): the child closes every descriptor above 2 (`getdtablesize`) before `execve`. The master is close-on-exec and `O_NONBLOCK` (a blocking write larger than the slave's free input space blocks even when poll reported it writable; see docs/decisions/WP3-T1-pty.md) |
| c/ideil_net.c | 60 | ideil_net_listen, ideil_net_accept (round 5 B8); static fail. Loopback only; everything HTTP (parsing, paths, ranges, the accept loop and the per-connection tasks) is Lean (`Ideil/Project/Serve.lean`) |

`c/ideil_sys.c` uses one runtime function besides `lean.h` object helpers: `lean_decode_io_error` (errno → `IO.Error`, so messages match the toolchain's).

## Remaining runtime IO (WP-09)

`Ideil.Rt.IO` (over `c/ideil_sys.c`) is the IDE's file/directory/process/clock layer. The sites below still use the toolchain's runtime IO (`IO.FS.*`, `IO.Process.*`, `Std.Internal.*`). `scripts/purity-check.sh` greps `Ideil/` for those names and fails on any file not in this table, or with more hits than the count here; `Ideil/Rt/` must have none. The table is parsed by the script: keep the `| \`file\` | count |` shape.

<!-- purity-allow:begin -->
| File | Hits | Sites | Why it stays (for now) |
|---|---|---|---|
| `Ideil/Engine/External.lean` | 8 | `IO.Process.spawn` of `lean --server`, `IO.Process.Child`, `IO.FS.Stream`/`Handle` for the LSP pipes | The toolchain's LSP framing (`IO.FS.Stream.readLspMessage`/`writeLspMessage`, reused per the plan) is typed on `IO.FS.Stream`; moving needs an `Fd → IO.FS.Stream` adapter, and WP-08 is changing crash handling around this child in parallel. See `docs/decisions/WP-09-external-io.md`. |
| `Ideil/UI/App.lean` | 2 | `IO.FS.Stream` parameter type for the terminal's stdout (`tuiPlatform`); `IO.FS.realPath` in `sameOpenFile` (F-2, QA7-201: a tab held under another spelling of the same file) | Terminal I/O goes through the runtime's stdin/stdout streams set up by `c/ideil_term.c`'s raw mode; replacing them is a terminal-layer change (WP-08 owns `Ideil/UI/*` tonight). `realpath(3)`: as `EngineBridge.lean` below. |
| `Ideil/Term/Ansi.lean` | 1 | `IO.FS.Stream` parameter of `write` | Same: the terminal output stream. |
| `Ideil/UI/EngineBridge.lean` | 2 | `IO.FS.realPath` (same-file check for build errors) | `realpath(3)` is not in the shim; adding it would put `c/ideil_sys.c` over 100 lines. Follow-up: a second shim file or a Lean symlink resolver over `readlink`. |
| `Ideil/Engine/Types.lean` | 1 | `IO.FS.realPath` (file URI) | Same as above. |
| `Ideil/Project/Session.lean` | 1 | `IO.FS.realPath` of the workspace root in `canonical` (FV, QA7-501: one session per folder whatever its spelling, `/tmp/…` vs `/private/tmp/…`, symlinks) | Same as `EngineBridge.lean` above (`realpath(3)` is not in the shim). |
| `Ideil/Project/Workspace.lean` | 2 | `IO.FS.readFile` of the lakefile and `lean-toolchain` (also `FilePath.pathExists`) | Outside WP-09's edit scope (WP-05 file); a mechanical swap to `Ideil.Rt.IO.readFile`/`fileExists`. |
| `Ideil/Kernel/Verify.lean` | 1 | `IO.FS.withIsolatedStreams` around `LeanExport.dumpConstants` | The reused exporter prints with `IO.println`; capturing it means redirecting the runtime's thread-local stdout, which only the runtime can do. File and process IO here is on `Ideil.Rt.IO`. |
| `Ideil/Kernel/Route.lean` | 1 | `IO.FS.withIsolatedStreams` around lean4lean's replay | Same: silences library output on the runtime's stdout/stderr. |
<!-- purity-allow:end -->

Not matched by the grep but still on the runtime everywhere: `IO.monoMsNow`/`IO.sleep`/`IO.getEnv`/`IO.currentDir` (UI and engines; `Ideil.Rt.IO.monoMs`/`getEnv` exist and the moved files use them), `IO.asTask` threads, allocation, `String`/`ByteArray`, and the embedded engine's own file reads inside `Lean.Elab` (toolchain code, reused by design).
## Step 3: IdeilSys

WP-10 runtime slice: a Lean allocator and `lean_dec_ref_cold` in the scalar subset (`IdeilSys/`). It is linked only into `rt-test`'s override build and never into the IDE. Line counts are total lines, with code lines (no comments, no blanks) in parentheses.

| File | Lines | Contents | Why C | Replaceable by |
|---|---|---|---|---|
| c/ideil_mem.h | 72 (47) | 18 `static inline` intrinsics: load/store of u8/u16/u32/u64, `atomic_add32`, `cas64`, `mmap`, `munmap`, `memcpy`, the token joins `seq`/`val`, and the addresses of the two state words | a raw memory access or syscall has no Lean binding | step 4 native backend emitting `ldr`/`str`/`svc` directly |
| c/ideil_rt_glue.c | 58 (37) | defines `ideil_rt_root` (thread-local) and `ideil_rt_heaps` (global); binds `lean_alloc_small_object_core`, `mi_malloc`, `mi_free`, `mi_free_size`, `lean_alloc_object`, `lean_free_object`, `lean_dec_ref_cold` to the `ideil_sys_*` exports (signature adapters with no logic, apart from the OOM panic and `m_cs_sz`); prints the debug counters at exit | the `lean.h`/mimalloc prototypes (`void*`, `unsigned`) cannot be declared from Lean's `@[export]` in a C file that includes `lean.h` | `@[export]` with exact C types (a Lean change), or the native backend |

What is Lean: all of the policy. Size classes, page carving, free lists, large objects, the thread-local heap registry (its CAS retry loop included), header decoding, the rc decrement and the worklist deletion loop are 212 code lines in `IdeilSys/{Mem,Object,Alloc,Rc}.lean`. The slice is **72% Lean by code lines** (212 of 296). The C is only intrinsics and adapters: the only branches are the OOM check and the counter print loop.

`scripts/sys-purity.sh` greps the emitted `.lake/build/ir/IdeilSys/*.c`. A function body may name only scalar primitives (`lean_{uint8,uint16,uint32,uint64,usize,bool}_*`). It denies `lean_alloc`, `lean_free`, `lean_inc`, `lean_dec`, `lean_box`, `lean_unbox`, `lean_mk_string`, `lean_nat_`, `lean_ctor_`, `lean_int_`, `lean_apply`, `lean_closure`, `lean_array`, `lean_string`, `lean_sarray`, `lean_io_`, `lean_mark_persistent` and once-cells. **Whitelisted:** the `*___boxed` wrappers, which Lean emits for every declaration for closures and the interpreter and which the glue never calls, and `initialize_IdeilSys*` module init, which the override binary never runs. `--self-test` checks that a planted violation is caught.

Still C++ under the slice: mimalloc itself (linked, but no Lean object passes through it), the rest of `libleanrt` (`object.cpp` array/string primitives, which now allocate through us; GMP; tasks; IO), and the finalizers for MPZ, Task, Promise and External objects, which the Lean deletion loop leaks instead of running.


## Step 4: IdeilNative

WP-12 native-backend slice. `IdeilNative/` holds the MIR, IR lowering, all-spill allocation,
the arm64 encoder and the Mach-O writer, 867 lines in all. It is **100% Lean** and adds no C.
It reads `Lean.IR` decls from an imported environment and writes the machine code and a
relocatable object with `IO.FS.writeBinFile`. Nothing here is linked into the IDE.

| File | Lines | Contents | Why C | Replaceable by |
|---|---|---|---|---|
| native-test/driver.c | 98 (87) | Test driver only. It declares the prototypes of the 20 `c_fN` (Lean C backend) and `n_fN` (our object) functions, generates argument tuples (edge values plus splitmix64) and compares the results. | It has to call both objects through the platform C ABI, which is the thing under test. | A Lean test exe that calls `n_fN` through `@[extern]`, once the backend emits objects Lake can link. |

External tools are used as **oracles only** and never in the IDE build: `llvm-mc` (encoding),
`llvm-objdump`/`llvm-objcopy`/`llvm-nm` (parsing and section extraction), and Apple
`clang`/`ld` (linking the driver). The C-backend object `Corpus.c.o.export` is the reference
the native code is compared against.

## Step 4: IdeilGui

WP-14 GUI slice. `IdeilGui/` (Backend, Render, Stub, Keys, Mouse, Loop, Demo, Raylib, Main; 776 lines) is Lean: the
backend interface, `Screen` diff → draw calls with style-run batching, the recording stub,
raylib key-code → `Key` mapping, colour resolution, and the editor loop. The C below is linked
only into `ideil-gui` (not a default target, never into `ideil`); all of them are wrapped in
`#ifdef __APPLE__`, so on Linux they compile to empty objects and need no raylib headers.
Line counts are total lines, code lines (no comments, no blanks) in parentheses.

| File | Lines | Functions | Why C | Replaceable by |
|---|---|---|---|---|
| c/ideil_gui.c | 94 (86) | ideil_gui_init (`FLAG_WINDOW_HIGHDPI`, font at points × DPI), _begin (canvas at `GetRenderWidth/Height`), _run (glyphs via `ideil_gui_draw_cp`, F1a), _cursor, _end (canvas scaled onto the window's points, then the decorations replayed, WP3-U1; QA-0: a pending full-window PNG saved with `rlDrawRenderBatchActive` + `LoadImageFromScreen` after the cursor, before `EndDrawing`), _poll (Ctrl/Cmd, Shift, Alt bits 24-26; F-A: chars and F12 from `ideil_gui_drain_keys`), _should_close, _close; WP3-U3: `_init` then calls `ideil_gui_cocoa_activate`; F-A: `_init` installs the GLFW hooks, `_begin` reloads the on-demand glyph fonts, `_run` flag bit 3 draws a wide glyph over two cells; round 4 C3: `_end` replays the images after the decorations, `_close` unloads them; round 5 V1: `_end` replays the pixel chrome after the images (`ideil_gui_replay_px`), `_close` unloads the UI and icon fonts; `_init` takes the editor font's em in points (Menlo 12); round 5 V2: `_begin`/`_end` clear with the theme's `g_clear` and `_end` draws the cursor in `g_cursor` (no colour constants left) | raylib is a C API taking structs by value (`Font`, `Color`, `Vector2`, `RenderTexture2D`), which Lean's `@[extern]` cannot pass; each call must also be marshalled to the main thread with a block | a Lean struct-by-value FFI, or a Lean Cocoa/Metal binding (out of scope) |
| c/ideil_gui_main.c | 73 (61) | ideil_gui_entry (process entry, `-Wl,-e`; WP3-U3b: calls `ideil_gui_cocoa_prelaunch` before the Lean thread), ideil_gui_on_main (F-1, QA7-101: a caller that finds the main thread busy wakes it with `ideil_gui_wake` first); static run_lean_main, ideil_gui_log_stderr (stderr to `$TMPDIR/ideil-gui-stderr-<pid>.log` when not a terminal), drop_empty_log (WP2-P8) | Cocoa needs the process main thread, but Lean 4.35's `lean_run_main` always moves the Lean `main` to a new thread (docs/decisions/WP-14-main-thread.md); the entry point and the job hand-off have to exist before any Lean code runs, and so does the stderr redirect | a runtime option to keep `main` on the main thread |
| c/ideil_gui_input.c | 63 (54) | ideil_gui_mouse (canvas pixels, kind 5 = pointer moved; Lean delivers it as motion, F1a; round 4 M1: kinds 6/7 = wheel left/right from `GetMouseWheelMoveV().x`, macOS turns Shift-wheel into it), _clipboard_get, _clipboard_set, _set_title, _set_cursor (WP2-P8; WP3-U9 adds shape 4 = resize north-south), _dpi_scale; static push3 (WP2-A) | raylib's mouse, pointer-shape, clipboard, title and DPI calls must run on the main thread through `MAIN(...)` blocks, and `GetMousePosition`/`GetWindowScaleDPI` return `Vector2` by value; decoding (pixels → cells, kinds, modifiers, shape choice) is Lean in `IdeilGui.Mouse` / `IdeilGui.Loop` | a Lean struct-by-value FFI, or a Lean Cocoa binding (out of scope) |
| c/ideil_gui_font.c | 89 (70) | ideil_gui_load_font, ideil_gui_font_for, ideil_gui_unload_fonts (moved from `ideil_gui_main.c`), ideil_gui_font_metrics, ideil_gui_set_font_size; static metrics (WP2-P8); ideil_gui_draw_cp (glyph fitted into its cell), ideil_gui_load_cps (was static `load`: skyline-packed atlas), wider codepoint ranges (F1a, QA5-04/14); F-A: `font_for` falls back to `ideil_gui_dyn_for`, `draw_cp` takes the cell count; round 5 V1: `load_font` takes the em (× the primary font's ascender-to-descender ratio, `ideil_gui_ttf_ratio`), `load_cps` is `ideil_gui_load_face` face 0 (so a `.ttc` such as Menlo loads) | `LoadFontData`, `GenImageFontAtlas`, `DrawTextCodepoint`, `MeasureTextEx` and `GetGlyphIndex` take and return `Font`/`Vector2` by value and must run on the main thread | a Lean struct-by-value FFI |
| c/ideil_gui_win.c | 92 (75) | ideil_gui_set_cell (round 5 V1: + the status band's points under the cells), ideil_gui_size (QA-0: the render size in pixels; Lean divides by the cell), ideil_gui_shot (moved from `ideil_gui.c`; QA-0: records the path for `ideil_gui_end`'s full-window PNG, or saves the canvas texture with `canvas = 1`); defines the shared globals (WP2-P8); WP3-U1 decoration store: ideil_gui_deco_clear, ideil_gui_deco (push into a static 4096-entry array), ideil_gui_replay_decos (called inside `ideil_gui_end`'s `MAIN`: `DrawLineEx`, `DrawRectangleRoundedLinesEx` with `BeginScissorMode` for top-only corners, `DrawRectangleRounded`); ideil_gui_set_colors (round 5 V2: the clear and cursor colours `g_clear`/`g_cursor` from the theme, `IdeilGui.Palette`; `_set_cell` clears with `g_clear`); ideil_gui_shot_overlay (round 5 B8: a web page snapshot PNG drawn into a window shot PNG at a pixel rect, raylib CPU images: `LoadImage`, `ImageDrawImagePro`, `ExportImage`) | `SetWindowSize`, `GetRenderWidth` and the canvas `RenderTexture2D` must be used on the main thread; the globals are read by the drawing code in C; the decoration calls take `Vector2`/`Rectangle`/`Color` by value and must draw in window points after the canvas blit, inside the same main-thread frame (which `Deco` to draw, in cells, is Lean: `View.decorations`, `IdeilGui.Raylib.packDeco`) | a Lean struct-by-value FFI |
| c/ideil_gui_image.c | 58 (51) | ideil_gui_image_clear, ideil_gui_image (per-frame list of ≤ 64 cell rects, via MAIN), ideil_gui_replay_images (called inside ideil_gui_end's MAIN after the decorations: LoadTexture on first use into an 8-entry LRU cache, UnloadTexture on eviction, fit-or-scale with the aspect kept, centred, scissored to the rect, DrawTexturePro), ideil_gui_images_unload (from `ideil_gui_close`); static texture (round 4 C3, docs/decisions/WP4-C3-image.md) | LoadTexture/DrawTexturePro take and return Texture2D/Rectangle/Vector2 by value and must run on the main thread inside the same frame as the canvas blit; which image goes where (cells), its zoom and the header-parsed dimensions are Lean (`Ideil.UI.Image`, `Ideil.UI.RunImage`, `View.images`, `IdeilGui.Raylib.rlImage`) | a Lean struct-by-value FFI |
| c/ideil_gui_ui.c | 98 (82) | round 5 V1 (docs/decisions/WP5-V1-pixel-chrome.md): ideil_gui_ttf_prep (a `.ttc` face's table directory moved to offset 0 for stb_truetype; the face's (ascender − descender) / unitsPerEm from `head`/`hhea`), ideil_gui_ttf_ratio, ideil_gui_load_face (a face at an em or stb size, skyline atlas, bilinear), ideil_gui_ui_text (UI text drawn or measured: SF Pro `SFNS.ttf`, bold Helvetica Neue Bold, glyphs it lacks from the editor chain; points, line box top-left), ideil_gui_ui_measure, ideil_gui_ui_advances (the line box and per-character advances for Lean's `UiMetrics`), ideil_gui_ui_unload; static ui_font (8-entry cache per pixel size and weight), kpt | `LoadFontData`/`GenImageFontAtlas`/`DrawTextCodepoint` take and return `Font`/`Vector2`/`Color` by value on the main thread; the TrueType header reads sit next to the loader that needs them | a Lean struct-by-value FFI |
| c/ideil_gui_px.c | 70 (59) | round 5 V1: ideil_gui_px_clear, ideil_gui_px_op (filled / stroked (rounded) rect, line, icon, clip push/pop into a 4096-entry store), ideil_gui_px_text (text into a 64 KiB pool), ideil_gui_replay_px (inside `ideil_gui_end`'s MAIN after the images: `DrawRectangleRec`, `DrawRectangleRounded`, `DrawRectangleLinesEx`, `DrawRectangleRoundedLinesEx`, `DrawLineEx`, UI text, icons, `BeginScissorMode` with an intersected 8-deep clip stack); static roundness, meet, scissor | the ops are raylib draws taking `Rectangle`/`Vector2`/`Color` by value, replayed every frame in window points after the canvas blit on the main thread; which op goes where (points), the colours and the layout are Lean (`ChromeOp`, `Ideil.UI.PxChrome`, `IdeilGui.Render.drawChrome`, `IdeilGui.Raylib`) | a Lean struct-by-value FFI |
| c/ideil_gui_icons.c | 38 (31) | round 5 V1: ideil_gui_icons_load (the bundled Codicons file Lean found: `IdeilGui.Raylib.codiconPath`), ideil_gui_icon_draw (one code point of U+EA60–ECFF at a point size, its em box top-left at (x, y)), ideil_gui_icons_unload; static icon_font (4 pixel sizes cached) | `LoadFontData`/`DrawTextCodepoint` by value on the main thread | a Lean struct-by-value FFI |
| c/ideil_gui.h | 47 (32) | declarations only: `MAIN(...)`, `ideil_gui_on_main`, the shared globals `g_cw g_ch g_fs g_w g_h g_canvas g_shot` (QA-0), `g_clear g_cursor` (round 5 V2), the font functions (WP2-P8; `ideil_gui_draw_cp`, F1a), `ideil_gui_replay_decos` (WP3-U1); F-A: `ideil_gui_hook_keys`, `ideil_gui_drain_keys`, `ideil_gui_load_cps`, `ideil_gui_dyn_*`; WP3-U3: `ideil_gui_cocoa_activate`; round 4 C3: `ideil_gui_replay_images`, `ideil_gui_images_unload`; round 5 V1: `ideil_gui_ttf_prep`/`_ttf_ratio`, `ideil_gui_load_face`, `ideil_gui_ui_text`, `ideil_gui_replay_px`, `ideil_gui_icon_draw`, the unloads | shared by the seven GUI C files above and below | goes with them |
| c/ideil_gui_keys.c | 51 (38) | ideil_gui_hook_keys (after `InitWindow`: `glfwSetCharCallback`, `glfwSetKeyCallback` chained to raylib's), ideil_gui_drain_keys (into `ideil_gui_poll`'s array); static on_char (64 Ki ring instead of raylib's 16-entry char queue, QA6-A04), on_key (F12 kept from raylib so its built-in `screenshotNNN.png` capture never runs, and queued for the editor, QA6-A08), push (F-A) | GLFW's callbacks are C function pointers called inside `glfwPollEvents` on the main thread; raylib offers no hook for its char queue size or its F12 capture (docs/decisions/WP3-FA-fixes.md) | a raylib build with `SUPPORT_SCREEN_CAPTURE` off and a larger `MAX_CHAR_PRESSED_QUEUE` (then this file goes) |
| c/ideil_gui_glyphs.c | 79 (63) | ideil_gui_dyn_for (remember a code point no font has), ideil_gui_dyn_reload (next frame: small fonts with exactly those code points from SFNS, Arial Unicode, AppleGothic, STIX Two Math, Courier New (final fix round, QA7-403: U+1D00-1DBF)), ideil_gui_dyn_unload, ideil_gui_dyn_pending (F-2: the idle loop draws one more frame); static has (F-A, QA6-A01) | `LoadFontData`/`GenImageFontAtlas`/`UnloadFont` take and return `Font` by value on the main thread; the glyph lookup runs inside the C drawing loop | a Lean struct-by-value FFI |

### Objective-C shims (macOS menu bar)

WP3-U3 and U3b (docs/decisions/WP3-U3-mac-menus.md). Objective-C with ARC (`-fobjc-arc`), linked only
into `ideil-gui`, wrapped in `#ifdef __APPLE__` like the C above; `scripts/purity-check.sh` globs
`c/*.m`. What the menus contain, their key equivalents and what each item does is Lean
(`IdeilGui/Menu.lean`: the table, `keySpec`, `encode`; `IdeilGui.readInput` and
`State.menuCommand`: the dispatch).

| File | Lines | Functions | Why Objective-C | Replaceable by |
|---|---|---|---|---|
| c/ideil_gui_menu.m | 98 (78) | ideil_gui_cocoa_activate (regular activation policy, activate; called from `ideil_gui_init` after `InitWindow`), ideil_gui_menu_build (the `NSMenu` bar from `Menu.encode`'s lines, on the main thread via `ideil_gui_on_main`; native items get their selector with a nil target, the others `-fire:` with the entry id as tag), ideil_gui_menu_poll (drain the id ring); `IdeilMenuTarget` (-fire: pushes `[sender tag]` into a 64-slot ring under a mutex; NSMenuDelegate `menuHasKeyEquivalent:…` returns NO; F-1: AppKit still fires items on their key equivalents, so -fire: marks those with bit 16 (Lean turns them back into the key, `Menu.eventOf`) and ignores them while a panel such as About is the key window, closing it on Cmd-W; round 4 B3: also while the web window (identifier `ideil.web`, main as well as key) is key, closing it on Cmd-W and letting Cmd-Q through); static item; round 5 B8: `-fire:` gives a focused web page its edit keys first (`ideil_webview_key`, c/ideil_gui_webview3.m) and treats every `ideil.web*` window like round 4's web window | `NSMenu`/`NSMenuItem`, target/action and `NSApplication` activation are Objective-C API, called on the main thread inside the GLFW event loop; the objc runtime from plain C would need unverifiable `objc_msgSend` casts on arm64 | a Lean Cocoa binding (out of scope) |
| c/ideil_gui_idle.m | 35 (26) | ideil_gui_idle (F-2, QA6-207: on the main thread, wait up to `ms` for a Cocoa event without dequeuing it, `nextEventMatchingMask:untilDate:inMode:dequeue:NO`; the GUI loop calls it instead of drawing a frame when nothing changed); ideil_gui_wake (F-1, QA7-101: posts an application-defined `NSEvent` so a running peek returns at once; any thread); ideil_gui_set_appearance (F, QA6-112: `NSApp.appearance` Aqua / DarkAqua from the theme, so the title bar follows Light+) | peeking at the AppKit event queue is Objective-C API on the main thread; GLFW has no "wait without dispatch", and dispatching outside raylib's `PollInputEvents` would lose its pressed/released edges | a Lean Cocoa binding (out of scope) |
| c/ideil_gui_cocoa.m | 82 (68) | ideil_gui_cocoa_prelaunch (WP3-U3b, was `mac/launcher.m`: inside a `.app` only: elan check, PATH, with no argument `[NSApp run]` until launching finished (a file or folder document arrives first), chdir to the folder (or the file's folder), the Lean `main`'s argv; WP4-W1: no document → no argument, the Welcome tab; the prelaunch Open/New alert is gone); static output, setupPath, noToolchain; `IdeilLaunch` (NSApplicationDelegate: application:openFiles:, applicationDidFinishLaunching:, done:) | the open-document Apple Event, the file dialogs and the missing-toolchain alert are Cocoa API, and must run on the process main thread before any Lean code (LaunchServices delivers the document to the process it started); a separate launcher that `exec()`ed the GUI left the process without a menu bar System Events could see (docs/decisions/WP3-U3-mac-menus.md) | taking the document after start-up (a Lean `AppMsg` from an Apple Event handler), or a Lean Cocoa binding |
| c/ideil_gui_open.m | 82 (61) | ideil_gui_pick_path (WP4-W1: `File > Open Folder…` / `Open File…`: an `NSOpenPanel` for one directory or one file, starting in the given directory, run modally on the main thread via `ideil_gui_on_main`; returns the path, `""` when cancelled; F-1, QA7-102: then makes the editor window key again and its view first responder); ideil_gui_open_poll (F-1, QA7-101: the first call installs `IdeilDocs` as the `kAEOpenDocuments` Apple Event handler, replacing NSApplication's, which after launch went to `NSDocumentController` and its modal error alert; returns and clears the queued paths, under `@synchronized`) | the native open panel and the Apple Event manager are Objective-C API on the main thread; the Lean thread waits in `ideil_gui_on_main` while the panel is up | the path prompt (`State.pathPrompt`, both shells; `IDEIL_GUI_NO_DIALOGS=1`), or a Lean Cocoa binding |
| c/ideil_gui_webview.m | 99 (90) | round 5 B8 (docs/decisions/WP5-B8-webview-embed.md): ideil_gui_webview_show (create the tab's `WKWebView` in its host view and load the URL; the host goes into the raylib window's content view above the GL view, frame in window points, top-left origin), _hide, _load, _go (back/forward/reload/focus/blur), _poll (the `kind\tid\targ` queue, ≤ 64, a push wakes the idle peek); ideil_webview_push/_main/_get/_make/_load/_forget (shared with the two files below); the navigation delegate (`lean:`/`ideil:` → `jump`, cancelled; `nav`, `done`, `fail`, the title via `document.title`), `target=_blank` in place; a user script sets `<html data-lean-links>` (WP5-S3 anchors) | WebKit and AppKit are Objective-C only | a Lean ObjC bridge (none planned) |
| c/ideil_gui_webview2.m | 90 (81) | round 5 B8: ideil_gui_webview_detach (the host + view into an `NSWindow` "ideil.webtab" with ◀ ▶ ⟳ Lean Dock buttons; again: raise it), _dock (out of the window, back at the next show), _close (window and view), _snapshot (`takeSnapshotWithConfiguration` → PNG; the Lean thread spins the main run loop ≤ 3 s), _pump (the viewer mode's event loop, `finishLaunching` once) | same | same |
| c/ideil_gui_webview3.m | 84 (73) | round 5 B8: `IdeilWebHost` (keeps the keys/scrolls/clicks the page leaves from the GLFW view; a left press in the page pushes `focus`; `performKeyEquivalent:` before WebKit: Cmd-C/V/X/A/Z/Shift-Z/F to the page, Cmd-Q/H/M/, to the menu bar, Cmd-W closes a detached window, other Cmd/Ctrl/F-keys queued as `key` lines in `IdeilGui.Keys` packing), ideil_webview_host/_host_drop, ideil_webview_focused, ideil_webview_edit, ideil_webview_key (for `-fire:`); static packed | same | same |
| c/ideil_gui_webfind.m | 58 (47) | round 5 B7: ideil_webview_find (Cmd-F with a page focused: `evaluateJavaScript` of a small in-page find bar — input, "n of m", Enter / Shift-Enter, Esc; matches marked with the CSS Custom Highlight API; WKWebView on macOS has no find UI of its own) | same | same |

External library: raylib 6.2 (Homebrew's `libraylib.a`, linked statically since F-A so that GLFW's
public API is reachable; it brings in GLFW and the Cocoa, IOKit, CoreVideo and OpenGL frameworks),
for `ideil-gui` only. System fonts used at run time: Menlo (round 5 V1, the editor; `IDEIL_GUI_FONT`
overrides it; SF Mono when it is missing), then Apple Symbols and Arial Unicode as glyph fallbacks, and
on demand SFNS, Arial Unicode, AppleGothic and STIX Two Math (F-A); round 5 V1: the UI font SF Pro
(`SFNS.ttf`), Helvetica Neue Bold for bold UI text, and the bundled Codicons (`vendor/codicons`,
CC BY 4.0, `docs/THIRD-PARTY.md`).

## macOS app shell (mac/)

`scripts/bundle-app.sh` wraps `ideil-gui` as `dist/IDEIL.app` (docs/MAC-APP.md), copied in as
`Contents/MacOS/IDEIL`, the bundle's only executable (`CFBundleExecutable`). Since WP3-U3b there is
no Objective-C under `mac/`: the former `mac/launcher.m` (a Cocoa process that took the Finder
document and `exec()`ed the GUI) is `c/ideil_gui_cocoa.m`, run by the GUI's own entry point before
the Lean thread (row in the Objective-C group above). `scripts/purity-check.sh` still globs
`mac/*.m` so a new file there would need a row.

Not bundled: the Lean toolchain (elan at `~/.elan`, as for the terminal `ideil`). Bundled: Homebrew's
`libraylib` (relinked to `@executable_path/../Frameworks`), `mac/IDEIL.icns` (drawn by
`scripts/mac-icon.py`), `mac/Info.plist` (declares the `.lean` document type).

