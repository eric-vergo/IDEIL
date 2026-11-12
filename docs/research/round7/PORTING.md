# Windows and Linux builds

Round-7 research, agent B (Opus), 2026-11-12, branch `wt-r7b`. Companion of
`NON-LEAN-PORTING.md` (what to replace with Lean) and `TEX-RENDERER.md` (the math path without a
web view). Agent C covers reproducible builds and CI hardening; agent A the VS Code parity study.

## Summary

- **Most of IDEiL is already portable**: the Lean core, the reducer, the terminal UI's logic, both
  engines, the stub GUI and its 3,057 tests. IDEiL *started* on Linux x86_64 (round 1 ran its TUI and
  tests in a Linux container: `docs/PLAN.md`), and the lakefile still builds `IdeilGui` and the stub
  test everywhere (every GUI C file is wrapped in `#ifdef __APPLE__`). The macOS-specific parts are
  the 22 Objective-C files (menus, dialogs, web tabs, CoreText, live resize, title bar, test hooks),
  the font paths in three raylib C files, the bundle scripts, and the guarded real-input test tools.
- **Lean 4.35.0 ships for every target**: the release has `darwin`, `darwin_aarch64`, `linux`,
  `linux_aarch64` and `windows` archives (543–593 MB each, GitHub release of 2026-10-12).
- **The terminal UI is the first deliverable on both**: on Linux it is mostly a build and test
  exercise (the shims are POSIX); on Windows the five POSIX shims need Windows counterparts
  (console modes instead of termios, ConPTY instead of `openpty`/`fork`, `CreateProcess`, console
  control handlers instead of signals).
- **The GUI**: raylib + GLFW are portable; the hard questions are web tabs (WebView2 on Windows,
  WebKitGTK on Linux, or no embedded web view at all) and text (CoreText today; the stb path that
  exists as `IDEIL_UI_TEXT=stb` plus bundled fonts is the portable route).
- **Effort** (agent-days): Linux TUI 2–4, Windows TUI 8–12, Linux GUI 8–12, Windows GUI 12–18,
  packaging and CI 5–8 for both; web tabs on top: 6–10 per platform with a native web view, less
  if the manual and blueprints open in the system browser at first.

### Top three recommendations

1. **Linux TUI first, then Linux GUI without web tabs** (manual and blueprint in the system
   browser through IDEiL's in-process server, which already serves them over loopback): this
   reaches a usable Linux IDE fastest and exercises the portable 95 % before any new native code.
2. **Make the stb/bundled-font text path the default on non-Mac platforms**, with JuliaMono or
   DejaVu Sans Mono plus a math-capable fallback font bundled, and font discovery (fontconfig,
   DirectWrite) only for user-chosen fonts; this is also the path the pure-Lean math renderer
   draws through.
3. **One portable web-view shim over the `webview` library's model** (WebView2 on Windows,
   WebKitGTK on Linux) *only* once the browser fallback is in use and found wanting — and
   evaluate the pure-Lean HTML route (`NON-LEAN-PORTING.md` §3) before writing it; on Windows
   WebView2 is a system component and cheap, on Linux WebKitGTK drags in GTK and its main loop.

## 1. What is macOS-specific today

Counts from `docs/PURITY.md` regenerated with `python3 -I scripts/purity-doc.py totals` on
2026-11-12 (read-only): product 94.8 % Lean (68,183 Lean lines, 3,744 non-Lean lines in 50 files).

