# WP3-F2: fix pass for QA pass 2 (QA6-201..222)

The bugs are in `docs/qa/BUGS.md` ("Round 3: QA pass 2"); the found-by pass is
`docs/qa/round4/PASS-2.md`. Tests: `LeanTests/QuickOpenChromeRegressions.lean` (run by `ideil-gui-test`),
`LeanTests/Engine.lean` (`watchdogTests`, `dependentSorryTests`, run by `ideil-engine-test`),
`tests/engine/watchdog.sh` (sourced by `tests/engine/run.sh`, also runnable alone), the
overflow check in `tests/engine/run.sh`, `tests/pty/test_crash.py`
(`test_supervised_deleted_runaway_eval_respawns`, the overflow message),
`tests/pty/test_mathlib.py` (`TestMathlibWatchdog`, needs `IDEIL_MATHLIB_DIR`),
`tests/gui/idle_cpu.sh` (in `scripts/gui-regress.sh`). Checked by hand with real input
(`scripts/mac-drive.sh`) on `ideil-gui`, and with the pty harness on an APFS copy of
Rokicki-s-Constant.

## Supervised watchdog (QA6-201, QA6-202, QA6-208)

The old rule (idle and above `IDEIL_WORKER_MAX_RSS_MB`, default 4096) killed every worker whose
steady state after `import Mathlib` is above the cap (5.5 GB for the Comparator files), and it
counted the worker idle while it exported for the checker (no `busy` then). New rule
(`Supervised.Watch*`, pure, `watchDecide`):

- **Baseline**: the worker's RSS at the first poll where it has a document, reports itself idle
  and has no request in flight; per worker (a respawn measures again; with
  `IDEIL_WORKER_RESPAWN_ON_HEADER=0` an import change in the same worker resets it). Because the
  on-open check starts as soon as the document is idle, the baseline is in practice the RSS after
  that check (CharacterSums: 5062 MB after a 2878 MB elaboration); so the export's growth never
  counts against the worker.
- **Trigger**: idle, no request in flight, and `rss > limit`, where `limit = min(baseline +
  IDEIL_WORKER_GROWTH_MB, IDEIL_WORKER_MAX_RSS_MB)` — except that a hard cap the baseline already
  exceeds only allows the growth (`baseline + growth`), so a cap below what a fresh worker needs
  never loops. `IDEIL_WORKER_GROWTH_MB` defaults to 2048, `IDEIL_WORKER_MAX_RSS_MB` to 60 % of
  `sysctl -n hw.memsize` (14 745 MB here).
- **Never** while a request is pending (`goalsAt`, `verify`, `kernelCheck`, audit, code
  actions: everything awaited through `call`; re-checked under `mutLock` before the kill), never
  within `IDEIL_WORKER_GRACE_MS` (5000) of a spawn, at most one RSS respawn per
  `IDEIL_WORKER_RESPAWN_GAP_MS` (60000). Note `worker restarted at N MB (baseline M MB)`.
- **Lost answers re-run**: a `verify` / `kernelCheck` that gets no answer from a supervised
  worker (it was replaced: watchdog, header respawn, crash) no longer shows
  `check: n/a (supervised)`: the bridge sets `checkLost`/`routeLost`, and the next quiet poll
  runs it again on the new worker (at most twice per document, then `n/a`).
- **Stuck worker (QA6-208)**: the same poll reads `ps -o rss=,time=`. When the worker reports
  the current version idle, no request is pending, it used ≥ 80 % of a core over each of the last
  two polls, and an `update` went out ≥ `IDEIL_WORKER_STUCK_MS` (5000) ago, the previous
  elaboration did not stop (an interpreted loop never checks for cancellation): respawn, note
  `worker restarted (previous elaboration did not stop)`. Measured from the worker's CPU time
  rather than from the elaboration snapshots, so it stays in the supervisor and also covers
  anything else that keeps an idle worker spinning. With the 3 s poll it fires 5.5–7.5 s after
  the edit.
- Tests: `IDEIL_WORKER_RSS_FAKE=<file>` replaces the measured RSS by the number in the file
  (`tests/engine/watchdog.sh`: no respawn at 1400 MB over a 500 MB baseline with growth 1000,
  one at 1600 MB, none at 9000 MB inside the gap); `ideil-engine --watch N FILE [--then FILE2]`
  prints the worker pid, CPU and note every 250 ms.
- Checked: Rokicki `CharacterSums.lean` (one worker, `check: con-leche ✓ 57135`),
  `Comparator/Challenge.lean` (one worker at 5.7 GB, check `declined` as expected),
  `Defs.lean` with `IDEIL_WORKER_MAX_RSS_MB=1500` (one worker, `check ✓`),
  `Check/Heavy.lean` with the 1500 MB cap (pid stable over 20 s, pty test).

## GUI idle (QA6-207)

