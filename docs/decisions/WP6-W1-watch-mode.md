# WP6-W1: watch mode — one scripted GUI suite on the owner's display, by his toggle

## Problem
Since X3 (`docs/decisions/WP6-X3-parallel-tests.md`) every scripted GUI run is a background instance: never
active, its windows transparent and parked off-screen, many at once. The owner likes that, and asked for one
addition: "can you also add the option to have a single testing script run in the traditional environment so I
can watch it? It's a good way for me to casually monitor things and make sure nothing goes off the rails. By
default it should be turned off, and I'll request it to be toggled".

## The toggle (`scripts/watch.sh`)
```
bash scripts/watch.sh on [--suite gui-smoke|gui-regress|golden|docs-shots|t1b]   # default gui-smoke
bash scripts/watch.sh off
bash scripts/watch.sh status
```
- **State**: one small file, `<git common dir>/ideil-watch` (`git rev-parse --git-common-dir`: here
  `/Users/eric/Github/IDEIL/.git/ideil-watch`). Shared by every worktree of the repository, kept across reboots,
  outside every tracked tree, outside `~/.config/ideil` and `~/Library` (the acceptance home guard watches those),
  not in `/tmp`. Lines: `state=on|off`, `suite=`, `since=`, and the last 20 `run=` lines (time, worktree, suite,
  result, seconds). **No file: off.** `off` keeps the file (state off) so the history stays.
- **Override for one run**: `IDEIL_WATCH=on|off` wins over the file (`IDEIL_WATCH_SUITE=<name>` picks the suite
  for that run). `accept.sh` sets `IDEIL_WATCH=off` for its own retry of a failed check.
- **The owner's**: agents never turn it on or off; they honour it (`docs/PLAN-6.md` operating rules). Tests use a
  scratch directory instead (`IDEIL_WATCH_DIR=<dir>`: the state file and the slot both there).

