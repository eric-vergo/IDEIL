# WP7-FX-ENb status: engine fixes, second half

Branch `wt-fx-enb` in `../IDEIL-wt-fx-enb`, from `9dc814c1`. Model: Opus. Preconditions FX-ENa, EN4,
EN6, FX14: merged (`/tmp/ideil-merged/`). Records: `/tmp/ideil-qa/QA-EN-result.json`,
`/tmp/ideil-qa/PASS-QA-EN.md`, `/tmp/ideil-review/RV-EN-result.json`. Scratch: `/tmp/fx-enb-*`.

## Plan (brief order)

1. QA10-QAEN-01: a killed or crashed worker recovers (one re-send, rate-limited); a real import
   failure keeps EN4's stop; a stopped document is never shown as checked.
2. A6/B2, A5, A12, A13, B3, FX-ENa's note: the crash state machine.
3. QA10-QAEN-07: the pool check's ` L` test.
4. QA10-QAEN-02: labels one project behind.
5. Outline on the plain route under load.
6. QA10-QAEN-03: trust prompt on toolchain sources.
7. A7/B9: bounded writes.
8. A15: validated edits.
9. Smaller ones (A14, A11/B10, B6, B8, QAEN-04, -05, -06, B11, B12).

## Steps

- [x] 0. Worktree, links, build directories cloned (leantex at the pinned revision in all three).

## Notes for the overseer

## Docs to write