`IdeilGui.Loop.present` presented every frame (render + diff + `EndDrawing` at 60 fps). It now
does what the terminal does: a frame only when `needFrame`, a missing previous frame, or
`Backend.frameWanted` (the stub and a running `IDEIL_GUI_SCRIPT`, a pending shot, a stale
geometry file, pending fallback glyphs). Otherwise `Backend.idle ms` waits on the main thread for
a Cocoa event *without dequeuing it* (`c/ideil_gui_idle.m`, `nextEventMatchingMask:…dequeue:NO`):
when one arrives the next tick is a full frame whose `EndDrawing`/`PollInputEvents` takes it,
so raylib's pressed/released edges and key queues see it exactly as before (a `glfwWaitEvents`
variant would let the next `PollInputEvents` clear the queues and lose clicks). The wait is
100 ms (the engine poll period), 16 ms for 500 ms after a drawn frame (terminal output, engine
answers). Idle CPU on `ok.lean`: 22 % before, 0.7 % after (`tests/gui/idle_cpu.sh`); the
65-character real-input burst (`tests/gui/mac_qa6_a04_a08.sh`) still arrives whole.

## Terminal drag (QA6-205)

Not a routing bug: QA's drag started at column 25, which at 140 columns is in the blank strip
left of the terminal body (the panel starts right of the file tree; under the tree the rows
belong to no region), so the press did nothing. The same drag from column 28 selected and
copied. `termMouse` now treats a left press in that strip on a body row as a press on the row's
first column. Real input: `copy-me-45` copied by the QA repro.

## Alt-` dead key (QA6-206)

Kept Alt-` (the documented toggle) and undid the composition in Lean
(`Keys.undoDeadGrave`, applied in `Loop.readInput`, state in `Shell.deadGraveAt`): each Alt-`
toggles "dead key pending" (an even count composes a backtick itself, which F-1 drops); the first
character while pending is fixed: a grave-composed vowel (`àèìòù…`) becomes the plain one, a
backtick (`` `c`` from a consonant, or alone from F9/Enter) is dropped. A backtick typed on
purpose right after an odd number of Alt-` is dropped as well (documented). Not undone: AppKit
swallows the non-text key that flushes the dead key (F9 right after Alt-` does not toggle the
infoview; pressing it again does). Real input: `echo hi` → `hi`, `clear` typed clean.

## Panel and quick open (QA6-203, QA6-204)

- `Layout.computeBase` cut a too-tall panel to nothing when the tab bar took the last editor
  row; it now cuts the panel to the room left (tab bar + 3 editor rows) and hides it only below
  2 rows. `⤢` with 2 and 10 tabs fills the window, `⤢` again restores.
- Quick open ranks files with `Fuzzy.pathScore` when the query has a `/`: the query's
  directories match the label's leading segments one by one (fuzzy inside), the last part the
  rest. The breadcrumb folder segment opened the quick pick without the workspace scan (and with
  no file list at all); it now goes through `openQuickOpen` like Ctrl-P.

## P3s

- 209 not reproduced: `‖` pauses from the editor focus in the stub (column found in the rendered
  title) and with real input on this build; test kept.
- 210 `×` on the tab the close prompt asks about closes it (`mouseEvent` in `confirmClose`); the
  prompt says `Cmd-W or × again closes`.
- 211 marks on the `sel` line (`UIDeclStatuses.atLine`).
- 212 `EngineBridge.demoteDependentSorry`: when the file has an errored declaration, a `sorry`
  status that only comes from `sorryAx` in the axioms (no `declaration uses 'sorry'` in the
  declaration) is shown `ok`. Without an error in the file, a transitive `sorryAx` stays `?`.
- 213 `View.statusText.fitStatus`: an overlong bar drops the ` (pid N) rss=NM` tail, then whole
  items from the right; never a label cut mid-way.
- 214 not reproduced on this build (`𝓝` and `⤢` draw from STIX Two Math / the fallback list);
  the idle loop now draws the frame that loads pending fallback glyphs (`ideil_gui_dyn_pending`),
  which the idle change would otherwise have delayed until the next input.
- 215 Lean's `deep recursion was detected` / `Stack overflow` report in the worker's stderr gives
  `worker exited: stack overflow (exit code 134)`; an engine error clears `(updating…)`.
- 216, 217 messages name the engine in use and the shell's keys.
- 218 OUTLINE says `(symbols unavailable)` on read-only tabs and under the external engine (or
  none); no `[ Restart File ]` on read-only tabs (`InfoviewState.restart`).
- 219 an error whose first rows are all cut (`»`) shows its lens on its first uncut row.
- 220 the selected infoview row has the selection background (spans keep their fg); a
  reverse-video theme reverses the default colours instead of each span's.
- 221 the infoview yields width (down to 20) to keep the editor 30 columns. Deviation: the
  brief said 40; 30 keeps the existing behaviour of a dragged-wide infoview at 80 columns
  (`drag info border` test, infoview 50) while fixing the 50-column case (editor 30 instead of 18).
- 222 the breadcrumb symbol pick fills the cached symbols and selects the current one; the
  engine's answer keeps the selection when the list is unchanged.
