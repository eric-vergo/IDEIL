# RV-FE1, reviewer AB: Feel 1 (FE1–FE7, FE14, FE15, LG1, FU1)

Reviewed: the main branch at `c838533c`. Runs were made on the built copy `/Users/eric/Github/IDEIL-wt-qa` at
`91db8396`, 34 commits behind `c838533c`. None of the files these runs exercise changed between the two
commits (`c/ideil_spawn.c`, `c/ideil_sys.c`, `c/ideil_term.c`, `Ideil/Rt/IO.lean`, `Ideil/UI/State/Layout.lean`,
`Ideil/UI/Wheel.lean` and the reducer's wheel code were checked). I ran only windowless things: the terminal UI under the
pty harness, `lake env lean` on scratch files under `/tmp/rev-rv-fe1-*`, and `strings` / `nm` on built binaries. Every
run used a scratch HOME (`home-isolate.sh` / `home_isolate.isolate()`, which keep ELAN_HOME), nothing was downloaded, and
no process of mine was left running.

## Verdict

**Sound with changes.** I found no P1. There is one P2 in the C layer: spawned children inherit every descriptor that
is not close-on-exec, which I showed on the running product. The rest are P3: an O(line length) per-event cost
documented as "cheap", a zoom that breaks the editor's normal scroll form, residual isolation gaps and kill-by-pattern
in the VS Code harness, two unsafe habits in the parity test tools, and smaller items. The wheel proofs are about the
functions the app calls. The parity gate cannot pass a missing figure. FE1's trace carries no user text.

## Findings, most serious first

### AB1 (P2): children inherit every descriptor that is not close-on-exec, and the editor holds such descriptors

- **Where:** `c/ideil_spawn.c:52-57` (`ideil_sys_spawn`: file actions only `dup2` 0–2; no `POSIX_SPAWN_CLOEXEC_DEFAULT`,
  no `POSIX_SPAWN_SETSIGDEF` / `SETSIGMASK`). The descriptors that are not close-on-exec:
  - `c/ideil_term.c:84`: the terminal UI's `g_err = dup(STDERR_FILENO)`, kept for the whole session.
  - Windows between creating a descriptor and marking it:
    - `c/ideil_sys.c:69-70`: `pipe()`, then two `fcntl` calls;
    - `c/ideil_net.c:26-30` and `46-53`: `socket()` / `accept()`, then `fcntl`;
    - `c/ideil_pty.c:27-31`: the master is marked after `posix_openpt`, and the slave is opened without `O_CLOEXEC`
      and closed only after `fork`.
  - The GUI's Metal shader-cache descriptors (QA6-118 saw them in the terminal's shell and "in every child").
    QA6-118's fix closes descriptors only on the pty path, not on the `posix_spawn` path.
- **Scenario and evidence (ran):** I ran the terminal UI under the pty harness on a scratch `.lean` file and inspected
  its supervised worker (`ideil-engine-rt`) with `lsof +fg`. The worker holds fd 9 = `/dev/ttys004`, the user's
  terminal. In the TUI, fd 9 has no `CX` (close-on-exec) flag. The TUI's other descriptors (kqueue, the runtime's pipe,
  the worker's pipe ends) are close-on-exec and did not reach the worker. `ps` showed an empty signal mask
  (`BLOCKED 0`), so masks are not a problem today.
- **Consequence for a user:**
  - The race: a child started on another thread during one of the windows keeps another child's pipe end for its whole
    life. If that child is long-lived (the engine worker, a blueprint build session), the other command's reader never
    sees EOF. `Ideil.Rt.IO.run` then waits on its drain task forever: a hang of whatever ran that command (a git or Lake
    query, `pgrep` in `stopTree`). The pty-slave window would keep a terminal tab alive after its shell exits.
  - Every grandchild, including a trusted project's lakefile and `#eval` code, receives IDEiL's open files and the
    user's terminal. The site server's socket is exposed only in its window.
