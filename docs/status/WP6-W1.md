# WP6-W1 status: watch mode (round 6)

Branch `wt-w1` (worktree `/Users/eric/Github/IDEIL-wt-w1`), cut from main `7c1e432a`. Decision:
`docs/decisions/WP6-W1-watch-mode.md`. Docs: `docs/QA-GUI.md` "Watch mode", `docs/PLAN-6.md` operating rules
("Watch toggle"), `docs/FEATURES.md` rows (`IDEIL_GUI_BACKGROUND=watch`, `IDEIL_WATCH_CAPTION`,
`IDEIL_WATCH_NORAISE`), `docs/PURITY.md` rows (`scripts/watch.sh`, `c/ideil_gui_watch.m`, accept.sh's
`watchnote`), `manual/Manual/NonLean.lean` regenerated.

## What changed
| piece | where |
|---|---|
| the toggle, the slot, the driver, the pace, the history, the self-test | `scripts/watch.sh` (new) |
| suites honour it: gui-smoke (`gui-smoke`, `t1b`), gui-regress (`gui-regress`, `golden`), docs-shots | `scripts/gui-smoke.sh`, `scripts/gui-regress.sh`, `scripts/docs-shots.sh` |
| launchers start a watched instance and a paced script under `IDEIL_GUI_WATCH=1` | `scripts/gui-drive.sh`, `tests/gui/golden.sh` (watched: its runs one at a time), `scripts/v3-shots.sh` |
| `(watched)` in the table; accept's own retry hidden (`IDEIL_WATCH=off`) | `scripts/accept.sh` |
| **product side, test-only**: `IDEIL_GUI_BACKGROUND=watch` (shown, click-through, raised once, never active, private pasteboard, caption panel) | `c/ideil_gui_watch.m` (new, 55 lines), `c/ideil_gui_bg.m` (+8 lines), `lakefile.lean` (one row, one archive entry) |
| t1b `tmpfiles`: only files of processes that are gone are leftovers | `tests/gui/t1b.sh` (failed twice next to R's accept: live instances of other runs share `$TMPDIR`) |

## How the owner uses it
`bash scripts/watch.sh on` (or `on --suite t1b|golden|gui-regress|docs-shots`), `off`, `status`. State:
`/Users/eric/Github/IDEIL/.git/ideil-watch`; no file = off. Every test here used a scratch `IDEIL_WATCH_DIR`;
the real toggle was never created.

## Tests
- `bash scripts/watch.sh selftest`: **PASS** (33 cases: no file = off, on / suites / bad suite, env override both
  ways and `IDEIL_WATCH_SUITE`, two concurrent claimants → exactly one, busy refused, foreign release ignored, dead
  holder taken over, pacing and pace 0, the driver (watched env, merged summary in job order, exit status, the
  history line), the GUI lock held → flows hidden and said, the slot held → whole suite through par.py and
  `watch slot busy`, the owner bringing another app to the front → later flows unraised and said, status lists runs).
- Hook probe under the lock: window on screen, caption below it, `lsappinfo front` = the owner's app in 10 of 10
  samples. `IDEIL_WATCH_NORAISE=1`: the window opens behind the owner's front window (window order `0:Messages
  1:ideil-gui …`), front unchanged.
- Pasteboard: a watched run typed, selected all, copied (`expect clipboard ~ w1pasteboardprobe` passed); the
  system pasteboard's `changeCount` was 1 before and after.

## Watched gui-smoke (scratch toggle on, default suite) vs hidden
`bash scripts/gui-smoke.sh <out>` in this worktree, R's acceptance running at the same time
(`docs/qa/round7/w1/gui-smoke-watched.log`; frames `docs/qa/round7/w1/watch-gui-smoke-*.png`: window-only
captures, `screencapture -l`, no other app's pixels):

| | hidden | watched |
|---|---|---|
| result | `gui-smoke: PASS`, 61 jobs | `gui-smoke: PASS`; `watch: gui-smoke watched: PASS (61 flows), 30 hidden (GUI lock) in 652 s` |
| wall | 73 s | 657 s (31 flows shown: 385 s; 30 flows hidden one at a time while R's locked tail, its mathlib-check and a launch check wanted the lock: 213 s; pauses) |
| shot names | 180 | the same 180, same order |
| t1b expect counts | web 36, lean 10, gesture 15, source 13, noper 22, fresh 31, infoview 28, chrome 54, search 11, outline 10 + 10, v5 10, interrupt 13, badtc 3, loop guard 3, termkeys 5 | identical |
| retries | none | none |
| front application (`lsappinfo`, 44 samples every 15 s) | — | the owner's app (Messages) whenever our window was up; `IDEiL` / `ideil-gui` only while R's locked tail had the lock and our flows ran hidden |

A fully watched gui-smoke (nobody else wanting the lock) takes about 11 minutes: the flows' serial time
(≈ 600 s) plus 0.8 s between flows; inside `accept.sh`, phase 2 then waits for it (≈ 5 min longer than usual).

## Watched gui-regress (scratch toggle `--suite gui-regress`) vs hidden
| | hidden (`--no-idle`) | watched |
|---|---|---|
| result | PASS, 52 s | PASS, 124 s; `watch: gui-regress watched: PASS (7 flows), 1 hidden (GUI lock)` (v2_dark2026 yielded to R's "launch check of the installed app") |
| goldens | 9 × 0 px | **9 × 0 px** (golden flow shown, its four runs one at a time; also 9 × 0 px in the earlier `--suite golden` run, 74 s) |
| probes | qa6_a12, infoview 6953 → 0, v2 shares | identical except `v2_dark2026: status-band = 896` vs `897` — that flow ran hidden in both runs: run-to-run variance of the status bar band (X3 recorded 896) |

Log `docs/qa/round7/w1/gui-regress-watched.log`, frame `watch-gui-regress-01-golden.png`.

## Concurrent runners and the lock (seen in the runs above)
- R's `accept.sh` locked tail took the lock in the middle of the watched gui-smoke: flows 32–44 printed
  `watch: <flow> runs hidden (GUI lock held: … IDEIL-wt-r: accept.sh locked tail …)` and went on hidden; nobody
  waited. A real GUI-lock waiter (R's launch check) was seen and yielded to in the gui-regress run.
- Found and fixed: macOS does not show another process's environment (`ps -E` prints only the command), so the
  first version took R's mathlib-check (`gui-lock.sh` on `/tmp/ideil-mathlib.lock`) for a GUI-lock waiter and ran
  flows 18–25 hidden for nothing; the waiter test now skips that caller by its arguments. Also: another runner's
  IDEiL test app in front is never taken for the owner's choice of app.

## Toggle off: same plan, same output (main `7c1e432a` vs this branch)
`bash scripts/accept.sh --force` in a detached worktree of main (`../IDEIL-wt-w1-base`, 11:09) and here (`656f48ea`,
11:29), the toggle absent, R's and another package's runs going on throughout. Executed plan
(`docs/qa/round7/w1/plan-diff.txt`, the job files with the checkout path and run stamp normalised): **identical** —
accept's phase-2 jobs (7), its locked tail (4), gui-smoke's jobs (61), gui-regress's jobs (7). Tables:
`docs/qa/round7/w1/accept-base.txt`, `accept-w1.txt`.

| check | main s | branch s | branch result |
|---|---|---|---|
| build | 86 | 3 | PASS |
| qa | 395 | 147 | PASS (main: FAIL — `doc-check`: `IdeilGui/Main.lean` not built in the cloned `.lake`; the same here in a first run, gone after `lake build IdeilGui.Main`; not this package) |
| pty | 185 | 142 | PASS (241 tests) |
| engine | 393 | 182 | PASS (309 / 0) |
| docs-bundle | 392 | 79 | PASS (a first run failed docs-coverage: the two new variables were not in the Environment chapter; fixed) |
| gui-smoke | 386 | 217 | PASS |
| gui-regress | 65 | 53 | PASS (goldens) |
| mac-free | 183 | 67 | PASS |
| bundle-test / menu-check / mac-locked / idle-cpu | 33 / 14 / 16 / 51 | 33 / 12 / 14 / 51 | PASS (menu-check and mac-locked passed on accept's retry: `REFUSED: pid … is not the frontmost application` — the owner's / an installed app in front; main: menu-check FAIL twice the same way) |
| crashdump | PASS | PASS | 0 new dumps |
| home-guard | **FAIL** | **FAIL** | both runs, the same cause, not a test run: `/Applications/IDEiL.app` (bundle id `io.github.eric-vergo.ideil`, pid 35012 started 11:12:54 by launchd, not by this package; R's installation / the owner) wrote the real `~/.config/ideil/{commands,config,projects,recent,sessions}`, its `~/Library/Preferences/io.github.eric-vergo.ideil.plist` and WebKit data. This package's instances all ran under a scratch `HOME`. Not touched, reported. |

The times are not a speed comparison (main ran under heavier load); the point is the same jobs and no added step
of note: one `watch.sh want` per GUI suite.

## Watched accept (`--only gui-smoke`, scratch toggle on)
`docs/qa/round7/w1/accept-watched.txt`:
```
| gui-smoke    | PASS   |     720 |     0 | (watched) gui-smoke: PASS (shots in the log)
| crashdump    | PASS   |       5 |     0 | crashdump-check: OK: 0 new crash dumps from this checkout
| home-guard   | FAIL   |       1 |     0 | home-guard: FAIL (2 changes … Library/WebKit/io.github.eric-vergo.ideil/…)   (the installed app, as above)
```
`watch: gui-smoke watched: PASS (61 flows), 14 hidden (GUI lock) in 716 s` (14 flows yielded to another package's
real-input run under the lock); front application in 22 of 25 samples the owner's (Code), 3 another runner's test
app; no retries.

## End state
The real toggle is absent (`watch: off (no toggle file; /Users/eric/Github/IDEIL/.git/ideil-watch)`), no watch slot
(`/tmp/ideil-watch.slot` absent). The scratch toggle and slot lived in the session scratch directory only.
