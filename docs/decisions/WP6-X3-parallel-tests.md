# WP6-X3: the acceptance suites run in parallel; the GUI lock only for real input

## Problem
Round 6 was bound by its own tests: ~45–60 minutes of suites per package, and every GUI suite serialised across
all agents by `/tmp/ideil-gui.lock` (introduced when two agents' app windows fought for focus and keys). On
2026-11-11 19:02–19:53 one agent's gui-smoke → gui-regress → mac-smoke chain held the lock for 51 minutes while
two others waited.

## Classification: what each check really needs

| check | needs | lock | why |
|---|---|---|---|
| `gui-smoke.sh` (45 flows + 8 `t1b.sh` flows), `gui-regress.sh` (6 scripted checks), `golden.sh` (9 goldens), `v3-shots.sh`, anything through `gui-drive.sh` | in-process events (`IDEIL_GUI_SCRIPT`), shots from the frame (2x offscreen texture), probes, web tabs (WKWebView snapshots, in-process loopback servers), the math view (an offscreen WKWebView), `menu` steps (AppMsg, not the menu bar) | **none** | measured: identical results as background instances (below); scripted input never goes through the window server, a shot never reads the screen |
| `qa.sh` stages, the pty suite, `tests/engine/run.sh`, docs-build, the bundle's assembly, mathlib-check, mac-smoke's environment / TUI steps | no GUI at all | **none** | — (mathlib-check holds its own lock `/tmp/ideil-mathlib.lock`: the shared `/tmp/ideil-preflight-mathlib` project) |
| `mac-menu-check.sh` | the real menu bar of a frontmost app (System Events / AX) | **GUI lock** | activates the bundled app; menu-bar AX needs it frontmost |
| `tests/gui/mac_lights_check.sh` (mac-smoke's lights-check) | in-process NSEvents on the traffic lights + AXPress on the pinned pid, AXMinimized / AXFullScreen | **GUI lock** | the window must be a real visible window (minimise, full screen) |
| `a3_firstclick_check.sh`, `a4_live_check.sh`, `mac_tap_check.sh`, `mac_qa6_a04_a08.sh`, every `mac-drive.sh` stretch | activation, the key window, real AppKit event routing, real input | **GUI lock** | that is what they test |
| `bundle-app.sh --test` | `open -n` launches through LaunchServices (the document Apple Event) | **GUI lock** for the two launches only (~20 s); the assembly (~1–3 min) is lock-free | a LaunchServices launch activates the app |
| `tests/gui/idle_cpu.sh` | the idle CPU of a visible window (display link, occlusion state) | **GUI lock** | a background window is occluded (GLFW then paces frames by sleep), so its idle CPU is not the user's |

## The background instance (`IDEIL_GUI_BACKGROUND=1`, `c/ideil_gui_bg.m`)
A test hook, set by `gui-drive.sh`, `v3-shots.sh` and `golden.sh` (`GUI_FOREGROUND=1` turns it off). A constructor
(before `main`) replaces, with the Objective-C runtime:
- `-[NSApplication activate]`, `activateIgnoringOtherApps:`, `-[NSRunningApplication activateWithOptions:]`,
  `activateFromApplication:options:` → nothing (GLFW's window creation and IDEiL's own raise / detach / open-panel
  code call them);
- `-[NSApplication setActivationPolicy:]` → always Accessory (no Dock tile, no menu bar; GLFW and IDEiL ask for
  Regular);
- `-[NSWindow orderWindow:relativeTo:]` (every orderFront / makeKeyAndOrderFront) → the window is first made
  transparent (`alphaValue 0`), click-through (`ignoresMouseEvents`) and moved to x, y < -20000; the same again on
  every `NSWindowDidUpdateNotification`; `-[NSWindow constrainFrameRect:toScreen:]` → unchanged (measured: without
  it AppKit pulled the parked window back to (-940, 1314), its corner on screen);
- `+[NSPasteboard generalPasteboard]` → a private pasteboard of the process (a copy in one run never reaches
  another run, or the user's clipboard; measured: a scripted copy probed back, the system pasteboard unchanged);
- and holds an `NSActivityUserInitiatedAllowingIdleSystemSleep | NSActivityLatencyCritical` activity (an inactive
  app with no visible window would be App-Napped: timers coalesced, `wait` steps stretched).
The window is ordered in (so `page <id> win` still says `visible=1`, the GL drawable exists), never on a screen,
never key in an active app: keys typed by a person or posted by another agent's `mac-drive.sh` (to its pinned
pid, which must be frontmost) cannot reach it, and `mac-drive.sh`'s in-window check (front-to-back hit test on
on-screen windows) can never hit it. Measured with a read-only watcher (`NSWorkspace.frontmostApplication` and
`CGWindowListCopyWindowInfo` every 100 ms) during parallel runs: the frontmost application was never a background
instance; every background window was at x ≈ -21000, y ≈ 21400 with alpha 0.

## Isolation of each run
Every flow / test / lane already made its own work directory (`mktemp`), config (`IDEIL_CONFIG=off` or a temp
file), session / recent / theme / scratch history / blueprint cache off or temp, and unique shot names (checked:
no shot name repeats across `tests/gui/*.txt`). What was shared, and how it is separated now:

| shared before | now |
|---|---|
| fixed output dirs `/tmp/ideil-gui-smoke`, `/tmp/ideil-gui-regress`, `/tmp/ideil-gui-drive`, `/tmp/ideil-v3-shots`, `/tmp/ideil-golden-out` | one per checkout (`….<checkout name>`) |
| golden.sh's fixed folder `/tmp/ideil-golden` (its name is on screen) | `/tmp/ideil-golden.<checkout>.<n>/ideil-golden`: the visible names unchanged (all 9 goldens 0 px) |
| the system pasteboard | private per background instance |
| the frontmost app / key window | never taken |
| `/tmp/ideil-c4-saveall` (`LeanTests/C4Split.lean`) and `/tmp/ideil-fv-embedded-guard.lean` (`LeanTests/Engine.lean`) | per-run names (two concurrent `ideil-gui-test` / `ideil-engine-test` processes failed each other: `FAIL: Save All writes both groups' tabs (C4)`, `uncaught exception: no such file …`) — also true of two agents' `qa.sh` before X3 |
| `.lake/engine-test-out/diff.tmp` | one per lane |
| `/tmp/ideil-preflight-mathlib` (mathlib-check adds files and builds) | mathlib-check under `/tmp/ideil-mathlib.lock` |
| the in-process blueprint / docs servers | already per root (`Serve.preferredPort` hashes the root, a taken port falls back to a free one); every flow's root is a fresh temp dir |
| elan's default channel (a `lean` outside any project) | the pty workers set `ELAN_TOOLCHAIN` to the repository's toolchain (below) |

## The runners
- `scripts/par.py`: a job list (`name<TAB>command`) on N workers (`IDEIL_TEST_JOBS`, default min(8, cores / 3)), each
  job in its own process group with its own log; `--first` starts the longest first; results in list order.
- `gui-smoke.sh`: the 45 checks are the arms of `flow`, each run as `gui-smoke.sh <out> --flow <name>`; each
  `t1b.sh` flow is a job too. The final `gui-smoke: PASS (exit 0; window shots …)` lists the shots in the serial
  order. The QA8-109 WebKit-leak check moved after all flows (it covers every web flow, not only those before it).
  `--serial`, `--foreground` (the visible windows of before, under the lock), `--flow`, `--list`.
- `gui-regress.sh`: the same for its 6 scripted checks and golden (golden's runs at once); idle_cpu takes the lock
  itself (`--no-idle` for a caller with its own locked tail).
- `tests/pty/run_par.py`: discovers exactly `unittest discover -s tests/pty`, groups class-fixture classes
  (`test_project`'s built Lake copy) and the Mathlib tests (one multi-GB Mathlib process per run), assigns units
  longest-first to N shards (weights from `tests/pty/durations.tsv`: deterministic for a given file and N), one
  process and log per shard, and prints unittest's verbose lines, failure blocks, `Ran N tests in …` and
  `OK (…)` / `FAILED (…)` as the serial run does. A test that fails in its shard runs once more alone after the
  shards; it counts as passed only when that passes, and `pty: retried alone: <id> (FAIL in its shard, log …)` names it.
- `tests/engine/run.sh`: the sections are lanes (one per fixture of the first loop, one per editor-feature mode,
  rename, hovergoal, symbols, tokens, status, scratch, misc, lakeproj, nested, rok, oldtc, overflow, watchdog), then
  `post` (the checks that read other lanes' outputs: the tokens / completion / hover-goal / def-target lines).
  Same `engine tests: N passed, M failed` line; a failed lane runs once more alone and is named. `--serial`: one process.
- `qa.sh`: the build stages first, then its 14 test stages at once; the summary line keeps the serial order;
  `--serial` as before; `--no-pty` / `--no-docs` for accept.sh.
- `scripts/gui-lock.sh`, `scripts/tree-stamp.sh`, `scripts/accept.sh`: `docs/QA-GUI.md` "Parallel suites…".

## Timing-sensitive checks
- `50k first frame < 150 ms` and the other `ideil-test` timings: `qa.sh` reruns a failed `unit` stage once alone
  (`unit=ok(retried)`); F-2 (`wt-f2`) moves those checks to CPU time, which makes the retry moot.
- pty: the paste (< 4 s), resize (< 3 s) and stuck-worker (< 12 s) limits are unchanged; a failure under load is
  retried alone and reported (above).
- engine: the watchdog lane's respawn timings, the header-cycle RSS check (RSS is not load-sensitive): a failed lane
  is retried alone and reported.
- The external engine outside any project: `lean` resolves elan's default channel `leanprover/lean4:stable` over
  the network on every start (measured 14 s on the phone hotspot; `lean --version` in `/tmp`). Eight shards doing it
  at once timed out the 20 s idle waits of every `ExternalEngineUI` test and some scenarios (even alone 5 of them
  failed). The workers now set `ELAN_TOOLCHAIN` to the repository's `lean-toolchain` (the toolchain elan resolves to
  today, the one IDEiL is built with): the same `lean`, no lookup; external tests 27 s → 2.5 s each. Projects are not
  affected (IDEiL runs a project's toolchain by its path, `Ideil.Project.binDir`; scenario 95 on the 4.34.1 project
  passes). A first try put the pin in a per-worker temp root instead: the longer `/tmp/ip<pid>/…` paths pushed
  `| Markdown` off the 80-column status bar (scenario 79), so it was dropped.

## Bugs found on the way (fixed here)
- `scripts/v3-shots.sh`'s watchdog kept the caller's `$(…)` open for its whole `sleep` (as gui-drive.sh's did before
  WP5-T1b): every v3-shots run in gui-smoke took the full 60 s timeout (4 runs, 4 minutes of every gui-smoke).
- The two fixed temp paths of the unit tests (above).
- golden.sh's Markdown math run depends on the Lean math run before it in the same folder (its golden shows the
  `ui.conf` that run leaves): kept in order, the other runs go at once.

## Not parallelised, and why
- The locked tail (bundle launches, mac-menu-check, lights-check, idle-cpu): ~1–2 minutes under the lock.
- The `lakeproj` lane (one `lake build` of the in-repo fixture), the `rok` lane (two Mathlib imports, ~1.5–2.5 min,
  the engine suite's long pole), golden's two math runs, the Mathlib pty tests (one group).
- Within one checkout the builds stay serial (one `lake build` per target set first; the runners skip theirs).