- **Direction:**
  - In `ideil_sys_spawn`, call `posix_spawnattr_setflags(&at, POSIX_SPAWN_CLOEXEC_DEFAULT)`. The `dup2` targets 0–2
    stay open; use `posix_spawn_file_actions_addinherit_np` where a stream is inherited as itself. This one flag closes
    the whole class, the Apple framework descriptors included.
  - Add `POSIX_SPAWN_SETSIGDEF` / `SETSIGMASK` as the pty child already does.
  - Use `fcntl(STDERR_FILENO, F_DUPFD_CLOEXEC, 0)` for `g_err`.
  - Add a pty-suite check that the worker holds only 0–2 and its own descriptors.
- **Package:** FE7 (it moved the spawn into `c/ideil_spawn.c` and gave it its attributes; the flaw is older).

### AB2 (P3): the "cheap" clamp is not cheap, and the horizontal wheel recomputes the widest line on every event

- **Where:** `Ideil/UI/State/Layout.lean`:
  - `497-509` `maxScrollCol` (a `while` loop over a `List Char` of each line on screen, in new pure code);
  - `511-522` `scrollColAllowed`, whose docstring says "each line is read only up to that point, so a very long line
    costs no more than a short one", but `l.toList.drop (sc - 1)` builds the whole line's list first;
  - callers: `527-534` `clampScroll`, from `resize` (also every live-resize frame) and from `State/Engine.lean:185`
    (every engine update with build output); `Ideil/UI/Reduce.lean:703-704` `hscrollBy`, on every horizontal wheel or
    Shift-wheel event.
- **Scenario and evidence (ran, IR interpreter, `lake env lean`):** a state scrolled 5 columns sideways whose first line
  is long.

  | Line length | `maxScrollCol` (and one horizontal wheel step) | `scrollColAllowed 5` |
  |---|---|---|
  | 2,000 characters | 2 ms | 1 ms |
  | 200,000 characters | 124 ms | 2 ms |
  | 2,000,000 characters | about 1.2 s | 45 ms |

  Both grow linearly with the line's length, so the docstring's contract is false.
- **Context (ran, terminal UI under the pty harness):** CPU for 40 events on a 300,000- and a 1,500,000-character line
  was 550 / 2,600 ms for wheel-left events and 980 / 4,130 ms for Left keys. The editor's own frame path already scales
  with the line's length (this predates the track), so in the terminal these functions add a constant factor. I did not
  measure their share in the GUI.
- **Consequence:** horizontal scrolling, live resizes and build output on a file with a very long line (a generated
  file, JSON, minified JS) cost time proportional to the line, per event.
- **Direction:**
  - Read each line through a string iterator from the scroll column, for at most `room + 1` columns.
  - Compute the maximum from the line's end backwards, or cap it as VS Code's `stopRenderingLineAfter` (10,000) does.
  - Write the loop as `for` or recursion (STYLE "Pure code").
  - Correct the docstring.
- **Packages:** FE4 (`maxScrollCol`, `scrollColAllowed`), FE5 (`hscrollBy` per event).

### AB3 (P3): a zoom-out leaves the editor's part-row scroll larger than a row

- **Where:** `Ideil/UI/State/Layout.lean:527-542`: `clampScroll` / `resize` keep `scrollSub` (hundredths of a point)
  while the row height changes. `IdeilGui/Loop.lean:685-704`: zoom becomes `fontChanged` plus `resize`, and nothing
  rescales the part-row.
- **Scenario and evidence (ran, `lake env lean`):** a pixel-chrome state scrolled 107 pt (line 5, `scrollSub` 1700 at a
  1800 row). Then the cell is shrunk to 1300 (zoom out) and the reducer's `.resize` runs. Result: `scrollSub` 1700,
  `rowHund` 1300, so the normal form `scrollSub < rowHund` is false. `scrollByPt_normal` proves that normal form only
  for scrolling.
