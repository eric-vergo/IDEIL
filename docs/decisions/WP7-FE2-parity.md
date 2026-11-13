# WP7-FE2: the IDEiL parity runner and its gates

`docs/PLAN-7.md` §3.1 FE2: IDEiL's side of the Feel metrics M1–M12, measured the way FE3 measured VS Code
(`docs/qa/round8/parity/VSCODE.md`), as one runner (`scripts/parity.sh`), one aggregator with the gate
(`tests/parity/ideil/parity.py`) and an `accept.sh` row. Status and evidence: `docs/status/WP7-FE2.md`,
`docs/qa/round8/parity/ideil/`.

## 1. One runner on the existing harness, not a second one

**Choice.** The scenarios that FE1, FE5 and FE6 already drive (`docs/qa/round8/feel-baseline/run.sh`: live
resize, wheel through GLFW's own input, taps through the app's event queue, the idle loop) are extended there
(`wheel-stream`, `taps-long`, `idle-step`, `idle-wait`, `idle-none`) and called by `scripts/parity.sh`; only what
the feel runner has no scenario for (launch, the 500,001-line file, the Lean project, the burners, elaboration) is
driven by `parity.sh` itself, through `scripts/gui-drive.sh` like every other suite, so workspace trust, the scratch
home and crash-pad isolation come from the harness. FE7's goal probe and EN5's `elab-parity.sh` are called, not
copied. Alternatives: a self-contained runner duplicating the scenarios (two definitions of each scenario to keep
in step), or Lean test code (it would have to launch the built app as a black box, which is what the shell
harness is for).

## 2. Latency from the frame trace, not from wall clocks outside the app

Decision 29: gates read the app's own traces. Script steps enter at a step's start, and an `expect` is satisfied
by the last frame drawn, so with `IDEIL_GUI_TRACE=1` a scripted latency is the swap (`ftc.s`) of the frame before
the `expect ok` line minus the start (`ft.t0`) of the first frame after the step's marker line. While steps remain
the loop draws every refresh, so both ends are exact to one frame. No timestamp was added to the `expect ok` line
(other runners count and match those lines). M4 needs the process start on the same clock: a stamp shim
(`launch_stamp.py`, GUI_DRIVE_BIN) prints `CLOCK_MONOTONIC_RAW` and execs the app in the same process.

## 3. The `idle` step (QA10-FE201)

A scripted run asks for a frame on every tick while steps remain (`Script.wrap`'s `frameWanted`), so an idle
measurement inside a `wait` measures drawing at the display's rate. `idle <ms>` waits like `wait` and asks for
nothing; the loop then idles exactly as without a script. Alternatives: measuring only after the script ends (the
run then cannot quit itself, and later steps are impossible), or a flag that turns `frameWanted` off for the whole
run (a script's `expect` steps would then wait up to the idle timeout per check).

## 4. A wheel stream at the display's rate (M2's frames per second)

FE6 left M2's ≥ 110 frames a second unmeasurable: the injection hook slept a fixed time after each delivery, and
a delivery waits for the main thread, so events came 16.5–18 ms apart. `c/ideil_gui_wheelinj.c` now posts on a
grid of absolute times (fractional milliseconds; `8.333` is 120 Hz), so the wait for the main thread is not added
to the next gap. No new Objective-C; the scenario `wheel-stream` posts 240 notches at 120 Hz, as FE3 posted CDP
wheel events at 120 Hz to VS Code.

## 5. Which rows fail the gate

A metric is switched from report-only to failing only when the package that owns it has landed **and** it passed
with margin in five consecutive runs on this machine (the brief: a gate that flaps under load is worse than a
report-only row). The switch is one table, `MODES` in `parity.py`. The outcome of the five runs is in the status
file; rows whose figure depends on the load (frames per second, input to swap, idle CPU, goal latency) stay
report-only while other agents load the machine, and are listed for the end-of-round batch on a quiet machine.
M1 stays report-only until FE9 (point-first layout) lands. M12 is measured in the Rokicki session (EN6 landed while
this package ran and left no committed probe): four Go to File switches between two checked files, a progress line
within 3 s counting as a re-elaboration; report-only until it has five runs.

Outcome of the five runs (`docs/qa/round8/parity/ideil/series.txt`, load 8–18): the M2 distance rows (50 points a
notch single and in one frame, 12.5 per precise step, every event delivered, monotone) held in all five and are
failing rows. M2's frames per second (70–120), M3's p95 (6.6–27 ms) and M9 moved with the load and stay
report-only; M10 could not be read (both phases oversubscribed). FE9 switches M1 by setting its rows in `MODES`.

## 6. M11 against `lean` with the language server's options

Decision 55: the elaboration target is `lean` run as the server runs it (`-Dinternal.cmdlineSnapshots=false
-DElab.inServer=true`). `scripts/elab-parity.sh --server` adds those runs, interleaved, and reports
`ratio-server`; plain `lean` stays as the second column. `--gate` with `--server` compares against the server
runs.

## Defaults taken, pending the owner's review

These are measurement definitions the plan leaves open; none changes what a user sees.

1. **M10 "keystroke p95 unchanged by a concurrent build"** is read as: the p95 of scripted keys (step start to
   swap) beside 24 burners at most 1.2 × the p95 without them (the same tolerance as the goal ratio).
2. **M4** is the app's exec to its first frame's swap on a hidden instance; VS Code's figure is process start to
   first contentful paint on a visible window. The two are the nearest app-level ends each side offers.
3. **M5's "first diagnostics"** is the end of elaboration (the engine reports no progress line), as VS Code's
   figure ends at `$/lean/fileProgress` with nothing left; it is reached through Go to File, as VS Code's through
   Quick Open.
4. **M6's "keystroke work ≤ 8 ms"** is the step's start to the frame handed to the backend (`ft.tl − ft.t0`) for
   scripted keys at the end of the 500,001-line file.
5. **M2's precise target** is 12.5 points per GLFW step (1.25 points a trackpad point, owner decision 48); VS Code
   scrolls 1.28.
6. **M9** in the quick set samples the GUI process only (ok.lean, the worker excluded, as FE1's `idle`); with
   `--rok` the whole tree (GUI, workers, Lake) like VS Code's figure.
7. The `parity` row runs after the lock-free phase of `accept.sh` and before the locked tail, its quick set only
   (no `/tmp` project: those do not survive a reboot); `--no-mac` leaves it out.
