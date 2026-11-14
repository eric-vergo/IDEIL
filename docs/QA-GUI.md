# Driving the IDEiL GUI as an agent (QA-0)

Two ways, for two jobs:

| | Real input: `scripts/mac-drive.sh` | Scripted: `IDEIL_GUI_SCRIPT` via `scripts/gui-drive.sh` |
|---|---|---|
| use for | manual QA passes (the PLAN-3 "Manual QA rule") | deterministic repros for `BUGS.md`, smoke, CI |
| input | real macOS events (Quartz `CGEventPost`, System Events) through the window server | `Event`s injected into the app's loop by `IdeilGui/Script.lean` (no OS input) |
| exercises | the whole stack: focus, raylib/GLFW key and mouse handling, menus, HiDPI | the reducer, renderer and C drawing; not the OS input path |
| capture | `mac-drive.sh shot` = `screencapture -l <window id>` (window frame, title bar, real pixels) | `shot <png>` step = `LoadImageFromScreen` at the end of the frame (content area only) |
| needs | Accessibility + Screen Recording for the terminal | nothing |

Both captures are at render resolution (Retina 2x: a 1120 x 800 point window is 2240 x 1600 px).

## What the user granted

Terminal (the app the agent's shell runs in) has **Screen Recording** and **Accessibility**
(verified 2026-10-25: `screencapture -x` and System Events menu queries work). Any other terminal
app needs the same two grants, then a restart of that app.

Round 4 (Apple M2 Ultra, from 2026-11-08): the agents' shell runs inside VS Code, so the grants go to
VS Code. Automation (System Events) and Accessibility were granted on 2026-11-09 at 10:20 / 10:40,
Screen Recording at ≈ 13:40 after a full VS Code quit and relaunch. Until then QA ran in two reduced
modes, both still usable when a grant is missing:

- **Scripted-GUI mode** (no Automation / Accessibility; QA-2, QA-3, Q:
  `docs/decisions/WP4-QA2-mode.md`): `IDEIL_GUI_SCRIPT` step scripts through `gui-drive.sh`, incl.
  `menu <Menu> <Item>` and `mouse …` steps, which feed the same `AppMsg` path as real events; the
  real WKWebView; the real TUI through the pty harness. No native panels, no real pointer.
- **Real input without Screen Recording** (V, `docs/qa/round5/VERIFY.md`): `mac-drive.sh` input plus
  an in-app *shot clock* (`IDEIL_GUI_SCRIPT` = `wait 1500` / `shot NNNN.png` repeated, with
  `IDEIL_GUI_SHOT_DIR`): the app writes its own window content every 1.5 s with no permission (no
  title bar, native panels, menus or a detached web page's window; those are checked by AX queries, `IDEIL_WEB_TRACE=1`,
  config/session files and `ps`). AX menu queries are slow (4–29 s) in clock-driven instances only.
  `mac-menu-check.sh` reports its sidebar step as `SKIP (… grant Screen Recording …)` here (F-V,
  QA7-504).

Probe each at the start of a pass: `osascript -e 'tell application "System Events" to name of first
process whose frontmost is true'` (Automation), `osascript -e 'tell application "System Events" to key
code 63'` (Accessibility), `screencapture -x /tmp/probe.png` (Screen Recording: `could not create
image from display` when missing).

## Safety: the machine must never shut down, restart, log out or sleep (round 5 F-3)

Eric's hard rule since the incident of 2026-11-10 16:28 (`docs/decisions/WP5-F3-shutdown-incident.md`:
a synthetic Cmd-Q through the global HID event tap was followed by the IDEiL process asking loginwindow
for the shutdown dialog). Built into the tools; every agent inherits it:

1. Never run `shutdown`, `halt`, `reboot`, `pmset sleepnow`, `launchctl reboot`, or `osascript` telling
   System Events / Finder / loginwindow to shut down, restart, log out or sleep. Never touch the Apple
   menu, the menu-bar extras, the Dock, Control Centre or loginwindow.
2. `scripts/mac-drive.sh` posts every pointer and key event **to the pinned IDEiL pid only**
   (`CGEventPostToPid`, `IDEIL_PID`), and refuses (exit 3, nothing posted) when that pid is not the
   frontmost application or when a pointer event's point is not on one of its windows (checked at
   event time, front to back).
3. Keys: an allow-list of ordinary key codes (letters, digits, punctuation, Return, Tab, Space,
   Backspace, Esc, F1–F12, Home / End / PgUp / PgDn / Delete, arrows; the four modifiers); refused:
   any other code (power, eject, media, brightness, volume, globe / fn, caps lock), Ctrl+Option+Cmd
   together, Cmd-Q with Shift / Option / Ctrl, Cmd-Option-Esc, Cmd-Tab, Cmd-Space, Ctrl-Space,
   Ctrl-arrows. Text goes as Unicode key events to the pid (no System Events `keystroke`).
4. Event types: only LeftMouseDown / Up / Dragged, RightMouseDown / Up, OtherMouseDown / Up,
   MouseMoved, ScrollWheel and KeyDown / KeyUp, every field set explicitly; no system-defined (NX)
   events, no event taps. `bash scripts/mac-drive.sh selftest` prints what the helpers would post
   (nothing is posted) and checks the refusals: run it and read it before real input.
5. Pointer input into IDEiL's GL view: pid-posted mouse events do not reach it, so presses go
   **in-process**: start the instance with `IDEIL_GUI_INJECT=<file>` and use
   `mac-drive.sh itap <target> <ms> [n]` (`c/ideil_gui_inject.m`: NSEvents posted into the app's own
   queue: AppKit's and GLFW's real path, nothing leaves the process). The scripted GUI
   (`mouse click @target`: press + release in one frame) and the stub tests cover the rest.
   `tests/gui/mac_tap_check.sh` also starts its instance with `c/ideil_aeguard.c` (every Apple Event
   the instance would send is logged and refused).