| Piece | Files | macOS-only because | Portable counterpart |
|---|---|---|---|
| Terminal and system shims (`c/ideil_sys.c`, `ideil_pty.c`, `ideil_term.c`, `ideil_signal.c`, `ideil_net.c`) | 5 C, 411 lines | — (POSIX: termios, `openpty`/`fork`/`setsid`, `poll`, `sigaction`, sockets) | Linux: as is (round 1 ran on Linux). Windows: new files (§3) |
| GUI raylib C (`c/ideil_gui*.c`) | 20 C, 1,523 lines | wrapped in `#ifdef __APPLE__`; font paths `/System/Library/Fonts/SFNSMono.ttf`, `SFNS.ttf`, `Apple Symbols.ttf`, `Arial Unicode.ttf`, `STIXTwoMath.otf` (`ideil_gui_font.c`, `ideil_gui_glyphs.c`, `ideil_gui_ui.c`); two files draw from the CoreText atlas (`ideil_gui_monotext.c`, `ideil_gui_uitext.c` over `ideil_gui_ct.m`) | raylib/GLFW are cross-platform; replace the guard by a platform switch, the font paths by bundled fonts, the CoreText atlas by the stb path |
| GUI Objective-C (`c/ideil_gui_*.m`) | 22 files, 1,630 lines | AppKit, WebKit, CoreText, Core Animation | per feature, §4 |
| App shell (`mac/Info.plist`, `mac/Credits.html`, icons) | 2 + data | bundle format | `.desktop` file + icon (Linux), resource file + icon + manifest (Windows) |
| Bundle and identity scripts (`scripts/bundle-app.sh`, `identity.sh`, codesign, `hdiutil`) | shell | `.app`, `codesign`, dmg | AppImage / tarball / `.deb`; zip / MSIX / installer |
| Guarded real-input test tooling (`scripts/mac-drive.sh` + `mac-drive.js` JXA, `mac-menu-check.sh`, `mac-window-shot.sh`, `tests/gui/mac_*`, `a3_*`, `a4_*`, `c/ideil_aeguard.c`) | shell, JXA, C | Quartz events, System Events, `screencapture`, dyld interposing | Linux: Xvfb + `xdotool` (X11) or a Wayland test compositor; Windows: `SendInput` in a test VM. In-process injection (`IDEIL_GUI_INJECT`) is the portable part |
| Lean code with platform branches | `System.Platform.isOSX` in `KeyMap.macGui`, `Build.lean` (SIGSTOP/SIGCONT numbers), `EngineBridge/Build.lean` (case-insensitive paths), `BlueprintCache` (cache dir), `App/Files.lean` (`/usr/bin/open` vs `xdg-open`); `/usr/bin/trash`, `/dev/null`, `/tmp`, `/private/tmp`, `IDEiL.app/Contents/…` paths (`Project/Tree.lean`, `Rt/IO.lean`, `OwnSource`, `Docs`, `Viewer`) | small | a `Platform` record in `Ideil.Rt` (paths, opener, trash, cache dir, key map family), filled per OS |
| Toolchain discovery | `~/.elan/toolchains/…` (`setupPath` in `ideil_gui_cocoa.m`, Lean side in `Ideil.Project.*`) | elan layout is the same on all three; `elan.exe`, `%USERPROFILE%\.elan` on Windows | same logic, Windows paths |

Portable today: everything under `Ideil/` except the few branches above; `IdeilGui` (Lean); the
three executables' Lean `main`s; the engine (embedded, supervised, external); the Lean-written IR
interpreter, regex engine, kernel route (lean4lean); the HTTP server for sites (`Ideil.Project.Serve`
over `c/ideil_net.c`).

## 2. The Lean toolchain on each platform

- **Releases**: Lean v4.35.0 has archives for macOS (x86_64, aarch64), Linux (x86_64, aarch64)
  and Windows (x86_64) — checked against the GitHub release's asset list on 2026-11-12. elan
  installs on all three.
- **C compilation**: Lean bundles clang and links with its own `ld.lld`/runtime; FFI C files are
  compiled by `leanc` (or the lakefile's `cObj`). On Windows the toolchain targets the MinGW ABI
  (`x86_64-w64-windows-gnu`) — so C shims must be MinGW-compatible C, and third-party libraries
  (raylib, GLFW) must be built for that ABI (raylib supports MinGW builds). Not verified here.
- **Runtime**: Lean's own `IO.Process`, `IO.FS`, tasks and libuv work on Windows (Lake itself
  depends on them). IDEiL's purity rule keeps `Ideil/Rt/` off them in favour of one-syscall C
  wrappers (`docs/PURITY.md`); on Windows that rule means writing a Windows `ideil_sys`. The
  alternative, deliberate and cheaper: on Windows, implement `Ideil.Rt.IO`'s interface over the
  toolchain's runtime IO (a second implementation file behind the same API), and keep the C
  shims only where the runtime has nothing (console modes, ConPTY, Ctrl-C handling).
