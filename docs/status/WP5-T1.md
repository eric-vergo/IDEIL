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
- Gap tests (`LeanTests/T1Coverage.lean`, run by `ideil-gui-test`; `tests/scenarios/T1_*.txt`).
- Bug filed: T5-01 (theme.conf with a UTF-8 BOM loses line 1; pinned as an expected failure).

## Counts

(filled at the end of the part; see the table below)

## Acceptance

(filled at the end of the part)

## Open / for part 2

- Fill the `pending (B7/B8/B9/V1–V3)` rows once those packages merge; delete the reader / work
  queue rows with B7 (the gate fails until the rows go).
- Golden images in `gui-regress.sh` after V3/V4.
- Re-point the mouse-target rows whose cells V3 moves (tab strip, status bar, command bar,
  breadcrumbs, scrollbars).
