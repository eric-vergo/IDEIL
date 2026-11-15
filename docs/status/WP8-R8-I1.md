# WP8-R8-I1: flicker instrument and baseline

Batch of seat O1, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i1`, branch `wt-r8-i1`.

## Done

1. **Recorder** `tests/tools/wincap/` (Swift, ScreenCaptureKit, test-only, built by its `build.sh` into
   `.lake/build/tools/wincap`, never linked into the product): one app's windows as the screen shows them
   (display mode: the region around the window, every other pixel magenta) or the window's own surface
   (window mode), every frame at the display's refresh rate, kept in memory and written afterwards as PNG
   with `frames.json` (display time, window bounds, pointer, ScreenCaptureKit's frame information, the
   display's configuration); stops (exit 5) when the display changes.
2. **Real drag** `mac-drive.sh edgedrag <zone> <profile> <dx> <dy>...`: the one verb that posts through the
   HID event stream, because a pid-posted press on the edge does not start AppKit's resize (tried: nothing
   happened). Guards: the GUI lock's token, 2 s without mouse or keyboard use, the pinned pid frontmost
   before every event, the topmost window of any layer at the press the pid's, at most 10 s and 1500 points,
   mouse events only, the release on every exit path (the helper's `finally`, the script's EXIT trap after
   a kill or interrupt, a 15 s bound), the pointer put back, a stop when the display changes. Motion
   profiles (constant, ramps, step, stop-and-go, sine, seeded random walk); `IDEIL_DRIVE_LOG` writes each
   event's time and commanded point. New read-only verbs `display`, and `axmove` (window position by AX,
   no event). `mac-drive.sh selftest` covers the dry run, every refusal, the release after an interrupted
   drag and the profiles.
3. **Runner and measure**: `tests/gui/flicker_run.sh` (scenarios lean, split, panel, web, full; repetitions;
   a fresh recording for every attempt; the window placed and sized before every drag; the display read
   before every drag) and `tests/gui/flicker_measure.py` (per recording: text jumps and reversals, content
   scale and sharpness, pane-edge deviations and reversals, in points on any display; each frame lined up
   with the app's live frames and the commanded pointer; `--aggregate`: rates per drag kind, longest
   bursts, factors with permutation tests, the content/window-frame lag table, the pass-bar N; refuses to
   mix display configurations; `--self-test` on synthetic drags with a planted fault of each kind and a
   2x case, each detector checked by removing it).
4. **Layer probe** `tests/tools/layerdump/` (test-only Objective-C dylib, loaded by
   `DYLD_INSERT_LIBRARIES` in `FLICKER_LAYERDUMP=1` runs; the product gains no Objective-C).
5. **Baseline** `docs/qa/round8/flicker/BASELINE.md` (with `aggregates.txt` and three sheets): all three
   symptoms on both displays, every drag kind, scenario, build and profile; 152 of 155 drags on the owner's
   5K display, 36 of 36 on the earlier one; the owner-witnessed set named.
6. **Ranked causes** in the baseline: the GL swap reaches the screen one to three live frames before the
   window's new frame; the GL layer's `contentsGravity` resize scales the mismatch; the size step scales
   how bad it looks; the web view follows the window's transaction; frame cost and the texture reload
   show no effect.
7. Docs: `docs/QA-GUI.md` (Safety item 7's exception, the lock list, the instrument), the GUI testing
   chapter (`manual/Manual/Architecture/GuiTesting.lean`, "Recording a Real Resize"), the decision file
   `docs/decisions/WP8-R8-I1-real-edge-drag.md`, the purity ledger (Swift added to
   `scripts/purity-doc.py`: header, per-function comments, top-level names, selftest), the Non-Lean
   chapter regenerated, BUGS row R8-I1-01.

## Run

- 191 recorded real drags on the display (36 on the earlier display, 155 on the new one; the GUI lock
  held for each batch: 20:40-20:48, 21:10-21:20, 21:40-22:00 on 14 November, plus single feasibility drags
  around 20:20-20:30), all measured; `--self-test` and its mutation check; `mac-drive.sh selftest`;
  `purity-doc.py selftest`; `lake build --wfail`; the batch gate (`scripts/batch-gate.sh --manual` with the
  tests above) on the branch with main merged in.

## Not run

- The GUI suites, the stub, unit, engine and terminal suites: no Lean code of the product changed.
- A physical mouse or trackpad drag (agents post the drag; the owner's hand check is the confirmation).

## Defaults taken, with their alternatives

- The drag posts through the HID event stream (alternatives: pid-posted, which does not resize; the
  in-process injection, a test hook the product ignores). Recorded in the decision file and QA-GUI.
- Display-region capture by default (alternative: the window's own surface, kept as `--mode window`).
- numpy for the measure (installed with the system's python3; alternative pure Python, far too slow).
- Pass bar: zero affected frames over 10 drags of each of six kinds plus three per profile (the
  aggregate's minimum is 4 per kind).
- The baseline's engine was off; the window 1100 x 750 points at (40, 40).
- The product bundle was built with the manual cloned from the main checkout's `manual/_out`, books from
  `/tmp/lb2-books`, the generator from `/tmp/rok5/.lake/packages`, into the worktree's `dist/`.

## For the owner and the overseer

1. `docs/AGENT-RULES.md` still says "No global input tap" in "Testing a GUI without disturbing the owner";
   `edgedrag` is a guarded exception (QA-GUI Safety 7). The overseer updates AGENT-RULES at the round's end.
2. Two crash reports of an earlier wincap build (window mode, before the window-server connection was
   initialised) are in `~/Library/Logs/DiagnosticReports` (`wincap-2026-11-14-204114.ips`,
   `wincap-2026-11-14-204125.ips`); left there (outside the project).
3. The owner typed into one test instance while watching (a scratch file under /tmp; no harm).
4. The recordings (`/tmp/r8-i1-5k`, `/tmp/r8-i1-base`, about 8 GB) are kept for the fix batch; they are
   wiped by a restart.