- **Consequence:** after zooming out with the view part-way into a row, the first line is drawn entirely above the view
  (the tile's `dy` exceeds a row). The view jumps until the next scroll normalises it. VS Code's window zoom keeps the
  same top line.
- **Direction:** on a row-height change, scale the part-row by new/old row height, or at least normalise
  (`scrollPos` / `rowHund`) in `clampScroll`. Add a ResizeScroll check after a zoom.
- **Package:** FE4 (the resize rule "after a zoom").

### AB4 (P3): the VS Code harness ends processes by a command-path pattern, against its own contract

- **Where:** `tests/parity/vscode/drive.mjs:227-228` (`quit`): `psTable().filter(p =>
  p.comm.startsWith(dirname(dirname(o.exe))))`, then SIGKILL to each match. The header (`drive.mjs:14`) says "only
  processes this script started are signalled (its own process group)".
- **Evidence (read):** after the process-group kill, every process whose command starts with
  `<scratch>/app/VSCode-<ver>.app/Contents` is killed, whoever started it. That includes another session's copy or a
  copy opened by hand from the same scratch folder.
- **Consequence:** narrow (the scratch copy's path only; the installed VS Code cannot match), but it breaks the rule
  that processes are never ended by name pattern.
- **Direction:** keep the pids of the tree this session started (`tree(s.pid)` sampled during the session) and signal
  only those.
- **Package:** FE3.

### AB5 (P3): VS Code harness isolation: preferences are fenced at the source; crash reports, recent items and the network are not

- **Where:** `drive.mjs:139-147` (`fence`), `drive.mjs:102-108` (`checkHome`), `run.sh` (`VSCODE_SCRATCH`, `--out`),
  `vscode_guard.py` (`compare`).
- **Evidence (read):**
  1. What is closed at the source: the earlier breach was cfprefsd writing the copy's defaults domain to the real
     `~/Library/Preferences`, and `(deny user-preference-write)` refuses that. Writes by the copy itself under
     `~/Library`, `~/.vscode*` and `/Applications` are also denied.
  2. What is not prevented: other daemons that write to the account's real home on the copy's behalf. ReportCrash
     writes `.ips` reports and updates the shared `CrashReporter/Code_*.plist`; the guard fails the session afterwards,
     but the files are written. Recent-items changes (`com.apple.sharedfilelist`) are only listed as notes; the FE3
     status records one during a post-fix session.
  3. The profile is `(allow default)` with no network rule, so only settings and flags keep the copy and the lean4
     extension offline.
  4. `fence()` and the guard take the real home from `IDEIL_REAL_HOME` (the only check: it starts with `/Users/`).
     `VSCODE_SCRATCH` and `--out` are taken as given, so a scratch folder or output under the home is not refused. The
     first scratch folder was `~/ideil-scratch`.
- **Consequence:** low today (every session since the fix was clean), but "nothing reaches the owner's home" is
  enforced only for preferences and the copy's own writes, and "nothing is downloaded" not at all.
- **Direction:**
  - Add `(deny network-outbound)` with an allow rule for loopback.
  - Run the copy under a task-level EXC_CRASH handler that swallows crashes: the inverse of FE7's reset;
    `tests/pty/test_spawn_attrs.py`'s `CrashCatcher` shows how.
  - Take the real home from the account database (`os.userInfo().homedir`, `pwd.getpwuid`), not the environment.
  - Refuse a `VSCODE_SCRATCH` or `--out` under it.
- **Package:** FE3.

### AB6 (P3): `qa2_cpu.sh` can signal a process it did not start

- **Where:** `docs/qa/round7/tools/qa2_cpu.sh:30` and `:36`.
- **Evidence (read):**
  - When the token-matched pid is *not* running the measured binary (`live = 0`), the failure branch still runs
    `kill "$p"`.
  - The final `kill "$p"` runs `settle + secs` seconds after the only liveness check.
  - A launch that exited early leaves a pid that another process may have taken.
- **Consequence:** SIGTERM to an unrelated process of the owner, after a pid is reused (unlikely, but a busy machine
  recycles pids).
- **Direction:** kill only when `live = 1`, and re-check the command just before the final kill. Better, have
  `qa2_run.sh` end its own child.
- **Package:** FE2 (the token fix `dc1123a9`).

### AB7 (P3): the M10 load processes have no deadline of their own

- **Where:** `scripts/parity.sh:252`: 24 × `/bin/sh -c 'while :; do :; done' &`, stopped only by the EXIT trap.
- **Evidence (read):** a hard kill of the runner (SIGKILL by an outer timeout, a crashed shell) skips the trap and
  leaves 24 processes spinning at 100 % until the next reboot.
- **Direction:** give each one a deadline (an end time checked in the loop, or `timeout`), or start them in a process
  group that the runner's own exit takes down.
- **Package:** FE2.

### AB8 (P3, suspect): a parked worker's return to active waits on a thread that runs at the parked priority

- **Where:** `Ideil/Rt/Qos.lean:133-140` (`keepWorkerClass`: the 100 ms loop on a dedicated thread) and
  `c/ideil_qos.c:54-70` (`threads` sets every thread but the main one, including the loop's own).
- **Evidence (read):** SIGUSR2 only sets a flag. The level changes when the loop thread wakes, and while parked that
  thread is itself at utility's priority (20). The decision file says the signal "reaches the worker at once"; the
  priority does not change at once.
- **Consequence:** next to sustained default-class load, the newly active file's elaboration and goals may run at 20
  for longer than `periodMs`.
- **Settling run:** SpawnClass's unpark check under 24 default-class burners, timing `setParked false` until `ps -M`
  shows a thread ≥ 33.
- **Direction:** leave the applying thread out of the parked level, for example by skipping `mach_thread_self()` in the
  sweep.
- **Package:** FE7.

### AB9 (P3): `spawn` leaks descriptors when a later pipe fails

- **Where:** `Ideil/Rt/IO.lean:535-557`.
- **Evidence (read):** `/dev/null` and the earlier streams' pipes are opened in the loop at lines 540-549, outside the
  `try`. Only a failure of `sysSpawn` closes them, so an EMFILE on the second or third `pipe` leaks up to three
  descriptors per attempt.
- **Consequence:** under descriptor exhaustion every retry makes it worse.
- **Direction:** wrap the whole set-up in one `try … catch` that closes `toClose` and `parent`.
- **Package:** FE7 (spawn's attributes; the error path is older).

### AB10 (P3): M3 is measured differently on the two sides

- **Where:** `tests/parity/ideil/parity.py` `m3` (scenario `taps-long`: 40 mouse taps 400 ms apart, each waking the idle
  loop); `docs/qa/round8/parity/VSCODE.md` M3 (40 keys 60 ms apart, EventLatency key → swap); `docs/PLAN-7.md` M3
  ("key → swap").
- **Evidence (read):**
  - IDEiL's figure is a click woken from idle, while VS Code's and the plan's are keystrokes in a busy renderer.
  - The row is report-only, but the round's summary compares the two medians.
  - A regression on the key path would not show in M3.
- **Direction:** add a keystroke scenario (the injection already has keys; `type` exists) for M3, and keep taps as a
  second row.
- **Packages:** FE2 / FE3.

### AB11 (P3): the failing M1 text-x gate can pass on one sampled frame

- **Where:** `tests/parity/ideil/parity.py:212-215`.
- **Evidence (read):** `xs` keeps only the track samples whose side bar width equals the *first* sample's. If the side
  bar changes width early (the regression its report-only sibling row is about), one sample is left and
  `max - min = 0`, so the row passes. The track has one sample per 100 pt of width.
- **Direction:** require at least N samples (or the whole span above the editor's minimum), or fail text x when the
  side bar row misses.
- **Package:** FE2.

### AB12 (P3): a NaN scroll delta is undefined behaviour in C

- **Where:** `c/ideil_gui_mbtn.c:78`, `hund`.
- **Evidence (read):** for NaN, `v < 0` and `a > 655.35` are both false, so `(uint32_t)(NaN * 100 + 0.5)` runs, which is
  undefined. arm64 gives 0 and the event is dropped. Huge and infinite deltas are clamped to 655.35 steps. The raylib
  path in `ideil_gui_input.c` is safe because `fminf` drops NaN.
- **Direction:** `if (!(a <= 655.35)) return a != a ? 0 : 65535u;`.
- **Package:** FE5.

## Claims of the status files

**Confirmed by running:**
- **FE5 / FE2:** the product binary carries no wheel injection: `strings ideil-gui-product` finds no `inject wheel` or
  `IDEIL_GUI_INJECT` (the test build has 5), and `_ideil_gui_wheel_inject_start` is the inert stand-in.
- **FE7:** children start with an empty signal mask (`ps` on the worker). They do inherit descriptors that are not
  close-on-exec (AB1).
- **FE4:** the resize keeps and clamps `scrollCol` / `scrollLine` (pure runs).
- **FE4:** the "cheap" clamp's cost claim is false (AB2).
- **FE4:** zoom breaks the normal scroll form (AB3).

**Confirmed by reading:**
- **FE1:** the trace goes to stderr only, as positions and counts (caret line and column, scroll, event counts, wheel
  sizes), never text or keys. No variable points it at a path. When off it costs one `initialize`d Bool test, plus one
  `getenv` per drawn frame in `presentTraced`.
- **FE5 / FU1:** every wheel consumer goes through `State.wheelRows` → `WheelState.take`. The classifier takes each OS
  event once, in `update`, and `updateCore`'s retry does not take it again. The other group is scrolled on the swapped
  state with its own `Surface.editor g`. Option ×5 in the terminal, Shift-wheel sideways, and huge deltas clamped.
- **Proofs (`proofs/IdeilProofs/UI/Wheel.lean`):** `wheelRun` runs the product's own `WheelState.accept` /
  `WheelState.take` / `Wheel.advance` in the reducer's order. The hypotheses (one surface and one row height over the
  run) are stated as limits, and the remainder is reset on a surface change by design. A non-vacuity `#guard` is
  present. No stale copy of the function, unlike the theme case.
- **FE6:**
  - The event poll is the first call of each step.
  - `tickPlan` is pure and its table is tested.
  - The cross-thread wake (FX13) only posts an `NSEvent` and touches no loop state.
  - The pace grid restarts after a frame that ends more than one interval late (no catch-up spiral).
  - The rate is clamped to 24–480 Hz with a 60 Hz fallback, and asked again every 0.5 s of drawing.
  - The uptime clock does not jump across sleep.
- **FE2 gate:** a missing figure fails a failing row, rows of parts that did not run are "not run", every threshold is
  compared the right way round, and the self-test plants regressions. The injection hook is in `ideil_gui_hooks_a`
  only, and `product-check.sh` derives the hook names from the sources.
- **FE3:**
  - The copy runs under `sandbox-exec` (preferences, `~/Library`, `~/.vscode*` and `/Applications` fenced).
  - `checkHome` requires `/tmp/ideil-home.*`.
  - The user-data and extensions folders are in the scratch folder.
  - Updates and telemetry are off by settings and flags, and Electron's crash reporter is off.
  - The VS Code-linked environment is stripped (`isolate.sh`).
  - Its residual gaps are AB4 and AB5.
- **FE14:** five activity items plus the gear fit at the 420 pt minimum window. The Welcome mark is dropped when it
  would push rows off the page.
- **LG1:** `--check` compares pixels after an `iconutil` round-trip, and runs as the `icon-sync` stage.
- **FE15 (where it meets the loop):** `drainJobs` swaps `streamed` atomically, and batches come before the job's own
  answer.

**Could not confirm:**
- FE7's M10 ratios (taken at load 61–117; the quiet-machine run is already recorded as owed).
- FE6's pacing figures on a visible window, and FE2's and FE3's measured tables (these need GUI or VS Code launches).
- That `(deny user-preference-write)` stops cfprefsd: I relied on the status file's `find` after the fact.
- LG1's `--check` result (not run).

## Not covered

- FE3's `metrics.mjs` (M5–M12 on the VS Code side) and `hotexit.mjs` in depth.
- `trace-stats.py` beyond its wheel and resize sections.
- FE15 beyond its streamed batches.
- `c/ideil_gui_live.m` and `ideil_gui_inject*.m`.
- `mac-icon.py`'s drawing code.
- The GUI's own descriptor table (it needs a GUI run; the evidence for AB1 is from the terminal UI).
- `Supervised.lean` beyond spawn and park.
- DocsButton and R6A1bLogo test details.

## Third party

None.
