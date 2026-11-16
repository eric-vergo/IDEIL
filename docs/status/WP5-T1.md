# WP5-T1 status: feature coverage (part 1)

Opus agent, 2026-11-09/10, worktree `/Users/eric/Github/IDEIL-wt-t1` (branch `wt-t1`, from
`34129a3`). One Sonnet helper (the first pass over the matrix rows, reviewed). Decision:
`docs/decisions/WP5-T1-matrix.md`.

## Done

- `lake exe ideil-features` (`LeanTests/FeatureDump.lean`, non-default target): the registry dump
  (131 commands, 120 menu entries, 93 key bindings, 9 config keys; the checker adds the `IDEIL_*`
  variables grepped from the sources).
- `scripts/feature-coverage.sh` / `.py`: the gate (missing rows, stale rows, menu/command mismatch,
  nonexistent tests, cell format); `--suggest` (heuristic bootstrap), `--missing`. Stage
  `feature-coverage` in `scripts/qa.sh`.
- `docs/FEATURES.md`: the matrix (see the counts below).
- Gap tests (`LeanTests/FeatureGaps.lean`, run by `ideil-gui-test`; `tests/scenarios/T1_*.txt`).
- Bug filed: T5-01 (theme.conf with a UTF-8 BOM loses line 1; pinned as an expected failure).

## Counts

Matrix (`bash scripts/feature-coverage.sh`): 566 rows, 502 covered, 35 none, 29 pending.

| Section | Rows | Covered | None | Pending |
|---|---|---|---|---|
| Commands | 131 | 131 | 0 | 0 |
| Menu items | 120 | 120 | 0 | 0 |
| Key bindings | 93 | 93 | 0 | 0 |
| Mouse targets | 117 | 107 | 9 (7 of them n.a. with a reason) | 1 |
| Settings and environment | 77 | 51 | 26 (tuning knobs, harness hooks) | 0 |
| Pending (B7/B8/B9/V1–V3) | 28 | 0 | 0 | 28 |

Tests before → after: `ideil-gui-test` 1802 → 1836 checks (+34, `T1Coverage` parts 1–4);
`ideil-test` 1073 and `ideil-engine-test` 303 unchanged; pty scenarios 106 → 111 (+5
`T1_*`; the pty suite runs 214 tests); gui scripts 34 unchanged.

## Acceptance (worktree, after the last commit)

| Suite | Result |
|---|---|
| `lake build --wfail` (+ test exes, `ideil-features`) | ok |
| `scripts/qa.sh` (full) | QA PASS (508 s): unit 1073, gui stub 1836, engine-unit 303, feature-coverage ok, pty 214 tests OK |
| `scripts/home-leak-check.sh` (ideil-test, ideil-gui-test, ideil-engine-test) | nothing written under HOME |
| `scripts/gui-smoke.sh` | PASS |
| `scripts/gui-regress.sh` | PASS |
| `tests/engine/run.sh` | 292 passed, 0 failed |

## Open / for part 2

- Fill the `pending (B7/B8/B9/V1–V3)` rows once those packages merge; delete the reader / work
  queue rows with B7 (the gate fails until the rows go).
- Golden images in `gui-regress.sh` after V3/V4.
- Re-point the mouse-target rows whose cells V3 moves (tab strip, status bar, command bar,
  breadcrumbs, scrollbars).
