# WP4-B6 decisions: the scratchpad

Package B6 (`docs/PLAN-4.md`, "B6 scratchpad"), branch `wt-b6`. Deviations from and refinements of the
plan, each with its reason.

1. **The engine answers its own refusals as diagnostics.** `Engine.evalScratch` returns an error
   diagnostic at 0:0 (`Engine.scratchError`) for "file still elaborating, try again"
   (`scratchNotReadyMsg`), for a run that did not finish (`scratchTimeoutMsg`) and for an exception,
   instead of a separate status. One return type keeps the field checklist to one `Req`/`Resp`
   pair, `ideil-engine --scratch` prints the same line the UI shows, and the UI renders every answer
   the same way (an `✗` row). The engine first waits up to one goal timeout for the current version
   to finish (the plan's "when the command state is not ready" otherwise fires on every run right
   after an edit), then answers the not-ready message.
2. **Runaway `#eval`: a budget of two goal timeouts, then the row; the task keeps running.** The
   command runs in a dedicated task inside the engine process (the worker when supervised);
   `waitTimeout` bounds the wait at `2 × goalTimeoutMs` (10 s in the editor) and answers
   `scratchTimeoutMsg` ("… Ctrl-R restarts the engine"). Interpreted code cannot be cancelled
   (docs/decisions/WP-08-eval-guard.md), so the task spins until the engine restarts: Ctrl-R passes
   through the scratchpad (see 4), and the supervised watchdog's stuck rule (`stuckDecide`) applies
   only after an `update`, so Ctrl-R is the documented way out, as the plan says. The supervised
   `call` waits `queryTimeout + 2 × goal` so the worker's own answer arrives first; a dead worker
   gives a "no answer" row.
   **Superseded for the supervised engine by F-2 (QA7-202, `docs/decisions/WP4-F2-fixes.md`):** the
   worker that ran a timed-out evaluation is replaced at once (`respawn`), the row says so
   (`scratchTimeoutRestartedMsg`), and a "no answer" also restarts it. Embedded: unchanged.
   **F-3 (QA7-311, `docs/decisions/WP4-F3-fixes.md`):** a memory cap too — the worker's RSS is
   sampled every 500 ms during a scratch evaluation and the worker is replaced when it grew by
   more than `IDEIL_SCRATCH_RSS_MB` (8192; `off`) over its RSS at the start
   (`scratchRssRestartedMsg`).
   **F-V (QA7-502, `docs/decisions/WP4-FV-fixes.md`):** embedded in the app: code-running scratch
   commands are refused up front (`embeddedEvalRefusedMsg`); the 2 × goal budget now only bounds
   `#check` / `#print` / `#reduce`.
3. **The answer is matched by the scratchpad's pending id, not `navReq?`.** `RunNav.handleAnswer`'s
   other arms drop an answer whose id is not the latest request's; the scratchpad keeps
   `ScratchState.pending? = (id, cmd)` and `ScratchState.answer` matches that, so a mouse-rest hover
   or an outline request made while `#eval` runs cannot lose the result. Enter while a run is
   pending supersedes it (a `✗ superseded` row; the old answer is then dropped by its id) rather
   than blocking, so a request lost by the single `navReq?` slot can never wedge the panel.
4. **Pass-through set = the terminal's plus every Ctrl chord the input does not use.** The plan says
   "same pass-through set as the terminal"; the terminal swallows every other key (the shell wants
   them). The scratch input only needs editing keys, so Ctrl-R (restart, the runaway remedy), Ctrl-S,
   Ctrl-B, the function keys (F1 palette, F9 infoview, …) keep working while it has the focus;
   Ctrl-L clears the rows (not redraw), Ctrl-A/E/U/W edit, Ctrl-V / Cmd-V and a bracketed paste go
   into the input as one line.
5. **`Command.scratchFill t` (hidden) is the history pick's accept**, like C1's `setLanguage`: the quick
   pick's rows are `PickAction.command (.scratchFill cmd)`, so `quickPickAccept`'s existing
   `.command` arm fills the input with no new `PickAction`. `scratchRun/Clear/History` are palette
   commands too (the button row's targets) but `noMru`, so the panel's buttons do not flood the
   recently used list.
6. **History: read lazily by a job, written after every run.** `~/.config/ideil/scratch` is read by
   `AppJob.loadScratchHistory` the first time the tab opens (not at launch: most sessions never open
   it) and written by `AppJob.saveScratchHistory` after each Enter (tiny, synchronous, so a quit
   right after a run loses nothing). `ScratchState.mergeHistory` puts the file's entries before this
   session's. One command per line, oldest first, duplicates dropped (the newer wins), 200 kept;
   `IDEIL_SCRATCH_HISTORY=path|off`, `Ideil.Project.ScratchFile.disabled` in the test mains. W2's
   session file was not used (the plan's alternative): the history is global, not per project.
7. **Menu placement.** `Scratchpad` sits in the Blueprint menu's last group (after a separator), as
   B-common says, since the `Lean` menu is M3's; B5 inserts `Work Queue` and `Sorry Tracker` before
   it. `U3Menus` pins the bar list only; `B1Blueprint`'s Blueprint-menu title list was updated.
8. **Tab cycling.** The Scratchpad tab follows Audit in the panel's Left/Right order and is skipped
   until it was opened once (`PanelState.scratchUsed`), as Search and Audit are; its label shows from
   then on. The scratch tab has no list: `listPos` is `none`, so `panelKey`'s list keys do not apply
   and `scratchKey` (hooked before them in `dispatchKey`) owns the keys.
9. **Output rows.** `›` before the command, `✓` before an info message (the value, a `#check`
   signature), `✗` before an error, `!`-less plain rows for a warning and for the following lines of
   a multi-line message (indented by the mark's width); `(no output)` when the commands logged
   nothing; `evaluating…` while pending. A click on any row of a result runs the nearest `›` row above
   it again (single click only; a double click's second press just focuses).
10. **`EngineMain --scratch` prints `L:C severity: message`** (1-based start position, newlines as
    `⏎`), not the `L:C-L:C` range `--diags` prints: the plan pins `L:C severity: message`.
