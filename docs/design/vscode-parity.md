# VS Code parity: the runner, its gates and the side-by-side harness

IDEiL takes VS Code as the reference for how the editor feels: how a resize, a wheel notch, a keystroke,
a launch, a file open or an idle window behave. Twelve metrics, M1 to M12, say what is measured. Two
harnesses measure them the same way on each side: IDEiL's parity runner (`scripts/parity.sh` with the
aggregator and gate `tests/parity/ideil/parity.py`) on hidden IDEiL instances, and the side-by-side
harness (`tests/parity/vscode/`) on a pinned, fenced copy of VS Code. VS Code's figures are the column
IDEiL's are set beside, and some of them are the targets IDEiL's gate checks.

Where it lives: `scripts/parity.sh`, `tests/parity/ideil/parity.py`, `tests/parity/ideil/feel.sh` (the
feel scenarios), `tests/parity/ideil/launch_stamp.py`, `tests/parity/ideil/test_burners.sh`,
`scripts/trace-stats.py` (the frame-trace reader), `scripts/elab-parity.sh` (elaboration against
`lean`), `c/ideil_gui_wheelinj.c` (scroll events through GLFW's input path), and
`tests/parity/vscode/` (`pins.txt`, `fetch.sh`, `isolate.sh`, `run.sh`, `drive.mjs`, `metrics.mjs`,
`hotexit.mjs`, `vscode_guard.py`, `test_drive.mjs`).

## The problem

1. "Feels like VS Code" must become numbers: a figure per behaviour, measured on both apps by the same
   method, on the same machine, files and window size.
2. IDEiL's figures must come from the app's own record of what it drew (its frame trace), not from wall
   clocks outside the app, and VS Code's from VS Code's own traces.
3. A row that gates a change must not flap under machine load; a row whose figure depends on load is
   reported, not gated, until it holds with margin.
4. Driving a copy of VS Code on the same account must leave the user's VS Code, its data and its
   processes untouched, and must not reach the network beyond the two pinned downloads.

## The design

### The metrics

| Metric | What is measured | IDEiL target (gate side) |
|---|---|---|
| M1 | the window's width from 1500 to 600 points: live frames a second and the share one refresh apart; where document column 0 is drawn while the side bar keeps its width; the editor groups' width when the side bar first changes | rate at least three quarters of the display's rate; at least 70 % one refresh apart; column 0 moves 0 points; the side bar changes only once the groups are at 220 points |
| M2 | scrolling: points per notch (40 notches 30 ms apart), per notch in a burst (4 × 5 notches in one frame), per GLFW step of precise deltas; every posted event delivered; offsets monotone; a recorded trackpad trace at 60 Hz against 120 Hz; frames a second while a 120 Hz notch stream scrolls; wheel event to swap | 50 ± 1 points; 50 ± 1; 12.5 ± 0.1 (1.25 points a trackpad point); all; monotone; within 5 %; at least 110 a second at 120 Hz (11/12 of the display's rate); latency reported |
| M3 | keystroke to swap (40 scripted keys 60 ms apart), and input to swap through GLFW's path for input that woke the idle loop (40 taps) | p95 at most 12 ms; medians at most VS Code's |
| M4 | launch: the process's exec to the first frame's swap, three launches | at most VS Code's 800 ms |
| M5 | file open (a 295-line file importing Mathlib): Go to File's Enter to the text drawn; to the end of elaboration (no progress line left), on a first and a later open | text at most VS Code's; elaboration within 10 % of VS Code's |
| M6 | a 500,001-line file: Go to File's Enter to its text; the work of 30 keys at its end; a file of 500,001 declarations: key work at its start, middle and end; far jumps | open within 1 s; key work at most 8 ms at p95 |
| M7 | a cursor move to the goals drawn | at most VS Code's median |
| M8 | memory (resident set summed over the GUI and its workers) with the file checked and the infoview open | at most VS Code's sum |
| M9 | idle CPU: inside an `idle` step on `ok.lean` (GUI process), and with the Lean file checked (GUI and workers) | at most 1 % of a core; the scripted idle within 0.2 points of a script-less one |
| M10 | the goal latency beside 24 default-class busy loops ("burners") against idle; scripted keys' p95 with and without the burners | ratio at most 1.2 in both |
| M11 | elaboration time of large files against `lean` run with the language server's options (`-Dinternal.cmdlineSnapshots=false -DElab.inServer=true`, `scripts/elab-parity.sh --server`), plain `lean` beside it | at most 1.1 × for the large reference files, 1.2 × for others |
| M12 | returning to an elaborated file: Go to File switches between two checked files; whether a progress line (a re-elaboration) shows within 3 s; Enter to the tab drawn | no re-elaboration; at most 1 s |

The target on each row is in `parity.py`'s `row` calls; VS Code's numbers are its `VSCODE` table.

### IDEiL's runner

**One runner on the existing scenarios.** The scenarios that exercise the frame loop (live resize, the
wheel through GLFW's own input, taps through the app's event queue, the idle loop) are defined once in
the feel runner (`tests/parity/ideil/feel.sh`), which `scripts/parity.sh` calls; only what it has no
scenario for (launch, the 500,001-line file, the Lean project, the burners, elaboration) is driven by
`parity.sh` itself, through `scripts/gui-drive.sh` like every other suite, so workspace trust, the
scratch home and the crash-report isolation come from the shared harness. The goal-latency probe of M10
(`ideil-engine --engine supervised --goals`) and `scripts/elab-parity.sh` are called, not copied. Shell
rather than Lean: the runner launches the built app and engine as black boxes from outside, around the
locks. A runner that duplicated the scenarios (two definitions to keep in step), or Lean test code (which
would have to launch the built app as a black box), were the alternatives.

**Parts.** The quick set (the default, no test project) runs M1, M2, M3, M4, M6 and M9. `--rok DIR`
(a copy of a project with the M5 file) adds M5, M7, M8, M9 with the file checked, and M12; `--pfm DIR`
adds M10; `--pnt DIR` adds M11; `--only` selects parts. Rows of parts that did not run are "not run",
never failed. Every measured stretch holds the machine-wide timing lock, and the load average is
recorded before and after each. M10 is refused when the runner runs at a raised nice level (a shell's
background job), since classes would then read unevenly. The burners each end by themselves when the
stretch's longest time has passed or the runner is gone, checked every 100,000 loop turns
(`tests/parity/ideil/test_burners.sh`).

**Latency from the frame trace.** With `IDEIL_GUI_TRACE=1` each frame's step start and swap are in the
trace (`frame-pacing.md`). A scripted step runs at the start of the first frame drawn after the step's
stderr marker line, and an `expect` is satisfied by the frame drawn before its `expect ok` line; so a
scripted latency is the swap of the frame before the `expect ok` line minus the start of the first frame
after the marker. While steps remain the loop draws every refresh, so both ends are exact to a frame.
Input that woke the idle loop is timed exactly from the wake. M4 needs the process's start on the same
clock: `launch_stamp.py` prints `CLOCK_MONOTONIC_RAW` and execs the app in the same process.

**The `idle` step.** A scripted run asks for a frame on every tick while steps remain, so idle CPU
measured during a `wait` would measure drawing at the display's rate. `idle <ms>` waits as `wait` does
and asks for no frame (`IdeilGui.Script.wrap`), so the loop idles as it does without a script; M9's
harness row checks that the scripted idle and a script-less idle agree within 0.2 points of a core.

**A wheel stream at the display's rate.** `c/ideil_gui_wheelinj.c` posts scroll events at GLFW's input
function (`_glfwInputScroll`, the call GLFW's scroll handler ends in) on a grid of absolute times
(fractional milliseconds; 8.333 is 120 Hz), so the wait for the main thread is not added to the next
gap. `wheel-stream` posts 240 notches at 120 Hz, as the VS Code harness posts wheel events at 120 Hz.

**The gate.** Each row has a mode in one table, `MODES` in `parity.py`: a `fail` row fails the gate when
IDEiL misses the target or the probe produced nothing; a `report` row is shown and never fails. A row
becomes `fail` when it has passed with margin in five consecutive runs on the measuring machine; rows
whose figure depends on load (frames a second, input to swap, idle CPU, goal latency) stay reported. The
failing rows are M1's text-x row, the six M2 distance rows (notch, burst, precise, posted, monotone,
trace) and M7's goals row (failing only in a run that opened the project). `--gate` exits 1 when a
failing row fails. `scripts/accept.sh` runs the quick set (`--only feel,launch,big`) with `--gate` after
its lock-free phase, so their load is not in its figures. `parity.sh --selftest` runs the gate on a
synthetic good run and on planted regressions (a notch of 54 points, a dropped event, a precise step of
10, a non-monotone stream, a trackpad trace 11 % short, a missing scenario, a moving text x), each of
which must fail it.

The measurement definitions the metrics leave open are fixed as follows: M10's "keystroke p95 unchanged
by a concurrent build" is the p95 of scripted keys beside 24 burners at most 1.2 × the p95 without them;
M4 is exec to the first swap on a hidden instance, against VS Code's process start to first contentful
paint on a visible window, the nearest app-level ends each side offers; M5's end of elaboration is the
engine reporting no progress line, as VS Code's ends at `$/lean/fileProgress` with nothing left; M6's key
work is the step's start to the frame handed to the backend; M9 in the quick set samples the GUI process
only, and with `--rok` the whole tree, like VS Code's figure.

### The VS Code side-by-side harness

`tests/parity/vscode/` measures VS Code's column on the same Mac, files and window size, with a pinned
copy separate from any VS Code the user has installed.

- **Pins** (`pins.txt`): VS Code 1.145.3 (commit `dcd3ad6e368fbe19d03f37054a40dbaf40d676f4`), the
  darwin-arm64 archive from Microsoft's download host with its SHA-256 and size; the lean4 extension
  0.0.241 from the Open VSX registry with the SHA-256 computed at the first fetch. A pin changes only
  together with its hash.
- **Fetch** (`fetch.sh`): downloads only those two URLs into the scratch folder (`VSCODE_SCRATCH`,
  by default a folder in the system's temporary directory; it must lie outside the account's home,
  read from the account database
  rather than from `HOME`), resumes an interrupted download, refuses a hash mismatch, verifies
  Microsoft's signature on the unpacked archive (`codesign --verify --deep --strict`), then gives the
  copy its own identity: bundle id `local.parityharness.code`, no URL schemes, document types or type
  declarations (Launch Services never offers it as a handler), re-signed ad hoc. The bundle's name stays
  `Code`, since Electron finds its helper apps by that name. The extension is unpacked and indexed into
  the scratch extensions folder from the pinned file; nothing is fetched from a marketplace.
- **Environment** (`isolate.sh`): removes everything that connects a shell to a running VS Code
  (`VSCODE_*`, `ELECTRON_*`, `GIT_ASKPASS`, `TERM_PROGRAM`), so the copy never talks to the user's
  instance.
- **Launch** (`drive.mjs`): a fresh APFS clone of a prepared profile as `--user-data-dir`, the scratch
  `--extensions-dir`, a scratch `HOME` and `CFFIXED_USER_HOME` (`scripts/home-isolate.sh`), the crash
  reporter off, `--use-mock-keychain` (never the login keychain), `--disable-workspace-trust`,
  `--skip-welcome`, telemetry, updates, extension updates, experiments, AI features and the secondary
  side bar off, and the DevTools port on `127.0.0.1` only.
- **The fence.** Every process of the copy runs under a seatbelt profile (`drive.mjs`, `fence()`): no
  preference writes at all, no file writes under the real `~/Library`, `~/.vscode`, `~/.vscode-shared`
  or `/Applications`, no reads of the user's VS Code data or app, and no outbound connection except to
  the loopback interface, so a fetch or an update is refused even when a setting is wrong. The copy runs with
  Chromium's own sandbox off (`--no-sandbox`), the fence in its place.
- **Driving** is the Chrome DevTools protocol only: Playwright's `connectOverCDP` and raw CDP
  (`Input.dispatchKeyEvent`, `Input.dispatchMouseEvent`, `Input.synthesizeScrollGesture`, `Tracing`,
  `Emulation.setFocusEmulationEnabled`, so the page acts focused without taking the user's focus);
  window size by `window.resizeTo`. No OS input, no global event tap, no AppleScript. Sessions run under
  the GUI lock, since the window is visible, and measuring sessions also take the timing lock inside it.
  Only processes the driver started are signalled.
- **VS Code's own traces**: Chromium's `EventLatency` (event creation to the end of the swap,
  `LatchToSwapEnd`, and to presentation feedback), `PipelineReporter` frames, `requestAnimationFrame`
  times in the page, VS Code's performance marks, and the Lean server's message log (`lean4.logging`) for
  elaboration. IDEiL's counterpart of key to swap is its trace's input to swap; presentation has no
  IDEiL counterpart.
- **The guard** (`vscode_guard.py`, a snapshot before and a comparison after every session). It reads
  metadata only (stat, ps, lsof), never a file's contents except the header of a crash report. Because
  the user's VS Code may run beside the harness and write its folders, a changed modification time there
  is listed, not failed. A failure is evidence that the copy did it: any change to the installed app
  bundle; a new or changed path that names the copy (its bundle id, commit, version, or scratch path),
  including one level of the real `~/Library` folders and crash reports whose header names the copy; a
  process of the installed app that disappeared or restarted, or a new one whose parent is not that app;
  a file of the copy's process tree open under the watched roots (sampled every 5 s with `lsof`). The
  comparison waits 15 s for crash reports, which the system writes outside the copy's processes and the
  fence therefore does not cover. After every session Launch Services forgets the copy (`lsregister -u` on
  its path only).
- **Sessions** (`metrics.mjs`, through `run.sh <session>`): `prepare`, `probe`, `launch` (M4), `feel`
  (M1, M2, M3), `large` (M6), `lean` (M5, M7, M8, M9, M10), `load` (M10 alone), `pnt` (M11, M12), and
  observation sessions without measurement: `hotexit` and `quitdialog` (`hotexit.mjs`: what VS Code does
  with unsaved buffers on a kill, a quit and a quit while a dialog is open), `scrollobs` and `smoothobs`
  (scrolling details and smooth scrolling, `scrolling.md`). `run.sh` exits 0 when the session and the
  guard are clean, 1 when the guard found a change or the session failed.
- **Self-tests** (`test_drive.mjs`, without launching VS Code): the fence refuses an outbound connection
  to a non-loopback address and allows a loopback one; the scratch and output folders are refused inside
  the account's home, also through a link; the tree-ending function ends a stand-in session's tree and
  leaves alone a process that runs the same program but was not started by it. `vscode_guard.py
  selftest`: a planted change in a fake home must fail.

## Alternatives considered

- **Wall clocks outside the app** for latency: rejected; both sides read their own traces.
- **A timestamp on the `expect ok` line**: other runners count and match those lines; the frame trace
  already holds both ends.
- **Measuring idle only after the script ends**, or **turning frame requests off for a whole scripted
  run**: the first cannot quit itself or run later steps, the second makes each `expect` wait up to the
  idle timeout.
- **Gating every row at once**: a gate that flaps under load is worse than a reported row.
- **Driving VS Code with OS input** (a global tap, AppleScript): it would act on the user's session and
  cannot be fenced; CDP stays inside the copy.
- **A capture tool for photons**: not used; both sides stop at the app's own swap or presentation.

## Measurements

The full tables are in `docs/measurements/vscode-parity.md`.

**VS Code** (the pinned copy 1.145.3 with the lean4 extension 0.0.241 and Lean 4.35.0, on an Apple M2
Ultra with 24 cores and 64 GB, a 2560 × 1440 display at 1× and 120 Hz, window 1440 × 900 points, Default
Dark Modern, the lean4 infoview open beside the editor, five runs per figure unless stated, November
2026; the machine was shared with other builds, which moves the latency and CPU figures and not the
distances and layout):

- M1: 117.5 frames a second [114.5 to 118.7] and 97.8 % one refresh apart with the caret at column 5;
  0 % stale frames; text x moved 0 points; the side bar kept 300 points until the left editor group
  reached 220 points (window 770 to 780), then shrank to 170.
- M2: 50 pixels per CDP wheel event whatever its `deltaY`; N events in one frame exactly N × 50; a
  synthesized precise gesture of 100 and 400 pixels moved 128 [127 to 129] and 511 [506 to 512]; 120
  frames a second while wheel events arrive at 120 Hz; wheel event to swap 15.8 ms median.
- M3: key to swap 5.3 ms median [4.7 to 6.8], 10.9 ms p95 [10.6 to 15.1].
- M4: process start to first contentful paint 800 ms [794 to 803] on warm launches.
- M5: Enter to the text 38 ms [30 to 78]; to the end of elaboration 7.8 s [7.4 to 16.0], the first open
  16.0 s.
- M6: 113 ms to open the 500,001-line file; key to swap 5.0 ms median, 11.6 ms p95.
- M7: keydown to the infoview showing the changed hypothesis 91 ms [69 to 361].
- M8: 5,158 MB with the Lean file checked (Lean's processes 3,435 MB of it).
- M9: 1.7 % of a core with the Lean file elaborated; 7.1 % with two files and the infoview focused.
- M10 and M11 were measured at load averages of about 80 and are not quiet-machine figures; M12: 0
  re-elaborations in 10 switches.

**IDEiL** (the runner's quick set on hidden instances, November 2026, at a load average of about 5): the
gate passed with its eight failing rows checked and 25 reported. M1 text x 0 points with the caret at
column 5 and 200; M2 a notch 50 points, a burst 50 a notch, a precise step 12.5 points, every event
delivered, monotone, the trackpad trace at 60 Hz 0 % off the 120 Hz one; reported: M2 rate 119.9 frames a
second, M1 live 118.5 and 119.5 frames a second, M3 p95 6.59 ms, M9 idle inside an idle step 0.8 %.

## What is tested and what is proved

Nothing here is proved; the runner and the harness are measuring tools, and their own correctness is
tested.

- `scripts/parity.sh --selftest` (`tests/parity/ideil/parity.py --selftest`): the gate passes a good
  synthetic run and fails each planted regression.
- `tests/parity/ideil/test_burners.sh`: the burners end by themselves and when the runner is gone.
- `LeanTests/ParityHarness.lean`: the `idle` step asks for no frame while it runs and frames are wanted
  again after it; the `progress` probe.
- `tests/parity/vscode/test_drive.mjs` and `vscode_guard.py selftest`: the fence, the folder refusals,
  the tree ending, and a planted change failing the guard.
- `scripts/accept.sh` runs the gate on the quick set.

## Known limits

- **Both sides are measured at the application level.** IDEiL's input enters its own event queue or
  GLFW's input function; VS Code's enters through CDP. The OS input path (the device, the window server,
  `NSEvent`) and the display after presentation are in neither figure.
- **CDP wheel events are notches** in VS Code; precise deltas reach it only through
  `Input.synthesizeScrollGesture`, which carries no momentum phase. A real trackpad trace with momentum
  cannot be replayed on the VS Code side.
- **VS Code's resizes are programmatic** (`window.resizeTo`, one step per call): AppKit's live-resize
  mode and a dragged edge are not exercised there, and the rate is bounded by the step. IDEiL's live
  resize is measured separately (`live-resize.md`).
- **VS Code's window is visible but not frontmost** (focus emulated); IDEiL's instances are hidden. A
  frontmost window may pace differently on either side.
- **The infoview's frame time is not taken on the VS Code side**: M7 and M10 stop at the DOM change in the
  infoview's web view, before its paint.
- **Elaboration's end is the server's word** (`$/lean/fileProgress` with an empty list), not the last
  painted squiggle.
- **Memory is resident set size**: shared pages count once per process.
- **Chromium's sandbox is off** in the copy, the fence in its place; its effect on the figures is
  expected to be small (helper start-up) and is not measured.
- Only the default dark theme was run. M10's goal ratio and M11 need a quiet machine on both sides, and
  the published VS Code figures for them are not quiet-machine figures.
