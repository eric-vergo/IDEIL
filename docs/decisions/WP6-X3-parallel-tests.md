# WP6-X3: the acceptance suites run in parallel; the GUI lock only for real input

## Problem
Round 6 was bound by its own tests: ~45–60 minutes of suites per package, and every GUI suite serialised across
all agents by `/tmp/ideil-gui.lock` (introduced when two agents' app windows fought for focus and keys). On
2026-11-11 the lock directory stayed taken from 19:02 to 19:53 (another package's gui-smoke, gui-regress and
mac-smoke back to back) while two other runners polled for it; this package's own tail later waited 858 s and more
behind such old-style holders.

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
on-screen windows) can never hit it. Measured with read-only watchers during parallel runs (`CGWindowListCopyWindowInfo` every ~100 ms over
13 335 samples, 202 background pids): no sample in which a running background instance had a window on a screen;
every background window was at x ≈ -21000, y ≈ 21400 with alpha 0 (on-screen windows seen under the same pids
belonged to later processes that reused the pid: never at the same moment). Frontmost: a first watcher used
`NSWorkspace.frontmostApplication` from JXA, which is not updated in a process without a run loop (it reported VS
Code throughout, also while the real front was a test app) — that evidence is void. Redone with `lsappinfo front`
(polled every 0.1 s): one background run, VS Code frontmost 76 of 76 samples; under the lock, a bundled IDEiL opened
with `open -n` and made frontmost, then three background runs started next to it: the test app stayed frontmost in
351 of 351 samples and all three runs passed.

**Interference found and fixed.** In the three-worktree run, two `mac-menu-check.sh` runs failed (`frontmost: FAIL`,
`REFUSED: pid … is not the frontmost application`): the check took "the newest ideil-gui" (`mac-drive.sh pid`) as
the app it had opened, and the newest was another worktree's background instance (its windows were the parked
ones). The guards worked (nothing was posted to the wrong process). Now `mac-menu-check.sh` pins the pid of a new
process of its own bundle's executable, and `mac-drive.sh`'s default pid skips any process whose environment has
`IDEIL_GUI_BACKGROUND=1` (`ps -E`). Every other real-input check starts its app itself and pins `$!`.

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
| `/tmp/ideil-c4-saveall` (`LeanTests/SplitEditor.lean`) and `/tmp/ideil-fv-embedded-guard.lean` (`LeanTests/Engine.lean`) | per-run names (two concurrent `ideil-gui-test` / `ideil-engine-test` processes failed each other: `FAIL: Save All writes both groups' tabs (C4)`, `uncaught exception: no such file …`) — also true of two agents' `qa.sh` before X3 |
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

