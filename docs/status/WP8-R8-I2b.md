# WP8-R8-I2b: resize, the independent check's findings

Batch of seat O1, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i2b`, branch `wt-r8-i2b`. Scratch
`/tmp/r8-i2b-*`: recordings `/tmp/r8-i2b-rec`, quick product bundle `/tmp/r8-i2b-dist1` (no manual, no
books, no generator), logs `/tmp/r8-i2b-*.log`. The QA pass this batch answers: `/tmp/r8-qa-i2/PASS-QA-I2.md`
(to be committed as `docs/qa/round8/passes/PASS-QA-I2.md`).

## Steps

| Item | State | Tests |
|---|---|---|
| 1 R8-QAI2-01 text bolder while the layer is shown | fixed in code (alpha 1 in the surface); display measurement pending | measure's `weight` symptom, planted fault `weight` |
| 2 R8-QAI2-02 zoom stretched | fixed in code (live frames in the idle wait, where AppKit performs an Accessibility menu choice); display measurement pending | `live_present_check.sh` case `zoom` (hook `zoomq`) |
| 3 R8-QAI2-11 Outline sawtooth | fixed (automatic height in points) | `ResizeMonotonic` (failed before: header 337 -> 316 at 597 pt) |
| 4 R8-QAI2-03 one drag in 307 | open | |
| 5 stalls | open | |
| 6 R8-QAI2-04 aggregate drops no-fit frames | fixed | self-test `black`, aggregate frame count = summary's |
| 7 R8-QAI2-05 strip | fixed | self-test `strip`, `strip at a backing scale of 2` |
| 8 R8-QAI2-06 web vertical edges | fixed | self-test `webline` |
| 9 R8-QAI2-07 dry run on a fake frame | fixed; FLICKER_EDGES=all | |
| 10 R8-QAI2-08 edgedrag minimised | fixed | `mac-drive.sh selftest` |
| 11 docs, pass, BUGS | open | |

## Display use

- Stretch 1 (owner idle over an hour): `/tmp/r8-i2b-stretch1.sh` (weight, zoom x10 each way, full
  screen, all edges, old bundle's zoom).