6. AX presses (`AXPress`, `menu <Menu> <Item>`) only on elements of the pinned pid; `menu` refuses the
   Apple menu and any power / session item; `activate` works by pid (never by bundle id: a
   user-launched `/Applications/IDEiL.app` shares it). Round 6 A4: `axsize <w> <h>` sets the pinned pid's
   window size by AX (no event is posted; 640 × 420 to 6000 × 4000 points). A window resize by mouse is done
   in-process (`drag`, `anim`, `zoom`, `fullscreen` lines of `IDEIL_GUI_INJECT`, `c/ideil_gui_inject3.m`;
   `tests/gui/a4_live_check.sh`), never by a posted drag on the window edge.
7. The global HID tap is not used (`IDEIL_DRIVE_POST=hid` is a guarded override that is not to be
   used while the incident's mechanism is unexplained).

## Parallel suites, background instances and the GUI lock (round 6 X3)

`docs/decisions/WP6-X3-parallel-tests.md`. **Agents run `bash scripts/accept.sh`** for a package's
acceptance (one build, every lock-free check at once, the short locked tail, the crash-dump check, one
table; how to read it: "Reading accept.sh" below).

- **Never start `accept.sh` or `qa.sh` under `nohup`**: the children inherit an ignored SIGHUP, and
  the pty suite's SIGHUP test (`test_crash`) then fails. Run them in the foreground, or in the
  background without `nohup` (a tool's background job, `setsid`).

- **Scripted runs need no lock.** `gui-drive.sh`, `v3-shots.sh` and `golden.sh` start the app with
  `IDEIL_GUI_BACKGROUND=1` (`c/ideil_gui_bg.m`): it never becomes the active or frontmost application
  (NSApplication's activation methods do nothing, the policy is Accessory: no Dock tile, no menu bar), every
  window is transparent, click-through and parked at x, y < -20000 before it is ordered in (AppKit's
  constraint to a screen off), the general pasteboard is a private one, App Nap is held off. The scripted
  steps, shots (the offscreen frame), probes, web tabs (WKWebView snapshots) and the in-process servers
  work as in a visible window: every golden 0 px, the same expects and probes (the decision file has
  the comparison). So scripted runs from any number of worktrees go side by side, and next to another
  agent's real-input run, without taking its focus, keys, pasteboard or window place.
  `GUI_FOREGROUND=1` gives the visible, frontmost window of before (take the lock then).
- **Suites are parallel.** `gui-smoke.sh` (45 flows + each `t1b.sh` flow), `gui-regress.sh` (its checks,
  golden's runs at once), `tests/pty/run_par.py` (the pty suite in shards), `tests/engine/run.sh` (lanes),
  `qa.sh` (test stages at once) run jobs on `IDEIL_TEST_JOBS` workers (default min(8, cores / 3)) through
  `scripts/par.py`; every job also takes one of the **machine-wide test slots** (`IDEIL_TEST_SLOTS`, default
  cores / 2 = 12 here; an `flock` on `/tmp/ideil-test-slots/slot-<k>`, shared by every runner of every
  worktree, so several agents' suites share the machine instead of oversubscribing it); a flow, test, lane or
  check that fails while others run is run once more alone and named on a `retried alone` line (it passes only
  when that run passes); every job has its own temp dirs, config, work dir and shot names, one log
  (`<out>/logs/<flow>.log`, `.lake/engine-test-out/par/<lane>.log`, `<log-dir>/shard-<k>.log`); the summary
  lines are the serial run's. `--serial` (and `gui-smoke.sh --foreground`, `qa.sh --serial`,
  `tests/engine/run.sh --serial`, `python3 -m unittest discover -s tests/pty -v`) is the old run, for
  debugging. `gui-smoke.sh --flow <name>` / `gui-regress.sh --flow <name>` run one flow; `--list` names them.
- **Default output directories are per checkout**: `/tmp/ideil-gui-smoke.<checkout>`,
  `/tmp/ideil-gui-regress.<checkout>`, `/tmp/ideil-gui-drive.<checkout>`, `/tmp/ideil-v3-shots.<checkout>`,
  `/tmp/ideil-golden-out.<checkout>`; golden.sh's fixed folder name is `/tmp/ideil-golden.<checkout>.<n>/ideil-golden`.
- **The lock is for real input only**: `scripts/gui-lock.sh run [--why TEXT] <cmd…>` around anything that
  activates an app, posts real input or needs the visible frontmost window: `mac-menu-check.sh`,
  `tests/gui/mac_lights_check.sh`, `a3_firstclick_check.sh`, `a4_live_check.sh`, `mac_tap_check.sh`,
  `mac_qa6_a04_a08.sh`, `idle_cpu.sh`, `bundle-app.sh --test`'s two launches (it takes the lock itself),
  every `mac-drive.sh` stretch and any `GUI_FOREGROUND=1` run. It keeps the directory `/tmp/ideil-gui.lock`
  (older worktrees' `until mkdir …; rmdir` still interoperate: an empty directory is their holder and is
  waited for, never removed), writes `owner` inside (pid, the pid's start time, worktree, start, why),
  removes a stale lock (holder dead or its pid reused) with a message, prints the holder every minute
  while waiting, gives up after `IDEIL_GUI_LOCK_WAIT` seconds (default 5400; exit 75), and is re-entrant
  (a `run` inside a `run` of the same holder runs at once). `gui-lock.sh status` says who holds it.
  Never remove a lock you did not take; the input guards (this file's "Safety") are unchanged.
- **Results are reused, not repeated**: a pass of `gui-smoke`, the bundle test and each `accept.sh` check is
  stamped with the tree state (`scripts/tree-stamp.sh`: the commit's tree, the diff, untracked files, the
  built binaries); `mac-smoke.sh` and `accept.sh` report `PASS (reused …)` for a fresh stamp instead of
  running the check again (`MAC_SMOKE_FORCE=1`, `accept.sh --force`).

### Watch mode: one suite on the owner's display (round 6 W1)

`docs/decisions/WP6-W1-watch-mode.md`. The owner's toggle, **off by default**; agents never turn it on or off,
they honour it.

```
bash scripts/watch.sh on                  # watch gui-smoke (the default)
bash scripts/watch.sh on --suite t1b      # or gui-regress, golden, docs-shots, t1b
bash scripts/watch.sh off
bash scripts/watch.sh status              # on/off, suite, since, the watch slot, the last 5 watched runs
```

- **State**: `<git common dir>/ideil-watch` (`/Users/eric/Github/IDEIL/.git/ideil-watch`), one file for every
  worktree, kept across reboots; no file = off. `IDEIL_WATCH=on|off` overrides it for one run
  (`IDEIL_WATCH_SUITE` its suite).
- **What he sees**: the next suite of that name that any agent runs (`gui-smoke.sh` / `gui-regress.sh`, so
  every `accept.sh`) shows its flows one after the other in an ordinary-size IDEiL window, raised in front once
  per window but never active (his keystrokes stay with his app; the window is click-through), with a caption
  below it: `watch: gui-smoke · v5_tabs · 31/61 · IDEIL-wt-w1`. Every other suite stays hidden and parallel.
  When he brings another app to the front, later windows open without being raised. A short idle pause after
  each shot and expect, and before quit (`IDEIL_WATCH_PACE_MS`, default 400; 0 = none), only in watched runs.
- **One at a time, nobody waits**: the first runner to reach its watched suite takes the machine-wide watch
  slot (`/tmp/ideil-watch.slot`); any other runs that suite hidden and says `watch slot busy`. Each watched flow
  takes the GUI lock without waiting and gives it back after the flow; when the lock is held or another runner
  waits for it, that flow runs hidden instead (`watch: <flow> runs hidden (…)`).
- **Results**: as a hidden run (same flows, checks, logs, summary); a flow that fails watched runs once more
  hidden (`retried hidden`); `accept.sh`'s row starts with `(watched)`.
- **Cost**: a watched gui-smoke is serial: about 11 minutes (652 s measured, half of its flows yielded to another runner's lock and ran hidden) against about 70 s hidden (`docs/status/WP6-W1.md`),
  and `accept.sh`'s phase 2 waits for it; a watched golden about the same as hidden (≈ 75 s).

### Reading accept.sh

```
| check        | result | seconds | dumps | summary (log)
| build        | PASS   |      40 |     0 | Build completed successfully (...)
| qa           | PASS   |     ... |     0 | QA PASS (full, ...s): build=ok unit=ok ... pty=skip docs=skip crashdump=ok
| pty          | PASS   |     ... |     0 | Ran 225 tests in ...s  OK
...
accept: wall ... s; GUI lock held ... s, waited ... s for it; IDEIL_TEST_JOBS=8; logs .lake/accept/<date>
ACCEPT PASS (14 checks)
```

One row per check: `result` PASS / FAIL / `PASS` with `reused: …` in the summary; `seconds` its wall time;
`dumps` the new crash dumps that appeared while it ran (the `crashdump` row: the run's total, which fails the
run); the summary is the check's own result line (`QA PASS …`, `Ran N tests …`, `engine tests: N passed …`,
`gui-smoke: PASS …`, …) and the next line its log. A `FAIL` row: open that log (each suite names the failed
flow / test / lane and its own log inside it). `ACCEPT FAIL (n of m checks failed: …)` and exit 1 on any
failure. A status file quotes the table and the last two lines.

## Isolation: a scratch HOME for every run (round 6 F-6)

`docs/decisions/WP6-F6-home-isolation.md`. On 2026-11-12 a QA run's theme editor Save wrote the
owner's real `~/.config/ideil/theme.conf` despite `IDEIL_THEME=off` and an isolated config
(QA9-602). Now:

1. **The product** keeps every per-user file in one settings directory: `IDEIL_HOME=<dir>`, else
   `IDEIL_CONFIG`'s folder, else `~/.config/ideil`; each file's own variable still overrides it.
   With `IDEIL_THEME=off` the editor's Save writes nothing.
2. **The harness**: every script that launches IDEiL or a test executable sources
   `scripts/home-isolate.sh` after `crashpad-off.sh` (Python suites: `scripts/home_isolate.py`):
   `HOME` and `CFFIXED_USER_HOME` are a fresh `/tmp/ideil-home.<random>`, with `ELAN_HOME`, `PATH`,
   `PYTHONUSERBASE` and the Playwright browsers still the real ones and `IDEIL_REAL_HOME` the real
   home. An `open -n` launch passes `${IDEIL_OPEN_ISOLATE[@]}`. A new launching script gets the
   line too; a one-off launch by hand: `source scripts/home-isolate.sh` in that shell first (and the
   isolation variables of "Safety" on the command line as before).
3. **The guard**: `accept.sh` snapshots the real `~/.config/ideil` and `~/Library/*/*ideil*`
   (names, sizes, mtimes, hashes; it only reads) and its `home-guard` row fails on any change,
   naming the path. NSUserDefaults (`~/Library/Preferences`) cannot be redirected by any variable;
   the guard is what catches a write there. Never "restore" or delete a file the guard names:
   report it.

### Workspace trust in the suites (TR8)

Trust is on by default, and an app with no trust record for its project stops at the trust dialog (modal) on
the first open: in a hidden instance that is a timeout. The suites are opted in where the scratch home is made
(`docs/decisions/WP7-TR8-suite-trust.md`):

- `scripts/home-isolate.sh` and `scripts/home_isolate.py` export `IDEIL_TRUST` naming
  `<scratch home>/.ideil-suite-trust`, which trusts `/tmp`, `$TMPDIR` and the checkout (real paths). Every launch
  from such a script inherits it (`open -n`: through `IDEIL_OPEN_ISOLATE`); the Lean test mains set the same
  through `trustFixtureRoots` (`LeanTests/Support/Check.lean`). **A new test needs nothing** as long as its
  fixtures live under `/tmp`, `$TMPDIR` or the checkout and its script sources `home-isolate.sh` (or runs through
  `gui-drive.sh`, the pty harness or another launcher that does).
- **A restricted folder**: name your own trust file, empty (`: > "$w/trust-empty"`) or listing only some folders:
  `IDEIL_TRUST=$w/trust-empty` in `GUI_DRIVE_ENV`, `env={"IDEIL_TRUST": path}` for a pty `App`,
  `env IDEIL_TRUST=$TMP/trust` in a scenario, `Ideil.Project.Trust.override` (`withMode`) in process. The
  examples: `t1b.sh` flows `trust` and `trust-fsmonitor`, scenario `112_trust_prompt`.
- `IDEIL_TRUST=off` switches trust off (nothing is checked, nothing prompts); no suite uses it as a default.
- The gate `scripts/trust-suites-check.py` (`qa.sh` stage `trust-suites`) fails when a script starts `ideil`,
  `ideil-gui` or the bundle without going through this set-up, or a Lean test main does not set it up.

### The toolchain of the suites (TR5)

No suite depends on the toolchain `elan default` names (`docs/decisions/WP7-TR5-suite-toolchain.md`):

- `scripts/env.sh`, which `scripts/home-isolate.sh` sources (Python: `home_isolate.pin_toolchain`, called by
  `isolate()`), reads the checkout's `lean-toolchain` and puts that toolchain's `bin`
  (`$ELAN_HOME/toolchains/leanprover--lean4---v4.35.0/bin`, exported as `IDEIL_SUITE_TOOLCHAIN_DIR`) first on
  PATH, elan's proxies after it. elan is not asked, so a bare `lean` or `lake` in a suite is IDEiL's toolchain
  wherever it runs. **A new test needs nothing** as long as its script goes through that set-up.
- **A fixture on another toolchain** (`tests/fixtures/oldtc`, `tests/fixtures/beam436`) names it in its own
  `lean-toolchain`; its test runs that toolchain by full path: `tc="$(ideil_toolchain_dir "$(cat
  <fixture>/lean-toolchain)")"` in shell, `home_isolate.toolchain_dir(name)` in Python, and skips with the
  toolchain's name when it is not installed. Never `elan toolchain list`, never a bare `lake` in such a fixture.
- A project a test makes on the fly gets a `lean-toolchain` too; a PATH a test builds by hand keeps
  `$IDEIL_SUITE_TOOLCHAIN_DIR/bin` before elan's.
- The gate `scripts/toolchain-suites-check.py` (`qa.sh` stage `toolchain-suites`) fails on each of these; the
  proof `scripts/elan-default-check.sh` (`accept.sh` row `elan-default`) runs `qa.sh --quick` and the engine suite
  under a scratch `ELAN_HOME` whose default is the 4.36 toolchain; `--probe` runs only its two quick probes.

### The test build and the product (TR9)

Every hook a suite uses (`IDEIL_GUI_SCRIPT`, `IDEIL_GUI_DEMO`, `IDEIL_GUI_SHOT*`, `IDEIL_GUI_QUIT_MS`,
`IDEIL_GUI_UNFOCUSED`, `IDEIL_GUI_INJECT`, `IDEIL_GUI_BACKGROUND`, `IDEIL_WATCH_*`, `IDEIL_OPEN_URL`,
`IDEIL_SHELL`, `IDEIL_SHELL_ARGS`, `IDEIL_TRUST=off`) is honoured by the **test build** only
(`docs/decisions/WP7-TR9-product-build.md`):

- The suites run the test build, as before: `lake build ideil ideil-gui` (`.lake/build/bin/ideil`,
  `ideil-gui`) and the test bundle `dist/test/IDEiL.app` (`bash scripts/bundle-app.sh --flavour test`;
  `--test` builds it and runs its checks). Its window and terminal titles end with ` — test mode` while a hook
  is set. **A new suite needs nothing.**
- The **product** (`lake build ideil-product ideil-gui-product`, the default bundle `dist/IDEiL.app`) ignores
  all of them and does not even contain their names. Never point a scripted suite at it: the script is ignored
  and the run waits for its timeout. It is checked by `bash scripts/product-check.sh static <app>` (no hook
  name, no test object) and `launch <app>` (one launch under the GUI lock with every hook set; quit by pid).
- **A new test hook** is a constructor of `Ideil.Rt.TestHooks.Hook`, read with `TestHooks.get`, and its
  variable's name in `Ideil.Rt.TestBuild.envName`, nowhere else; a C-side hook goes into a test object of
  the lakefile's `ideil_gui_hooks_a` with an inert stand-in in `c/ideil_gui_nohooks.c`. `product-check.sh
  static` reads the names from those places.

## Disk and crash dumps (round 6 X1)

On 2026-11-11 the disk filled: `~/Library/Application Support/Code/Crashpad` held 589 GiB in 465 dumps
of 1-2 GiB (`docs/decisions/WP6-X1-crash-dumps.md`). A shell in a VS Code terminal inherits the task
exception ports of VS Code's Crashpad handler, and so does every test child: each one that aborts
(the deep-recursion fault fixture aborts `lean`, `ideil` or `ideil-engine` on purpose) got a full dump.

1. Every test entry script sources `scripts/crashpad-off.sh` as its first command (`qa.sh`,
   `tests/engine/run.sh`, `gui-smoke.sh`, `gui-regress.sh`, `mac-smoke.sh`, `mac-menu-check.sh`,
   `bundle-app.sh`, `v3-shots.sh`, `gui-drive.sh`, `preflight.sh`, `mathlib-check.sh`), and
   `tests/pty/harness_py.py` detaches itself: crashes then go to macOS's own ReportCrash (a ~40 KB
   `.ips` in `~/Library/Logs/DiagnosticReports`, as for an app started from Finder). A new test entry
   script gets the same line; a one-off command: `python3 -I scripts/crashpad_off.py <cmd> ...`.
2. `scripts/qa.sh` ends with the `crashdump` stage: it fails when the run added a dump that names this
   checkout and prints `<size> <executable> <dump>` for each. Any other suite:
   `scripts/crashdump-check.sh run <cmd> ...`; `scripts/crashdump-check.sh status` lists the folders.
   The check only reads the Crashpad folders.
3. **Agents never delete anything under `~/Library/Application Support/Code/`** (dumps included): note
   the files and hand them to the overseer, who clears them with the owner's approval.
4. Watch `df -h /` on long runs; below 100 GiB free, stop and report.

## Real input: `scripts/mac-drive.sh`

```
bash scripts/bundle-app.sh --install          # QA passes reinstall from the merged tree first
open -n --env IDEIL_RECOVERY=off -a /Applications/IDEiL.app ~/proj/Foo.lean
bash scripts/mac-drive.sh activate            # IDEiL to the front (bundle id, else the pid)
bash scripts/mac-drive.sh window              # "id x y w h": window id, frame in screen points
bash scripts/mac-drive.sh cell 5 2            # "x y": screen point of cell (col 5, row 2)
bash scripts/mac-drive.sh clickcell 5 2       # cell + click
bash scripts/mac-drive.sh click 208 180 [2]   # left click (2 = double click)
bash scripts/mac-drive.sh rightclick 416 160
bash scripts/mac-drive.sh drag 416 160 488 160
bash scripts/mac-drive.sh move 416 160        # hover
bash scripts/mac-drive.sh key C-b             # harness names: C-s F9 S-F10 A-Grave Enter Esc
bash scripts/mac-drive.sh key s cmd           # or a key plus modifiers: cmd shift alt ctrl
bash scripts/mac-drive.sh type 'theorem foo'  # text through System Events keystroke
bash scripts/mac-drive.sh menus               # menu bar item names of the IDEiL process
bash scripts/mac-drive.sh menu File Save      # click a real menu-bar item
bash scripts/mac-drive.sh shot /tmp/qa/step3.png      # the IDEiL window only
bash scripts/mac-drive.sh fullshot /tmp/qa/screen.png # the whole screen
```

`IDEIL_PID=<pid>` picks the process when several IDEiL processes run — pass it: other worktrees' scripted runs
start ideil-gui processes all the time (default: the newest that is not a background instance, round 6 X3, found with `ps`, matching `.../ideil-gui` or `IDEiL.app/Contents/MacOS/IDEiL`, case-insensitively, so an app
built before the round-6 rename is found too).
`scripts/mac-window-shot.sh <png>` is `shot` with a permission hint, and
`scripts/mac-menu-check.sh` (U3's check) launches the app and passes when an `IDEiL` menu exists.

The helpers are bash + `osascript`; mouse events, the window list and modifier chords use Quartz
through JXA (`osascript -l JavaScript scripts/mac-drive.js`), because the system Python has no
`Quartz` module (checked: `/usr/bin/python3 -c 'import Quartz'` fails) and AppleScript cannot
right-click or drag.

### Cell coordinates to screen points

The app writes `$TMPDIR/ideil-gui-geometry-<pid>.txt` whenever the geometry changes (start,
resize, zoom) and removes it at exit:

```
cellW cellH cols rows dpi renderW renderH      e.g.  16 40 140 40 200 2240 1600
```

`cellW cellH renderW renderH` are pixels, `dpi` percent (200 on Retina): points = pixels × 100 / dpi.
The window frame from `window` includes the title bar, and the content area is its bottom
`renderH × 100 / dpi` points, so

```
k   = dpi / 100
top = y + h - renderH / k
X   = x + (col + 0.5) * cellW / k
Y   = top + (row + 0.5) * cellH / k
```

which is what `mac-drive.sh cell` prints. Row 0 is the top row of the window content (the tab
bar when two or more files are open, else the first editor line); column 0 is the left edge of
the file tree. Example from the QA-0 run: window `164 98 1120 832`, geometry
`16 40 140 40 200 2240 1600` → title bar 32 pt, cell 8 × 20 pt, cell (5, 2) → (208, 180).

## Scripted: `IDEIL_GUI_SCRIPT` and `scripts/gui-drive.sh`

```
bash scripts/gui-drive.sh tests/gui/qa_smoke.txt tests/fixtures/ok.lean
shot: /tmp/ideil-gui-drive.<checkout>/qa_smoke_palette.png
shot: /tmp/ideil-gui-drive.<checkout>/qa_smoke.png
gui-drive: exit 0
```

`gui-drive.sh` builds `ideil-gui` (not with `GUI_DRIVE_NOBUILD=1`), runs it as a background instance
(round 6 X3: `IDEIL_GUI_BACKGROUND=1`, no lock needed; `GUI_FOREGROUND=1` for a visible window), copies the files into a temp dir (the app edits them; that
dir also holds `gui.log`, the app's stderr, so the file tree shows `gui.log` then the files), runs
the app with `IDEIL_GUI_SCRIPT`, `IDEIL_RECOVERY=off`, `IDEIL_RECENT=off`, prints every PNG
the script's `shot` steps wrote and exits with the app's code (124 after `GUI_DRIVE_TIMEOUT`,
default 120 s). Relative shot paths land in `GUI_DRIVE_OUT` (default `/tmp/ideil-gui-drive.<checkout name>`;
the app reads it as `IDEIL_GUI_SHOT_DIR`). `GUI_DRIVE_ENV="K=V ..."` passes more settings.
WP4-P1: the app always runs with `IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off` too (no native file
panels, no session file). `GUI_DRIVE_NOFILE=1` launches with no file argument (no
`scratch.lean`); `GUI_DRIVE_WORK=<dir>` copies the files into (and keeps) that directory instead
of a fresh temp one, so two runs can share it (session restore); a directory argument is passed
to the app unchanged (the folder argument), not copied. WP4-W1: `GUI_DRIVE_CWD=<dir>` is the app's
working directory (with `GUI_DRIVE_NOFILE=1`: the Welcome tab's workspace root); because of
`IDEIL_GUI_NO_DIALOGS=1`, `Open Folder…` / `Open File…` show the path prompt (rows
`[Open this folder]`, `..`, the entries; a press on a folder row descends), never the native
panel, so scripts stay deterministic (`tests/gui/welcome_mouse.txt`).

Script syntax (`IdeilGui/Script.lean`), one step per line:

```
# comment
wait <ms>                    hold the following steps for <ms> (wall clock)
idle <ms>                    as wait, but no frames are asked for meanwhile (the loop idles as
                             without a script: measure idle CPU inside it or after the last step)
key <name>                   C-s, <C-b>, F9, S-F10, A-Grave, C-=, C-Home, Enter, Esc, Tab, BS, Del,
                             Up/Down/Left/Right, Home/End, PgUp/PgDn, Space, Slash, Minus, a single
                             character; prefixes C- S- A- in any order (the tests/pty/harness_py.py
                             KEYS names without the <>, which are also accepted); s- is Cmd (round 6
                             F-2: C- is the Control key, so C-- is Go Back and C-2 tab 2 on macOS,
                             s-- zooms out, s-2 focuses the second group)
type <text>                  the rest of the line as character events (\alpha stays literal)
mouse press|release|click|drag|wheel|hwheel <col> <row> [left|right|middle] [count]
                             cells; press with count n is n presses with releases between (double/
                             triple click); click (round 5 F-3, QA8-302) is a press and its release in
                             the SAME frame with no hover frame first (a trackpad tap; `@name` too);
                             wheel count is signed (+ down, - up, default 1);
                             hwheel is the horizontal wheel (+ right, - left; round 4 M1)
move <col> <row>             pointer motion (hover; also what the pointer-shape code sees)
menu <Menu> <Item>           a menu-bar item by its titles (`IdeilGui.Menu.menus`), e.g.
                             `menu View Command Palette…`: the event the macOS menu bar sends for
                             a mouse choice (`AppMsg.command`); unknown or native items are a
                             parse error (WP4-P1)
resize <cols> <rows>         resize the window to that many cells (at the current cell size); the
                             window is sized again for that grid whenever a pane opens or closes,
                             until a `resize … pt`, so the script's cells keep their places
shot <png>                   PNG of the window content, taken at the end of a frame
quit                         press the close button; a dirty buffer asks and the driver confirms
                             with Ctrl-Q five frames later, as a user would
```

Frame rules: each frame runs steps until a `wait` that has not elapsed, or a `shot`, `resize` or
`quit` (one of those per frame). `shot` is deferred to a frame in which no scripted event was
injected, so the PNG shows the effect of every step before it. The engine is asynchronous: put
a `wait` (1–3 s) before a shot that should show goals or diagnostics. A parse error makes the
app exit 1 with `step script <file>: line N: …` on stderr. `IDEIL_GUI_DEMO=1` runs the
built-in script `Script.demo`. The old variables still work: `IDEIL_GUI_SHOT=<png>` (one shot
after `IDEIL_GUI_SHOT_MS`, default 6000) and `IDEIL_GUI_QUIT_MS`; `IDEIL_GUI_SHOT_CANVAS=1` makes
every shot the pre-QA-0 canvas texture (cells only: no pane lines, tab boxes or cursor).

`scripts/gui-smoke.sh [out-dir]` runs `tests/gui/qa_smoke.txt` on `ok.lean` this way and prints
the shot paths; then (WP4-P1) it lints every `tests/gui/*_mouse.txt` (a mouse-only script may use
only `wait move mouse menu resize shot quit`: a `key` or `type` line FAILs with the offending
line) and runs `tests/gui/quickpick_mouse.txt` with `IDEIL_CHROME=on`. Cell coordinates in a
mouse-only script are pinned by a unit check that computes `layout` for the script's window size
(`LeanTests/P1PickMouse.lean`, `ScriptCells`). Round 4 M3: the command bar's `≡` (cell 6,0) opens
the whole menu tree as a two-level menu (the names on rows 1..8 at x 6, a row's items beside it), so a
mouse-only script can reach any menu command without the `menu` step too; a right press on the status
bar opens the panel menu (Problems … Scratchpad, Key Reference). `tests/gui/menus_mouse.txt`, cells
pinned by `LeanTests/M3Menus.lean`.

pty scenarios (`tests/pty/harness_py.py`, WP4-P1): key `<C-Backslash>` sends `\x1c`, and
`open - 80x24` (a lone `-` path) launches `ideil` with no file argument. The stub tests (`LeanTests/GuiFeatures.lean`, sections 8 and 14) run the same
parser and wrapper on the recording backend with a fake clock.

## Reading PNGs with the Read tool

`Read` on a `.png` path shows the image. Retina captures are 2240 × 1600 or larger and are shown
scaled down (the tool says by how much: "multiply coordinates by 1.12"); small text stays
legible at that size. For an overview, `sips -Z 900 in.png --out small.png` first; for detail,
crop with `sips -c <h> <w> --cropOffset <y> <x> in.png --out crop.png` (`-c` alone crops around
the centre). Look at every shot after every step: a click that landed one row off looks like
success in the exit code.

## Gotchas

- **Modifier chords need held modifiers.** raylib reads Ctrl/Shift/Alt as key *state* at frame
  time (`IsKeyDown` in `ideil_gui_poll`), and System Events' `keystroke "b" using {control down}`
  presses and releases everything within one frame, so the app saw a bare B (Ctrl-B did nothing).
  `mac-drive.sh key` therefore posts Quartz events that hold the modifiers for 60 ms. A real
  user is never that fast, but very quick chords could hit the same thing (worth a QA-A look).
- **Focus stealing.** Real input goes to the frontmost app. Run `activate` before input, and
  do not touch the machine. Other agents' IDEiL windows (and `bundle-app.sh --test`, which opens
  two app instances) can take focus or be the "newest" process: pass `IDEIL_PID`. Background
  instances (round 6 X3, `IDEIL_GUI_BACKGROUND=1`) never take focus and have no window on a screen.
- **Points vs pixels.** Clicks and `window` are in points; PNGs, the cell size and the render
  size are pixels (2x on Retina). The title bar (32 pt on macOS 26) is inside the window frame
  but not inside the content; `mac-drive.sh cell` accounts for both.
- **`shot` vs `screencapture`.** The in-app shot has no title bar and needs no permission;
  `mac-drive.sh shot` (`-o`: no shadow) includes the title bar and is what the user sees.
- **The bundled app has no menu bar before U3**: System Events reports zero menu bars for the
  process (the unbundled `ideil-gui` gets GLFW's default `Apple / ideil-gui / Window` menus).
  `menus` then prints nothing, with a note on stderr.
- **Timing.** The app starts in about 1 s, the embedded engine's first check of a small file
  takes about 1 s more; `IDEIL_GUI_QUIT_MS` in an `open --env` kills a QA session at that time,
  so leave it out (or large) for a manual pass. `pgrep` returns nothing in the sandboxed shell:
  the scripts use `ps -axo pid=,comm=`.

## Regression scripts (F-A)

`scripts/gui-regress.sh [out-dir]` runs the `tests/gui/qa6_*.txt` scripts through `gui-drive.sh` and
checks pixels of their shots with `tests/gui/png_probe.py` (no third-party Python modules).
`tests/gui/mac_qa6_a04_a08.sh` needs real input (Accessibility) and is run by hand: it types 64
characters in one burst and presses F12 / Shift-F12 (QA6-A04, QA6-A08).

## Web tabs in scripted shots (round 5 B8)

The GL framebuffer has no native views, so a scripted `shot` (`IDEIL_GUI_SHOT`, `gui-drive.sh`) takes
each shown web tab's page with `takeSnapshotWithConfiguration` after the frame and draws it into the
PNG at the tab's rect (`IdeilGui.Raylib` `endFrame`, `ideil_gui_shot_overlay`), except at the holes the
page's mask was last given (an overlay's box: the window shows there, as on screen; round 7 BP1). The script steps
cannot click inside a page (they feed IDEiL's own events, not WebKit's); toolbar buttons, menus and
tabs work. `tests/gui/png_probe.py near` measures how much of a cell rect is near a colour (gui-smoke
checks the fixture page's white). Real clicks in pages: `scripts/mac-drive.sh click` (Accessibility).


## Pixel chrome: named targets and the composed layout (round 5 V3)

The GUI's chrome is drawn in window points between VS Code's floating cards
(`docs/decisions/WP5-V3-chrome.md`); cells are no longer at `col × cellW`. To click chrome:

- in a step script: `mouse press @tab:ok.lean`, `mouse press @status:gotoLine right`, `move @tree:a.lean`
  (the names: the decision file's "Named targets"; a missing name makes the app exit with an error);
  `resize 1440 900 pt` sizes the window in points (`resize <cols> <rows>` gives that grid and
  keeps it: the grid follows the window, so the window follows the script's grid);
- with real input: `scripts/mac-drive.sh targets` lists the names, `target <name>` prints the
  screen point, `clicktarget <name> [n]` clicks it; `cell <col> <row>` maps through the tile that
  shows the cell (the targets file `$TMPDIR/ideil-gui-targets-<pid>.txt`);
- the reference state for shots / goldens: `bash scripts/v3-shots.sh` (tests/fixtures/v3review,
  1440 × 900 points, Dark 2026, engine off, `tests/gui/v3_reference_mouse.txt`).

`IDEIL_PX_CHROME=off` keeps V1's fallback: the whole cell grid at the window's origin, every chrome
element in cells.

## Assertions in scripts: `expect`, `probe`, `web` (WP5-T1b)

`docs/decisions/WP5-T1b-harness.md`. A scripted run can now check behaviour itself; prefer this to shots
whenever the effect is state or text:

```
expect [ms] <key…> <op> <pattern>   wait (default 10000 ms) until probe <key> satisfies <op>:
                                    ~ contains, !~ does not, = equals, != (both trimmed);
                                    else the app logs `ideil-gui script: expect failed (step n, ms):
                                    <key> <op> <pattern>; got: <value>` and exits 3
probe <key…>                        print `probe <key>\t<value>` (newlines as ⏎) on stderr
appearance light|dark               the system appearance the app reads from now on (its own
                                    read, `Backend.systemLight`, answers so; the system's
                                    setting is never touched): tests of following the macOS
                                    appearance
web <id> <verb> [arg]               act in web tab <id>'s page: click <css>, clicktext <text>,
                                    type <text>, key Enter|S-Enter|Esc, scroll <y>, eval <js>,
                                    find (the in-page find bar), button <title> / close (the
                                    detached window's strip buttons / close button); click and
                                    clicktext send IDEiL a press in the page first (the user's
                                    hand: a `lean:` link or a link to another site acts only after
                                    one, Ideil.UI.WebGate), eval sends none (a page script)
mouse <kind> @text:<s>[#n]          press where the frame's cells show <s> (`_` = space; #n the
                                    n-th occurrence in reading order)
mouse <kind> @chrome:<s>            press on the first pixel chrome label containing <s>
```

Probe keys (`IdeilGui/Probe.lean`): `tab title file kind cursor line lines dirty readonly diags progress tabs
tabs2 group docs focus mode overlay message clipboard panel sidebar infoview prefs pinned paused
goals webtabs freshness screen chrome targets site picksel` (round 6 F-2: the blueprint server's URL, the
quick pick's selected row), `math` (`ready R failed F drawn D`: the formulas laid out and rejected, and the
ones drawn in the frame), `store` (`ops N pool B dropped D cut C`: the frame's pixel-chrome store, ops dropped
for want of room, formulas left out), `themeslot` (the theme designer's selection, as its probe line names
it), `target <name>`, `filecount <path|$VAR> <text>`,
`log <text>` (a web event line seen), `page <id> url|title|scrolly|win|findcount`, `page <id> text
<css>`, `count <css>`, `attr <name> <css>`, `js <expr>`. `expect` reads the frame after the steps
before it (it waits for a frame without injected events), so most `wait` guesses can go: write
`menu Blueprint Open` then `expect 20000 page 1 title = …`.

The flows (`tests/gui/t1b.sh [out] [web noper fresh infoview chrome search]`, run by `gui-smoke.sh`):
`t1b_web_flow` (viewer: open, links, `lean:decl` → file and line, Reveal, history, find bar, detach /
dock / close), `t1b_web_noper` (the real Noperthedron site when `/tmp/noper5/_out/site` exists: the
light / dark switch across pages and a reload, `lean:decl`, Reveal, Ready to Prove, the graph),
`t1b_fresh_flow` (stale → banner → rebuild → the changed page reloads at its scroll, fresh → no
build, force, rebuild on save with its 2 s debounce, a failed rebuild's banner), `t1b_infoview` (the
PLAN-3 infoview checklist), `t1b_chrome` (every chrome target by name with its effect), `t1b_search`, `t1b_web_gate` (flow `gate`:
a page script's `lean:` link and links to other sites refused, pressed ones act, at most three browser
opens, a real in-process tap recorded as a press), `tr6_trust_restricted` / `tr6_trust_trusted` (flow `trust`:
a marker project with an empty trust file, then with its folder trusted; the runner checks the markers, `.lake`,
a logging `git` shim and the app's descendant processes; the trust prompt answered Stay restricted by mouse first),
`tr7_trust_answer` (the same flow: the prompt answered by mouse, Stay restricted, the banner's Trust…, then Trust;
the runner checks the record and the worker) and `tr7_trust_site` (a built blueprint in restricted mode: Blueprint:
Open serves nothing and opens no web tab, only the prompt; after Trust the site is served and shown);
`tr8_trust_fsmonitor_restricted` / `tr8_trust_fsmonitor_trusted` (flow `trust-fsmonitor`, an `accept.sh` row, not in
the default list: a repository whose `core.fsmonitor` program writes a marker; restricted, no git call and no
marker; trusted, git runs and the marker is still not written); `policy` (in the default list: the site
server's content policy on a served page); `docs` (not in the default list: the built manual and books in
web tabs under the policy; `T1B_DOCS`, default `manual/_out/html-multi`, and `T1B_BOOKS`, default
`.lake/books/site`).

Other flows of the smoke list that later work added: `math_store_mouse` (a frame of many formulas: the
chrome never gives way, the formulas past the store's room are left out whole), `th18_header` (the theme
designer's header at narrow widths, the filter and the Contrast control by presses). `tests/gui/math_parity.sh`
compares formulas of every path kind, at 1x and 2x, with stored shots of KaTeX in a browser
(`tests/fixtures/math/katex-ref/`, with `SOURCE.txt`; the fixture `Unicode.lean` covers characters KaTeX's
fonts lack); `--regen` refuses, since new references need KaTeX 0.19.1 in a browser.

The frame trace (`IDEIL_GUI_TRACE=1`, `IdeilGui/FrameTrace.lean`) ends each `ft` line with `sp=` (the
editor's scroll position), `lp=` (the scrolled pane's, the OUTLINE section, the Key Reference and the
scratchpad included) and `gw=` (the editor groups' width in points, `-` without pixel chrome);
`scripts/trace-stats.py` reads `gw` for the side bar's parity row.
Limits: patterns lose repeated spaces (`2 goals` for `Tactic state  2 goals`); key routing into a
focused page (Cmd-F, Cmd-C) is native and stays real-input QA.

## Golden images (WP5-T1b)

`scripts/gui-regress.sh` ends with `tests/gui/golden.sh`: `tests/gui/golden_mouse.txt` (the V3/V4 reference state
of `scripts/v3-shots.sh`, with an `expect` before each shot so a golden never catches a half-drawn frame) on a copy
of `tests/fixtures/v3review` at a fixed folder name `…/ideil-golden/review` (no random folder name anywhere on
screen; round 6 X3: under `/tmp/ideil-golden.<checkout>.<n>/`, one per run, so worktrees compare at once), and
`golden_empty_mouse.txt` (the empty window); the runs go at once (the Markdown math run after the Lean math run in
the same folder: its tree shows the `ui.conf` that run leaves). Seven states: `v3_0_empty` … `v3_6_find`, stored in
`tests/gui/golden/` at point resolution (1440 × 900, the Retina shot averaged over 2 × 2 pixels: 40–120 KB each).
`tests/gui/golden_cmp.py` compares: per channel ±8, at most 0.5 % of the unmasked pixels; masks: the status bar
card (`@card:status`, from the run's `probe targetrects`: the check's timing, and V5's spacing changes there) and
the text cursor (`probe cursorpt`). On a failure it writes `<out>/golden/<name>.diff.png` (the shot darkened,
differing pixels magenta, masks blue). Non-Retina displays: SKIP with a message (the shots are not 2880 wide).

- Update after an intended visual change: `bash scripts/gui-regress.sh --update-goldens` (or
  `bash tests/gui/golden.sh <out> --update-goldens`), look at every `tests/gui/golden/*.png` with the Read tool, commit.
- A mask for another region: append `x,y,w,h` (points) or `@target` / `@prefix*` to the `golden_cmp.py` call in
  `golden.sh`.
- `GOLDEN_ENV="K=V …"` passes settings to the app (`GOLDEN_ENV=IDEIL_UI_TEXT=stb` must fail: the mutation check).