## Machine-wide slots
The first accept.sh run let seven suites start eight workers each: 98 % CPU (36 % user, 62 % system), and the timing
checks failed (`50k first frame`, `R6M2 … keystroke frame under 9 ms`, `vt feeds 2 MB … under 1 s`, the O1 scanner,
QA7-311, v7_split's double click). Now every leaf job (a GUI flow, a pty shard, an engine lane, a qa stage) first takes
one of `IDEIL_TEST_SLOTS` slots (default cores / 2 = 12 here): an exclusive `flock` on `/tmp/ideil-test-slots/slot-<k>`
held by the runner process, shared by every runner of every worktree, released by the kernel if a runner dies.
Coordinators (accept.sh's suites, qa.sh's pty stage, the locked tail) take none, so nothing can deadlock. With slots
the same run averaged 80 % busy and phase 2 took 321 s while other agents also ran; alone on the merged tree 196 s.

## Retries (reported, never silent)
Three levels, each only for a failure under parallel load and each named in the output: a pty test failing in its
shard runs once more alone after the shards (`pty: retried alone: <id> …`); an engine lane or a GUI flow likewise
(`engine: retried alone: <lane> …`, `gui-smoke: retried alone: <flow> …`); accept.sh reruns a whole check that failed
while the others ran, once, after phase 2 (`retried alone (failed while the others ran: <first log>)` in its row).
A check passes only when that run passes; a real breakage fails twice (the four deliberate breakages below).
qa.sh retries its `unit` stage alone the same way (`unit=ok(retried)`).

## Timing-sensitive checks
- `50k first frame < 150 ms` and the other `ideil-test` timings: `qa.sh` reruns a failed `unit` stage once alone
  (`unit=ok(retried)`); F-2 (`wt-f2`) moves those checks to CPU time, which makes the retry moot.
- pty: the paste (< 4 s), resize (< 3 s) and stuck-worker (< 12 s) limits are unchanged; a failure under load is
  retried alone and reported (above).
- engine: the watchdog lane's respawn timings, the header-cycle RSS check (RSS is not load-sensitive): a failed lane
  is retried alone and reported (seen once: `watchdog stuck rule: 1 pids, 0 notes`, the spinning worker got about
  50 % of a core over 3 s, below the rule's 80 %; passed alone).
- `test_crash.CrashTest.test_supervised_deleted_runaway_eval_respawns` (the overseer's report: 14.5 s of its 15 s
  alone). Its time is the watchdog's: `IDEIL_WORKER_RSS_POLL_MS` (default 3000 ms) polls, and
  `Supervised.stuckDecide` replaces the worker only after two hot idle polls in a row (CPU ≥ 80 % of a core over the
  poll) and `IDEIL_WORKER_STUCK_MS` (5000 ms) after the update; the first idle poll only takes the reference, so it is
  three polls (9–12 s, plus the update's own elaboration) before the restart, against a 15 s wait and a 12 s assert.
  The test now runs the same rule at a 1 s poll and a 3 s stuck time (the existing env knobs) and derives its limits
  from them (max(stuck, 3 polls) + one poll + 8 s = 12 s for the note, + 4 s for the assert): 4.5–4.7 s alone, 3.6–4.8 s
  with six copies at once. What it guards (the stuck worker is replaced, by the rule, the CPU goes idle) is unchanged.
  Finding (product, not changed): under a saturated machine the spinning thread may get less than 80 % of a core
  and the rule then never fires (the engine lane above); a user on a loaded machine would see the runaway worker kept.
- `v6_pages` step 41 (the Source Control tooltip, F-2: once in six foreground gui-smoke runs): 0 failures in 12
  background runs (6 at once) and in every gui-smoke of this package. The tooltip waits 1.5 s of rest
  (`PxTargets.tooltipDelay`); a key, a press, or a new pointer position restarts it (`IdeilGui/Loop.lean`: the
  backend's `pointerLeft` / `pointerPt`), and a visible foreground window receives the real pointer's enter / leave /
  move events. Likely the same cause as the old way's golden failure below; not established (no failing trace).
- The external engine outside any project: `lean` resolves elan's default channel `leanprover/lean4:stable` over
  the network on every start (measured 14 s on the phone hotspot; `lean --version` in `/tmp`). Eight shards doing it
  at once timed out the 20 s idle waits of every `ExternalEngineUI` test and some scenarios (even alone 5 of them
  failed). The workers now set `ELAN_TOOLCHAIN` to the repository's `lean-toolchain` (the toolchain elan resolves to
  today, the one IDEiL is built with): the same `lean`, no lookup; external tests 27 s → 2.5 s each. Projects are not
  affected (IDEiL runs a project's toolchain by its path, `Ideil.Project.binDir`; scenario 95 on the 4.34.1 project
  passes). A first try put the pin in a per-worker temp root instead: the longer `/tmp/ip<pid>/…` paths pushed
  `| Markdown` off the 80-column status bar (scenario 79), so it was dropped.

## Test binaries, fixtures and the pty suite run from several worktrees at once
Searched every `/tmp` literal, port and helper of `LeanTests/` (59 `/tmp` literals: names given to in-memory
`openDoc`s and path-parsing checks, except the two fixed files below), `tests/pty` and the fixture scripts:
- written at a fixed path: `/tmp/ideil-c4-saveall` (C4Split) and `/tmp/ideil-fv-embedded-guard.lean` (Engine) →
  per-run names. Proof before the fix: two concurrent `ideil-gui-test` gave `FAIL: Save All writes both groups'
  tabs (C4)`, three concurrent `ideil-engine-test` gave `uncaught exception: no such file …`; after: 3 × 3 binaries at
  once all pass (below). `withDirAt` (a fixed-path helper) has no users; every other test dir comes from
  `createTempDir` or a `monoNanos`-named directory.
- a fixed port: `B7Ready` starts a server on `Serve.preferredPort "tests/fixtures/web-site"` — the same relative
  root, so the same port, in every checkout; its probe-then-start could race another checkout's test (the port taken
  in between). The check now also accepts "taken by someone else now".
- the pty harness: per-test `mkdtemp`, shots named per test inside the checkout; `ELAN_TOOLCHAIN` pinned (above) in
  the harness itself now, so the serial run gets it too.
- qa.sh's parallel stages write a test binary's stdout to `<stage>.log` and its stderr to `<stage>.stderr.log`
  (merged, a worker's stderr line could split a `PASS:` line).
- `test_crash.py` failed a different test on loaded runs (the respawn test, `test_sighup_restores_tty_and_recovers`,
  `test_runaway_eval_stopped_by_restart`). Root causes: the respawn test's watchdog interval (above); `check_signal`
  slept 0.3 s for the recovery text to be handed over (now: one more key, wait for its effect on screen, so that
  tick has passed); the runaway-eval test's 20 s for the guard's `lean` to start (elan's network lookup, now pinned).
  And the file runs as a serial post-pass after the pty shards (one process, 34 s alone), so its aborting fixtures,
  signals and worker timings never compete with the other shards.

## Bugs found on the way (fixed here)
- `scripts/v3-shots.sh`'s watchdog kept the caller's `$(…)` open for its whole `sleep` (as gui-drive.sh's did before
  WP5-T1b): every v3-shots run in gui-smoke took the full 60 s timeout (4 runs, 4 minutes of every gui-smoke).
- The two fixed temp paths of the unit tests (above).
- golden.sh's Markdown math run depends on the Lean math run before it in the same folder (its golden shows the
  `ui.conf` that run leaves): kept in order, the other runs go at once.

## Equivalence (old run vs new run, on the same code)
Old = main `0ba0aff` in a detached worktree (`IDEIL-wt-x3-base`), the serial scripts, foreground windows under the
lock. New = this branch, parallel, background instances.

| suite | old | new | same? |
|---|---|---|---|
| pty | `Ran 225 tests`, `OK`, 225 × ok (IDEIL_MATHLIB_DIR set) | `Ran 225 tests`, `OK`, 225 × ok | identical per test (225 of 225 outcome lines compared) |
| engine | `engine tests: 301 passed, 0 failed` | `engine tests: 301 passed, 0 failed` (and the same SKIP lines) | yes |
| gui-smoke | PASS (53 checks incl. t1b); 179 shots | PASS; the same 179 shot names; t1b expect counts web 36, noper 20, fresh 30, infoview 28, chrome 54, search 11, outline 10 + 10, v5 10 (every new run); the old run's per-flow result lines were lost with its log (a shared scratch directory was reused by another agent) | 28 shots byte-identical; 170 of 176 differ only in rows where two new runs also differ from each other (the random temp folder names in the title, tree and status bar); the other 6 show async state at an unasserted shot (engine still busy vs done, a build spinner frame, a toast) — the same run-to-run variance, not the mode |
| gui-regress probes | qa6_a12 1300 → 2; infoview ink 6953 → 0; v2: 1000 962 896 96 0 920 822 60 | identical numbers | yes |
| golden (9 images) | **2 FAIL** (v3_4_palette 1600 px, v3_5_tab_menu 1832 px: the split button's hover pill; the visible foreground window gets the real pointer's events) | 0 / N px, all 9, in every run (5 runs) | the new run is the deterministic one |

Deliberate breakage, one per suite (in a copy, reverted): an `expect` of `a3_find_mouse.txt` → `gui-smoke: FAIL
(a3_find: …; log …/logs/a3_find.log)` (retried alone, still failing), exit 1, every other flow ok; `GOLDEN_ENV=IDEIL_UI_TEXT=stb`
→ `gui-regress: FAIL (golden; log …)`, all 9 goldens 11–30 ‰; an `expect` of scenario 02 → `FAIL: test_02_undo_redo`
with both logs, `FAILED (failures=1, skipped=4)`, exit 1; a line added to `axiom.diags.expected` → `FAIL axiom.diags
[embedded|supervised|external]`, `(lane fx:axiom: log …)`, `engine tests: 297 passed, 3 failed`, exit 1.

## Measured (M2 Ultra, 24 cores, 64 GB; other agents' suites were running at the same time throughout)
| suite | old (serial) | new, alone | CPU |
|---|---|---|---|
| `qa.sh` (incl. pty, docs) | 676 s (pty 520 s) | 273 s (first trial) | old 0.9 cores avg |
| pty | 520 s | 119–129 s | |
| `tests/engine/run.sh` | 338 s | 120–145 s | old 0.9 cores, new 4.5 |
| `gui-smoke.sh` | 741 s | 68 s | old 0.5 cores, new ~3 |
| `gui-regress.sh` | 206 s (+ the lock) | 70 s (golden is the long pole) | |
| full acceptance | ≈ 45–60 min + queueing (sum of the above + bundle, menu-check, mac-smoke with its second gui-smoke and bundle test) | `accept.sh`: phase 2 196 s alone; locked tail 2.5–3.5 min; whole run ≈ 7–9 min without waiting for the lock | phase 2 alone ~65 % busy |
| three worktrees' `accept.sh` at once | — | phase 2 812–818 s each (back to back would be 3 × 196 = 588 s); the whole runs 1084 / 1200 / 1449 s including 151 / 251 / 508 s waiting for the lock | ~80 % busy (36 % user, 44 % system) |

## Recommended settings
`IDEIL_TEST_SLOTS` is machine-wide (default 12 = cores / 2), so it is one number whatever the number of agents: the
slots divide the machine between them (1 agent: all 12; 3 agents: ~4 each; 6 agents: ~2 each). `IDEIL_TEST_JOBS`
(workers per suite, default 8) can stay at 8 for 1, 3 and 6 agents: a suite only runs as many jobs as it holds slots.
Under contention three agents took 1.4× the back-to-back time (system CPU 44 %): `IDEIL_TEST_SLOTS=8` may give more
throughput then; not measured.

## Not parallelised (and why)
The locked tail (activation, AX, LaunchServices launches, the visible window's idle CPU); within a suite: golden's
two math runs (the second shows the first's `ui.conf`), the `lakeproj` and `rok` engine lanes (one build / two
Mathlib imports each), the Mathlib pty tests (one group: one Mathlib process per run), `test_crash.py` (serial
post-pass); per checkout the builds (one `lake build` of every target first, the runners skip theirs).