## Which suite, which runner
| `--suite` | watched in | what is shown |
|---|---|---|
| `gui-smoke` (default) | `scripts/gui-smoke.sh` | all its flows (the 45 tour flows and the 16 t1b flows), one after the other |
| `t1b` | `scripts/gui-smoke.sh` | only the `t1b_*` flows; the other flows run hidden in parallel at the same time |
| `gui-regress` | `scripts/gui-regress.sh` | its 7 checks (golden included) one after the other (`idle_cpu` is a locked check anyway) |
| `golden` | `scripts/gui-regress.sh` | only the `golden` flow, its runs one after the other; the other checks hidden in parallel |
| `docs-shots` | `scripts/docs-shots.sh` (by hand, under the caller's lock) | every docs script, dark and light |

`accept.sh` runs gui-smoke and gui-regress in its phase 2, so with the toggle on, an agent's acceptance shows the
chosen suite. A suite reused from a stamp (`PASS (reused …)`) does not run, so it is not shown either. `--serial`
and `--foreground` runs are never watched (they are the old ways).

## Only one watched run at a time, machine-wide
The watch slot is the directory `/tmp/ideil-watch.slot` with an owner file (pid, its start time, worktree,
suite, start). The claim does not wait: the first runner to reach its watched suite (`mkdir`) runs it watched;
every other runner that reaches its watched suite meanwhile runs it hidden as usual and prints
`watch: watch slot busy (<worktree> <suite>, pid …, since …): <suite> runs hidden` (its `accept.sh` row starts
`(watch slot busy: hidden)`). Nobody waits for the watch. A holder that died, or whose pid was reused, is taken
over by the next claimant. The slot is in `/tmp` (it only needs to live as long as its holder) so it is
machine-wide, not per repository.

## What a watched flow is
`scripts/watch.sh drive <suite> -- <par.py command>` replaces the suite's `par.py` call: it splits the job file
into the selected jobs and the rest; the rest goes to `par.py` unchanged, in the background, at the same moment;
the selected jobs run one at a time, each:

1. **The GUI lock, per flow, taken without waiting** (`scripts/gui-lock.sh run --wait 0`), and only when nobody
   else wants it: `lock_busy` says no when the lock is held, or when another runner's top-level
   `gui-lock.sh run` for the same lock is waiting (found with `ps`; one with `IDEIL_GUI_LOCK_TOKEN` in its
   environment is a nested run inside a holder; the mathlib lock, `IDEIL_GUI_LOCK_DIR=/tmp/ideil-mathlib.lock`,
   is another lock). Then that flow **runs hidden instead** (`watch: <flow> runs hidden (GUI lock held: …)`), so
   a waiting real-input check gets the lock within its 5 s poll, and the watched run never waits for anyone. The
   lock is released after every flow (the lock is held only while a window is on screen: a visible window could
   be in front of another runner's real-input target).
2. **The instance**: `IDEIL_GUI_WATCH=1` makes the launchers (`gui-drive.sh`, `golden.sh`, `v3-shots.sh`) start
   the app with `IDEIL_GUI_BACKGROUND=watch` instead of `1`. `c/ideil_gui_bg.m` keeps every part of the background
   instance — activation methods do nothing, activation policy Accessory (no Dock tile, no menu bar), the private
   pasteboard, App Nap held off — except the parking: it hands each window to `c/ideil_gui_watch.m`, which leaves
   it where AppKit puts it (the suite's usual size and place: centred, never full screen), makes it
   **click-through** (`ignoresMouseEvents`, as the parked window is) and **raises it once** with
   `orderFrontRegardless` (in front of other windows without the app becoming active).
3. **The caption**: `IDEIL_WATCH_CAPTION="watch: <suite> · <flow> · <n>/<total> · <worktree>"`. The window title
   is not shown in the unified title bar (`c/ideil_gui_titlebar.m`: `titleVisibility = NSWindowTitleHidden`), so
   the caption is a one-line, click-through, non-activating panel (11 pt white on 88 % black) attached as a child
   window just below the window's bottom-left corner, or over the right end of its status bar when the screen
   has no room below. It is a separate window: in-app shots (the GL frame) and `screencapture -l <window>` of the
   editor window do not contain it.
4. **The pace**: `IDEIL_WATCH_PACE_MS` (default 400; 0 = none). The launcher runs a copy of the step script
   (`scripts/watch.sh pace`, written outside the work folder so the file tree is unchanged) with
   `wait <pace>` after every `shot` and `expect` step and before `quit`; twice the pace between flows. Only idle
   time: no step is changed, removed or reordered. A shot and an expect are points where the script has already
   waited for its state, so the added wait cannot change what an earlier step did or what a later one sees,
   except through time itself (a debounce, a tooltip delay); none of the suites' checks depends on that within
   0.4 s (measured: below). Hidden runs never get it.

Output: the flow's log and its `summary.tsv` line are as par.py writes them (the merge keeps the job file's order),
a `[k/n] <flow> ok 12.3 s (watched)` progress line, `<title>: <flow> ok … (watched)` result lines, and
`watch: <suite> watched: PASS (n flows) in … s`, which is also recorded in the state file's history.

## Safety (the owner uses the machine meanwhile)
- **No focus taken, ever**: the app never becomes active, so the owner's keystrokes keep going to his app; a
  watched window is "frontmost" only in the window order. Stronger than asked ("activate once per flow at most"):
  the scripted flows need no activation — X3 showed every one of them passes as a never-active background
  instance — so not activating also keeps the run closest to the hidden one. Measured with `lsappinfo front`
  during the watched runs (status file): the owner's app was the front application in every sample.
- **His pointer**: the window is click-through; a click lands on whatever is behind it; the real pointer's
  enter / move events do not reach the app (no hover from his mouse in a shot or golden).
- **When he brings another app to the front**: `drive` notes the front application when the suite starts; if
  another one is in front at the start of a later flow, it prints `watch: <app> came to the front (was <app>):
  the watched windows stay where they open, unraised`, and from then on the windows are opened without the raise
  (`IDEIL_WATCH_NORAISE=1`): visible where AppKit puts them, normally behind his app, never brought forward
  again. Since nothing is activated, no flow needs to pause or fall back to hidden for activation.
- **Guards kept**: the pinned-pid / in-window rules of `mac-drive.sh` (a watched window is a real on-screen
  window, which is why the lock is held while it is up), no event tap, no `osascript` to Finder or System Events
  (the driver only reads `lsappinfo` and `ps`), `HOME` redirected (the suites source `home-isolate.sh` as before),
  the private pasteboard (the watched instance is a background instance in this respect: a scripted copy never
  reaches his clipboard; checked: below).

## Results and reporting
A watched flow's status is its exit status, exactly as in par.py. The suites' own retry runs a failed flow once
more **hidden** (the retry is not under `drive`) and names it `retried hidden: <flow> (failed while watched, log
…; passed hidden)`. `accept.sh` rows: `(watched) gui-smoke: PASS …`, `(watched, then retried hidden) …` after its
own whole-check retry (which runs with `IDEIL_WATCH=off`), `(watch slot busy: hidden) …`.

## With the toggle off nothing changes
The only new step in a normal run is one `bash scripts/watch.sh want <runner>` per suite (prints nothing, ~20 ms).
The launchers' new line only acts under `IDEIL_GUI_WATCH=1`. Same jobs, same commands, same output lines (the
retry messages keep their text when not watched). Evidence: `docs/status/WP6-W1.md` (plan diff against main,
timings).

## Product side (test-only)
`c/ideil_gui_watch.m` (55 lines, new) and four changed lines in `c/ideil_gui_bg.m`, both inert unless
`IDEIL_GUI_BACKGROUND=watch`; one `c_objects` row and one archive entry in `lakefile.lean`. No Lean code changed.

## Time cost
See the status file: a watched gui-smoke takes the serial time of its flows plus the pace (measured there), against
about 70 s hidden; inside `accept.sh`, phase 2 waits for it.