- **GMP** is linked statically on all platforms (the LGPL question in `NIGHT-REPORT-6.md` (g) 1
  applies to every binary).
- **Lake** works on Windows; `lakefile.lean` code that shells out (`xcrun`, `install_name_tool`,
  the macOS SDK lookup) must be platform-guarded (it is mostly in the GUI target already).

## 3. Stage 1: the terminal UI on Linux and Windows

### Linux

1. CI build of `ideil`, `ideil-engine`, the unit / stub / engine suites on `ubuntu` (x86_64 and
   aarch64).
2. Fix what four rounds of macOS-only testing broke: `/proc` vs `ps` assumptions in the harness
   went the other way once already (`docs/HANDOFF.md` notes the reverse fix), `realpath` and
   `/tmp` handling, case-sensitive file systems (`docs/decisions/mac-case-insensitive-tests-dir.md`),
   `xdg-open`, `trash` (`gio trash` or the XDG trash spec instead of `/usr/bin/trash`), the
   SIGSTOP/SIGCONT numbers (already branched).
3. The pty suite (Python pexpect/pyte) and the Node harness (node-pty, xterm-headless) run on
   Linux as they are.

Effort: 2–4 agent-days.

### Windows

| POSIX shim | Windows replacement | Notes |
|---|---|---|
| `ideil_term.c`: termios raw mode, `TIOCGWINSZ`, SIGWINCH, fatal-signal recovery | `GetConsoleMode`/`SetConsoleMode` with `ENABLE_VIRTUAL_TERMINAL_INPUT` and `ENABLE_VIRTUAL_TERMINAL_PROCESSING`, `GetConsoleScreenBufferInfo` for the size, `WINDOW_BUFFER_SIZE_EVENT` from `ReadConsoleInputW` for resizes, `SetUnhandledExceptionFilter` for the recovery copy | Windows Terminal and conhost understand VT sequences; IDEiL's output (`Ideil.Term.Ansi`) is VT already |
| `ideil_pty.c`: `openpt`/`fork`/`setsid`/`TIOCSCTTY`/`execve`, `TIOCSWINSZ`, `tcgetpgrp`, `poll` | ConPTY: `CreatePseudoConsole`, `ResizePseudoConsole`, `CreateProcessW` with `PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE`, overlapped pipes | "foreground process group" has no direct counterpart; the integrated terminal's "busy" indicator needs another signal |
| `ideil_sys.c`: open/read/write/stat/mkdir/rename/list/pipe/spawn/wait/kill/environ/clock | Win32 (`CreateFileW`, `FindFirstFileW`, `CreateProcessW`, `WaitForSingleObject`, `TerminateProcess`, `QueryPerformanceCounter`), UTF-16 paths | or the toolchain runtime, see §2 |
| `ideil_signal.c`: SIGTERM/SIGHUP/SIGINT flag, child cleanup | `SetConsoleCtrlHandler`; Job Objects with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` for "no child left behind" | Job Objects are *better* than the POSIX version for the children rule |
| `ideil_net.c`: loopback listen/accept | Winsock (`WSAStartup`, `socket`, `bind`, `listen`, `accept`) | small |

Plus: path handling (drive letters, `\`, UNC, case-insensitive NTFS), CRLF in files the editor
opens (the buffer must keep line endings), `elan.exe` and `lean.exe`, `%LOCALAPPDATA%` for the
settings and caches. The test harness: Python's `pexpect` does not drive ConPTY (its Windows
support is `popen_spawn` without a terminal), so the pty suite must move to node-pty (which uses
ConPTY) or to a Lean test driver (`NON-LEAN-PORTING.md` §5).

Effort: 8–12 agent-days (shims 4–6, paths and files 2–3, tests 2–3).

## 4. Stage 2: the GUI

### What carries over

The raylib canvas, the cell grid, the pixel chrome (its own menus — the `≡` menu —, quick pick,
dialogs, toasts, hovers), input through GLFW callbacks (`ideil_gui_keys.c`, `ideil_gui_mbtn.c`),
the shape shader, the image tabs, the 2× offscreen frame. On Linux and Windows the GUI runs with
IDEiL's own title row or the native one; menus are IDEiL's pixel menus (already complete: the
`≡` menu lists every menu-bar entry), dialogs IDEiL's pixel dialogs.

### Per macOS feature

| macOS piece | Linux | Windows | Recommendation |
|---|---|---|---|
| Native menu bar (`ideil_gui_menu.m`) | none needed (pixel `≡` menu and the title row); a global menu (D-Bus `com.canonical.dbusmenu`) is optional | none needed; a Win32 menu bar is possible but un-modern | pixel menus only |
| Open panel / documents sent to the app (`ideil_gui_open.m`) | XDG Desktop Portal `FileChooser` over D-Bus, or `zenity` as a process | `IFileOpenDialog` (COM) | IDEiL's own Open Folder prompt first (it exists in the TUI and GUI), native dialog later |
| Unified title bar (`ideil_gui_titlebar.m`) | GLFW decorated window; client-side decorations only on Wayland | GLFW decorated window | native decorations |
| Live resize (`ideil_gui_live.m`) | GLFW size callbacks without a modal loop: easier | Windows' modal resize loop: the same problem as macOS, solved with `WM_SIZING` / a render thread | Windows needs its own variant |
| Idle wait (`ideil_gui_idle.m`) | `glfwWaitEventsTimeout` | `glfwWaitEventsTimeout` | GLFW's (portable) |
| CoreText atlases (`ideil_gui_ct.m`, `monotext.c`, `uitext.c`) | stb_truetype via raylib (`IDEIL_UI_TEXT=stb` path) + bundled fonts; FreeType + HarfBuzz if shaping is wanted | same, or DirectWrite | stb + bundled fonts (§5) |
| Web tabs (`ideil_gui_webview*.m`, 5 files + find, eval, test) | WebKitGTK (needs a GTK window or a GtkPlug in the GLFW window: awkward), CEF (100+ MB), or system browser | WebView2 (Edge, system component on Windows 10/11, embeddable as a child `HWND` of the GLFW window) | browser first; then WebView2 on Windows; Linux: separate top-level WebKitGTK window (IDEiL already supports detached web tabs) |
| Math renderer (`ideil_gui_math.m`, KaTeX in WKWebView) | — | — | the Lean renderer (`TEX-RENDERER.md`); until then the Unicode approximation |
| Background / watched instances, injection (test hooks) | Xvfb, a hidden window | hidden window, no activation | port the in-process injection; drop the AppKit-specific ones |
| Appearance (light / dark from the system) | XDG portal `org.freedesktop.appearance color-scheme` | registry `AppsUseLightTheme` | small |
| Clipboard | GLFW | GLFW | as today (GLFW) |

Effort: Linux GUI 8–12, Windows GUI 12–18 agent-days (without web views); web tabs 6–10 per
platform on top.

## 5. Text shaping and fonts

- Today: editor glyphs and UI text come from CoreText atlases with CoreText's font cascade; the
  stb path (`c/ideil_gui_ui.c`, `IDEIL_UI_TEXT=stb`) exists and is measured identically by the
  Lean layout (`UiMetrics`).
- IDEiL does not need complex shaping for code: monospace cells, no ligatures by default, Lean's
  Unicode is mostly single code points; combining marks and emoji are the exceptions (colour emoji
  already show `?`). So **no HarfBuzz at first**; a per-code-point fallback chain over bundled
  fonts covers Lean.
- **Bundle the fonts** for portability and identical goldens: a monospace face with wide Unicode
  coverage (JuliaMono, SIL OFL; DejaVu Sans Mono, Bitstream Vera licence; both cover most of
  Lean's symbols), a UI face (Inter, OFL; or Noto Sans), a math fallback (STIX Two or Noto Sans
  Math, OFL), Codicons (already bundled), KaTeX's fonts (math, MIT). Fontconfig / DirectWrite only
  for a user-chosen font.
- Golden images then compare across platforms *if* the rasteriser is the same (stb_truetype or a
  pure-Lean rasteriser; not CoreText, not FreeType's hinting): one more argument for the stb path.

## 6. Packaging

| Platform | Format | Signing | Notes |
|---|---|---|---|
| macOS (today) | `IDEiL.app`, dmg | ad-hoc `codesign`; notarisation is open | `scripts/bundle-app.sh` |
| Linux | tarball first; AppImage (one file, no install); `.deb`/`.rpm` later; Flatpak only if the sandbox suits an IDE that runs `lake` and `elan` (it largely does not) | optional GPG | the toolchain stays outside (elan in `~/.elan`), as on macOS |
| Windows | zip first; then an installer (Inno Setup or WiX) or MSIX | Authenticode; unsigned binaries trigger SmartScreen warnings | WebView2 runtime is preinstalled on Windows 11 |

The manual, the licences and the shipped source (`Contents/Resources/{docs,licenses,src}` today)
move into a platform-neutral `share/ideil/` layout; `Ideil.Project.Docs` and `OwnSource` look
there.

## 7. CI and tests

- **Runners**: GitHub Actions has macOS (arm64), Ubuntu (x86_64, arm64) and Windows (x86_64)
  hosted runners; the toolchain download is ~550–600 MB per platform per cache miss — cache
  `~/.elan`. (Reproducible builds and CI hardening: agent C.)
- **Per platform, every push**: `lake build --wfail`, unit, GUI stub (portable, 3,057 checks), engine
  unit and suite, the pty suite (Linux: as is; Windows: after the harness moves to ConPTY), the
  gates (style, doc-check, layering, purity, brand, feature coverage) — the gates are shell/Python
  and run on Windows under Git Bash or must be ported (`NON-LEAN-PORTING.md` §5).
- **GUI on CI**: the scripted GUI (`IDEIL_GUI_SCRIPT`) needs a display: Xvfb + Mesa on Linux, a
  Windows runner's desktop session (works on hosted runners); golden images per platform, or one
  set if the text path is stb everywhere.
- **Real-input tests**: macOS keeps its guarded tools; Linux can use `xdotool` inside Xvfb (no
  risk to a real session); Windows `SendInput` only inside a CI VM. The safety rules of
  `docs/QA-GUI.md` (pinned process, no global taps, no power keys) carry over as rules for the new
  tools.

## 8. Staged plan

| Stage | Deliverable | Effort (agent-days) |
|---|---|---|
| 0 | `Platform` record in `Ideil.Rt` for the scattered branches; CI matrix building the TUI and engine on Linux and Windows (allowed to fail on Windows) | 2–3 |
| 1a | **Linux TUI** release: tests green on Ubuntu x86_64 and aarch64, tarball | 2–4 |
| 1b | **Windows TUI**: console, ConPTY, process and file shims (or runtime IO), paths, CRLF, Job Objects; pty suite on node-pty | 8–12 |
| 2a | **Linux GUI** without web tabs: stb text and bundled fonts, pixel menus and dialogs, browser for manual / blueprint / web URLs, AppImage | 8–12 |
| 2b | **Windows GUI** without web tabs: as 2a plus the resize loop, installer | 12–18 |
| 3 | web tabs: WebView2 (Windows), WebKitGTK in its own window (Linux) — or skip in favour of the pure-Lean route | 6–10 each |
| 4 | math without the web view on all platforms (`TEX-RENDERER.md` stages 1–3) | see there |
| 5 | packaging polish: signing, `.deb`, MSIX, auto-update (if ever) | 4–6 |

## Not verified

- The Windows toolchain's C ABI (MinGW) and the build of raylib/GLFW for it; whether IDEiL's
  lakefile builds on Windows at all (not tried: no Windows machine, no downloads).
- That the Linux TUI still builds and passes today (it did in round 1; nothing was run on Linux in
  this research).
- WebView2 embedding as a child window of a GLFW window, and WebKitGTK alongside GLFW: from
  general knowledge of those APIs, not tried.
- pexpect's Windows limitations and node-pty's ConPTY support: from their documentation as known,
  not re-checked online.
- All efforts are estimates.
