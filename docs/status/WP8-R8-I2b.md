# WP8-R8-I2b: resize, the independent check's findings

Batch of seat O1, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i2b`, branch `wt-r8-i2b`. Scratch
`/tmp/r8-i2b-*`: recordings `/tmp/r8-i2b-rec` (`s1`: the first stretch; `final`: the final series, frames
of clean recordings pruned, `flicker.json`, `trace.txt`, `frames.json` kept), product bundle
`/tmp/r8-i2b-dist2` (`fe9d56b5`), tools `/tmp/r8-i2b-tools` (stall, phase and cost readers, the tabulator,
the memory run). The QA pass it answers: `docs/qa/round8/passes/PASS-QA-I2.md`. Measurements:
`docs/qa/round8/flicker/RESULT.md` ("The independent check's residue, and the final series"); choices:
`docs/decisions/WP8-R8-I2-live-present.md` (its last section).

## Items

| Item | Outcome | Tests |
|---|---|---|
| 1 R8-QAI2-01 text bolder while the layer is shown | fixed: the surface's alpha set to 1 after the copy (the cause was premultiplied compositing of alpha below 1, not the colour space); weight shift 10 of 12 drags (edge difference 6.3 levels) before, 0 of 217 after | measure symptom `weight`, self-test `weight` |
| 2 R8-QAI2-02 zoom and full screen stretched | fixed: the idle wait draws live frames (where AppKit performs an Accessibility menu choice); zoom 20 of 20 clean (4 of 4 affected before), full screen 6 of 6 | `live_present_check.sh` case `zoom` (hook `zoomq`), acceptance row's zoom drags |
| 3 R8-QAI2-11 Outline sawtooth | fixed: automatic height in points | `ResizeMonotonic` (failed before: header 337 -> 316 at 597 pt) |
| 4 R8-QAI2-03 one drag in 307 | not reproduced in 33 repetitions; the occurrence moved the window's origin (the window server's move, not a resize) | final series `rampup` |
| 5 stalls | analysed: commits superseded within one composition, every slot had a live frame and a pointer event; 20 % at 06:21, 2.0 % at 07:01 (control 3.1 %); not the app's; costly frames profiled (composition 9-12 ms), not cut | `/tmp/r8-i2b-tools/stalls.py`, `phase.py`, `cost.py` |
| 6 R8-QAI2-04 aggregate | fixed; RESULT's tables and `aggregates.txt` regenerated from the kept `flicker.json` | self-test `black` |
| 7 R8-QAI2-05 strip | fixed | self-test `strip` (1x, 2x) |
| 8 R8-QAI2-06 web vertical edges | fixed; the weight check also leaves the page out | self-test `webline` |
| 9 R8-QAI2-07 dry run | fixed; `FLICKER_EDGES=all`; zoom and full-screen kinds | acceptance row |
| 10 R8-QAI2-08 edgedrag minimised | fixed | `mac-drive.sh selftest` |
| 11 docs, pass, BUGS | done: the pass and its text evidence, BUGS R8-QAI2-01..11, WP8-R8-I2 status corrected, image links dropped (images under `docs/qa` are ignored by `.gitignore`) | |

Also changed in the measure: the bottom-left corner patches only on pinned chrome (the status bar is
hidden by default now, and the side bar's rows beside the corner are laid out from the top); the
frames of full screen's own animation counted apart.

## Run

- Display (owner idle, real input only through `mac-drive.sh` under the GUI lock): 06:21-06:32 (stretch
  1: 12 drags, 20 zooms, 4 full-screen changes, 16 edge drags, the old bundle's zooms and full screen),
  07:01-07:59 (the final series: 217 recordings, 8 control, 100 drags of the memory run,
  `tests/gui/flicker_check.sh`: `flicker: PASS (25 drags, 2187 frames, 0 affected; control 2 of 2
  drags affected)`).
- Whole GUI stub suite, four shards: 6,173 passed, 1 failed (`SymbolTiming`: passes alone twice; load).
- `gui-regress.sh` hidden: PASS (goldens unchanged by the Outline change).
- The batch gate: `bash scripts/batch-gate.sh --id R8-I2b --targets "ideil ideil-gui ideil-test
  ideil-gui-test ideil-product ideil-gui-product" --units ResizeMonotonic.run,OutlineSash.run,
  R6A4Resize.run,PointLayout.run,ResizeScroll.run,SymbolTiming.run --test live_present_check --test
  "flicker_measure --self-test" --test "mac-drive selftest" --test "gui-smoke --flow a4_resize|point_layout|live_present"
  --test gui-regress --frames --manual`: every step ok but `purity` (two ledger rows lacked the new
  helpers) and `api` (the layout's API page); both fixed and passing alone (`purity-check.sh`,
  `api-coverage.sh`). Not run (qa.sh --quick stages left to the sentinel): auto-blueprint crashdump
  dmg-build engine-unit engine-unit-build fuzz fuzz-build gui-<k> gui-timing provenance pty unit
  unit-timing.
- Digests re-recorded on the merged head (the Outline's height in points): `tests/b5/hit-digests.txt`,
  `tests/th/screen-digests.txt`.

## Not run

A physical mouse or trackpad; another display or scale; spaces; the title-bar double click and the green
button by real input (the menu item and the in-process hook cover the same zoom); cutting the live
frame's composition cost.

## Defaults taken, pending the owner's review

- Full screen's own animation (the system's crossfade of two snapshots) is left as every macOS app has
  it; only its end frame is IDEiL's, now drawn for the full-screen size.
- The OUTLINE section's automatic height: a row per symbol, at most half the side bar, in points (VS
  Code sizes its panes in pixels).
- Live frames during the zoom animation as in a drag (VS Code redraws at each step).

## For the owner (by hand)

The bundle: `/tmp/r8-handtest/IDEiL.app` (the terminal editor beside it: `/tmp/r8-handtest/ideil`),
built from `fe9d56b5`, signed ad hoc. Open it from Finder or `open -n /tmp/r8-handtest/IDEiL.app --args
<file>` with a Lean file.

1. Drag the right edge, bottom edge and corner slowly and fast, out and back: text still and sharp, panes
   in place, and the text's weight the same during the drag and after it (no thickening at the start, no
   thinning a moment after letting go).
2. The left edge, the top edge and the other corners: the same.
3. Window > Zoom, a double click on the title row and the green button's zoom, out and back: the content
   redrawn at every step, never the old frame stretched.
4. Full screen and back (View > Enter Full Screen, the green button): the system's animation, then the
   window drawn for its new size at once.
5. With the side bar's Outline showing many symbols, drag the bottom edge slowly: its header moves
   smoothly with the window, never jumping back a row.
6. With the trackpad and a mouse: does the edge follow the hand smoothly?
