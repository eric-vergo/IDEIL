# WP3-FV status: fix pass for the end-of-round verification (QA6-519..523)

**Done**, solo, in a worktree on top of `2c566f2`. Decisions: `docs/decisions/WP3-FV-fixes.md`;
rows updated in place in `docs/qa/BUGS.md`; real-input addendum at the end of
`docs/qa/round4/VERIFY.md`.

| row | result |
|---|---|
| QA6-519 (P2) | fixed: Terminal.app's Shift-F5..F12 (`ESC [25~ [26~ [28~ [29~ [31~ [32~ [33~ [34~`, measured with `cat -v`) decode as Shift-F5..F12; Shift-F10 opens the context menu in a real Terminal.app window. Terminal.app sends nothing for Shift-F1..F4 |
| QA6-520 (P2) | fixed: the watchdog re-measures its reference RSS at the first idle poll after any update or request, so growth while elaborating or answering (the `exact?` cache, +2 GB) never triggers a respawn; idle growth, the stuck-CPU rule and the hard cap still do |
| QA6-521 (P3) | fixed: F5 / Sidebar: Refresh rescans the workspace for quick open; a first save under the root joins the list at once |
| QA6-522 (P3) | fixed: `Try exact? here` code action on every `sorry` (tactic or term); choosing it runs `exact?` in the worker (bounded, 30 s default) and opens the pick on `Try this: exact Nat.add_comm a b`; nothing found → `exact? found nothing` in the status bar |
| QA6-523 (P3) | fixed: hover boxes drop markdown backslash escapes outside code spans |

## Acceptance (this branch)

- `lake build --wfail`: `Build completed successfully (276 jobs).`
- `lake exe ideil-test`: `unit: 1071 passed, 0 failed`
- `lake exe ideil-gui-test`: `gui stub: 409 passed, 0 failed` (+29: `LeanTests/KeySequenceRegressions.lean`)
- `lake exe ideil-engine-test`: `engine-unit: 269 passed, 0 failed` (+12: watchdog F-V rows, `sorryActionTests`)
- `bash scripts/purity-check.sh`: `purity-check: PASS`
- `bash scripts/home-leak-check.sh` ideil-test / ideil-gui-test: `nothing written under HOME by ./.lake/build/bin/ideil-test (exit 0)`, `… ideil-gui-test (exit 0)`
- `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh`: `engine tests: 278 passed, 0 failed` (new: watchdog 1b, `sorryaction` / `sorryterm` fixtures embedded == supervised, two `expect_line`s; header cycles supervised `parentRss=49` × 6)
- `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib python3 -m unittest discover -s tests/pty`: `Ran 174 tests in 367.562s` / `OK` (+1: scenario `FV_QA6-519_terminal_app_shift_f10`)
- `bash scripts/gui-smoke.sh`: `gui-smoke: PASS (exit 0; …)`
- `bash scripts/gui-regress.sh`: `idle-cpu: ideil-gui used 70 ms of CPU in 10 s idle (0 %)` / `gui-regress: PASS`
- `bash scripts/bundle-app.sh --test`: `worker: PASS (…)` / `bundle-app: OK …/dist/IDEIL.app`

Real input: see the end of `docs/qa/round4/VERIFY.md` (addendum F-V): Shift-F10 in Terminal.app opens the
context menu; in `dist/IDEIL.app` Alt-Enter on `sorry` offers `Try exact? here`, choosing it offers `Try this:
exact Nat.add_comm a b` after about 4 s, Enter inserts it, and the worker (pid 22663) is never replaced.
