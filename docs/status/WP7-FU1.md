# WP7-FU1 status: wheel and web-tab follow-ups from the owner's choices

Branch `wt-fu1` (worktree `../IDEIL-wt-fu1`), cut from `e5c2be6d`. Model: Opus.
Spec: the task brief (no PLAN-7 block yet); owner decisions 36/47 (web tabs) and 48 (wheel).
Preconditions FE5 and TR3 merged on main (`/tmp/ideil-merged/`). Decision file:
`docs/decisions/WP7-FU1-follow-ups.md`.

## Steps

- [x] 0. Worktree, status file
- [x] 1. Tests first (`b2123959`): on the parent code `ideil-gui-test` gave
      3249 passed, **20 failed** — exactly the new and changed checks (the five changes)
- [x] 2. Wheel over the unfocused group scrolls it in place (`RunSplit.splitMouse`: swapped groups)
- [x] 3. Option-wheel × 5 in the terminal (scrollback and alternate-screen keys)
- [x] 4. Trackpad factor 1.25 (`Wheel.trackpadPct`; wheel units now 1/600 pt so nothing drifts)
- [x] 5. `WebLocation.shown` percent-decodes path and fragment for display (`forDisplay`)
- [x] 6. Status messages show the site path (`State.siteShown`); `f5_web_interrupt.txt` repaired
- [x] 7. Docs (guide: Files, Window, Blueprint; architecture: Gui, GuiWeb), FEATURES rows, BUGS
      rows QA10-FU101…103, decision file, API pages
- [x] 8. Gate: `qa.sh --quick` (see Gate below)
- [x] 9. Main merged twice (`1d2c0497`, then `9bc7c18c` in `0c3e0eb8`; `docs/qa/BUGS.md`: both
      sides' rows kept), generated files regenerated (no change), `lake build --wfail` and the
      test executables rebuilt, own tests re-run: every FU1 check passes; `feature-coverage`,
      `style`, `purity` PASS on the merged tree. At load 55 the timing checks "R6M2 timing" and
      "50k first frame" failed (they passed at load 37 before the second merge, which touched
      neither).

## Gate

Two `qa.sh --quick` runs at load averages 80–105 (15–20 agents): every gate stage ok (build,
gui-test, purity, brand, style, doc-check, api, layer, feature-coverage, theme-sync, crashdump,
local-headers …). The first run's docs stage failed on a missing `manual/coverage.tsv` row for
the new FEATURES row (fixed, `FU1: manual coverage row`). The other failures were timeouts
(124) or timing checks under load, re-run alone (below): `unit` "50k first frame < 150 ms"
(timing), `gui-test-home` "R6M2 timing" (timing; passes on the second run), `engine-unit`
"B6 evalScratch … file still elaborating" (load), `pty` and `docs` (timeouts).

Re-run alone: `docs-build.sh` PASS (coverage 733/733); `ideil-engine-test` 354 passed, 0 failed
and `ideil-test` 1073 passed, 0 failed (load 37); `ideil-gui-test` under a scratch home 3269
passed. The full pty suite alone found two real regressions of this package: `test_b1`
(`Opening http://…/<token>/ in the browser`) and `test_b8` (`Blueprint viewer open: http://…`)
waited for the old full-address messages. Both now expect the site path (`Opening / in the
browser`, the token absent from the screen, the real URL read from the opener's log;
`Blueprint viewer open: /`) and pass. Its two other failures (`test_qa6_a10_big_paste_is_fast`,
`test_98_ready_to_prove`) passed when retried alone by the runner.

## Evidence

- `ideil-gui-test`: parent (tests only) 3249 passed, 20 failed; branch 3269 passed, 0 failed.
  `ideil-test` 1073 passed, 0 failed. `lake build --wfail` clean.
- GUI flows, hidden instances: `bash tests/gui/t1b.sh /tmp/fu1-t1b interrupt gate web` PASS
  (`f5_web_interrupt` 19 expects); `gui-smoke.sh --flow` split, dialogs, image, v5_tabs exit 0.
- The repaired flow's new check catches the old script: the old root-absolute navigation with the
  new `expect page 1 count .node != 0` fails at step 18 (`got: 0`, the server's 404 text).
- Wheel traces (`docs/qa/round8/wheel/fu1/`, `run.sh` scenarios under the timing lock, load
  72–80, so frame counts are not comparable; distances are):

  | Scenario | FE5 after | FU1 |
  |---|---|---|
  | `wheel-notch` (40 notches) | 2,000 pt, 50.0 a step | 2,000 pt, 50.0 a step |
  | `wheel-precise` (100 × 1 pt) | 100 pt, 10.0 a step | 125 pt, 12.5 a step |
  | `wheel-trackpad` (72 deltas, 180.7 pt) | 180.7 pt | 225.88 pt (180.7 × 1.25) |

  posted = delivered in every run. The owner's hand check now expects `travel_per_step` 12.5 for
  the trackpad (FE5's status, hand checks).

## Not verified

- A real trackpad against VS Code (the 1.25 figure is inferred from VS Code's source).
- A real wheel over the other group of a visible window (the hidden runs and the stub cover the
  reducer path; AppKit routing is FE5's hand check).
