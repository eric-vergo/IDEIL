# WP8-R8-I5b status: main green again (FX-S2); long-line editing, undo cost, warm reopen

Seat O2, branch `wt-r8-i5b`, worktree `/Users/eric/Github/IDEIL-wt-r8-i5b`, from main `a92db35f`. Scratch
`/tmp/r8-i5b-*`. Part A (FX-S2) lands on its own first.

## Part A (FX-S2): the quick gate's five failures and their class

- [x] 1. Normal theme digests: only the two new slots moved. Evidence: `ThemePreview.specHash` of IDEiL Dark
      and IDEiL Light with `chrome.banner` and `chrome.bannerIcon` filtered out equals the old pins exactly
      (12745164017942923044, 12909883661200814675); the banner slot is the list's active selection (fg and bg),
      the icon its fg. Pins updated in `LeanTests/ThFixes.lean` with that note.
- [x] 2. `TH8_theme_import.txt`: the count follows the slot table (`[0-9]+ at default` in the scenario;
      `ThImport` checks `ThemeSlot.all.size - 17`).
- [x] 3. `ProvedProperties.lean` regenerated (153 theorems); the batch gate runs `proofs-check.sh` when the
      branch changed `proofs/` or a module the proofs import.
- [x] 4. Docstrings on the four `LeanTests/Scaffold.lean` checks.
- [x] 5. 12 FEATURES errors: all mis-filed rows, no unrun test (SearchOnType is a stub module: moved to the
      stub column; `147_search_on_type` is a pty scenario; `live_present` is the smoke arm run by
      `tests/gui/live_present_check.sh`; three renamed checks; `statusBarVisible` added to the feature dump's
      config).
- [x] 6. Also stale on main `a92db35f`: four API pages (`api-coverage.sh --update`).
- [x] 7. The class: `batch-gate.sh` now always runs every fast static and documentation check of
      `qa.sh --quick`, the pinned units, the proofs when needed, and prints the stages it did not run; its
      self-test fails on a `qa.sh` stage it does not name (planted stage caught).
- [x] 8. Two more found by the first `qa.sh --quick` on the merged branch (main `bb8498ae`): the frame trace
      test did not expect the `why` field the previous speed batch added (fixed in `LeanTests/FrameTrace.lean`);
      two API pages of the image reader stale (regenerated). TH18 (designer budget p95, load 14.7) failed in that
      run and passed in the next: load-bound.
- [x] 9. `qa.sh --quick` on the branch with main `bb8498ae` merged: `QA PASS (quick, 296s)` (gui-4 `ok(retried)`:
      the workspace-symbols wait, load 14). `batch-gate.sh --id FX-S2 --no-build --units ThImport.run`: BATCH GATE
      PASS; not run there: the suites, fuzz, provenance, the disk-image build, proofs (unchanged), docs.

## Part B1: typing on a very long line

The buffer's edits cut the line with `Text.splitAtCol` (bytes on an ASCII line; a walk from the nearer end
otherwise); `Text.window` walks from the nearer end; `Invisible.mayHold` skips an ASCII line. Proofs:
`IdeilProofs.Core.Text.splitAtCol_eq` (the cut is the character lists' on every path),
`IdeilProofs.Core.Buffer.backspace_def`, `delete_def`, `deleteRange_def` (the edits as before); the existing
theorems unchanged; 164 theorems.

Median frame of a typed character on the long line (`IDEIL_LONG_LINE_TYPE=1 ideil-gui-test`: the pixel GUI
state 1500 x 900 pt, chrome and math preview on, compiled, 10 keys at the start, middle, end), ms, start /
middle / end. Before: main `bb58dde3` code, load 7.4-4.6; after: load 9.4-11.8; timing lock. VS Code: no
recorded figure for a line this long (its piece tree makes an edit independent of the line's length).

| Line | Before | After | Verdict (8 ms budget) |
|---|---|---|---|
| 20,000 ASCII | 2.2 / 2.1 / 2.0 | 2.0 / 1.9 / 1.9 | pass |
| 20,000 non-ASCII | 2.3 / 2.4 / 2.4 | 2.2 / 2.2 / 2.1 | pass |
| 200,000 ASCII | 4.6 / 5.4 / 5.1 | 2.1 / 2.0 / 1.9 | pass |
| 200,000 non-ASCII | 4.8 / 6.7 / 7.6 | 2.5 / 4.3 / 2.4 | pass |
| 2,000,000 ASCII | 28.7 / 40.2 / 37.6 | 3.1 / 2.8 / 2.7 | pass |
| 2,000,000 non-ASCII | 31.7 / 54.1 / 61.4 | 8.3 / 37.7 / 6.4 | missed |
| 20,000,000 ASCII | 279.3 / 388.9 / 367.6 | 9.9 / 10.1 / 9.5 | missed |
| 20,000,000 non-ASCII | 299.7 / 528.3 / 621.3 | 43.5 / 209.8 / 44.6 | missed |

Non-ASCII, the middle of a long line: four walks of half the line per key remain (the cut, the completion
prefix twice, the bracket window). A cursor byte hint behind `samePtr` (no change to the logic) would remove
them; not built. 20,000,000 characters: the copies of the line's bytes alone are 8-13 ms.

B1 gate (branch with main `bb58dde3` merged): `qa.sh --quick` (the whole stub suite in four shards, the unit
suite, the terminal suite, the fuzz stage, the manual): every stage ok but `style` (one double blank line in
the new proofs file, fixed after) and TH18 `not comparable` (load 27). `batch-gate.sh --id R8-I5b` with every
executable in `--targets`, `--units BufferSplit.run,LongLine.run,ThImport.run`, the `edit-caches` fuzz target
(2,000 inputs) and `--manual`: BATCH GATE PASS after the proofs page was regenerated (the gate's proofs step
caught it). Not run there: the suites (run in `qa.sh --quick` above), provenance, the disk-image build.

## Part B2: the undo step

The history keeps the change each step replaced (`Ideil.Core.LineChange`, from the `LineDiff` the edit computes
anyway), not a whole-buffer snapshot; a one-line change is made with one `set!`. `LineDiff.of` is structurally
recursive (same comparisons). Decision: `docs/decisions/WP8-R8-I5b-undo-changes.md`. Proofs restated:
`undo_record`, `undo_recordGrouped` (the group's start), `redo_undo`, `undo_redo`, `redo_record`,
`undo_eq_none_iff`, the trimming and `bounded_*` theorems; new `apply_eq`, `apply_inverse`, `apply_back`,
`applyAll_invertAll`, `IdeilProofs.Core.LineDiff.of_valid`; 175 theorems. Tests: `UndoSteps.run` (300 random
sequences against the snapshot history kept in `LeanTests/Support/SnapshotUndo.lean`; a planted fault caught; the
held-lines count on 500,001 lines).

| Figure | Before (main `9032b40f`) | After | Load |
|---|---|---|---|
| First key of a step / other keys, 500,001 lines, compiled stub frame | 4.4 / 4.4 ms | 3.8 / 3.8 ms | 10.7-12.5 / 8.6-9 |
| The same, a 2,000,000-character line | 2.6 / 2.6 ms | 2.6 / 2.5 ms | same |
| First key of a step / other keys, hidden test-build GUI, 500,001 lines (Lean side, 10 steps) | about 5.3 / 4.8 ms | about 5.3 / 5.0 ms | 8.7-10.6 |
| Undo / redo of a one-line step, 500,001 lines | constant (a snapshot swapped) | 2.5 / 3.3 ms | 8.6 |
| Steps kept on 500,001 lines (200 one-line steps) | 3 (1,500,003 lines held) | 200 (200 lines) | - |
| Long session, 3,000 frames of mixed edits (`IDEIL_LFC_MEM=3000`) | 828 MB, 3 steps | 794 MB, 524 steps | 9-11 / 6-9 |

The 11-13 ms first key of a step was not reproduced on main before the change: the key's cost is the edit's own
copy of the line array (the state holds the old buffer while the edit builds the new one) and the `LineDiff`
pass, with or without a snapshot. Raw lines: before `undo step, 500,001 lines: first key median 4432 µs (max 4507), other keys median 4376 µs (max 5622)`; after `undo step, 500,001 lines: first key median 4227 µs (max 4413), other keys median 4232 µs (max 4658)`; memory
before `mem: 3000 frames, 828 MB; undo 3 snapshots (1538713 lines), redo 0 (0 lines), lexer log 8, lexer states 0, shown spans 4`, after `mem: 3000 frames, 794 MB; undo 524 steps (525 lines), redo 0 (0 lines), lexer log 8, lexer states 0, shown spans 44, sym`.

B2 gate (main `9032b40f` merged; main had not moved): `qa.sh --quick`: every stage ok but `docs` (an example line in
the Core chapter over the manual's 60-column code width, fixed after); gui-1 and gui-timing `ok(retried)` (the
workspace-symbols wait and TH18, load 6-9). `batch-gate.sh --id R8-I5b` with every executable, `--units
UndoSteps.run,BufferSplit.run,LargeFileChrome.run`, the unit suite (`IDEIL_TEST_SHARD=1/1 ideil-test`), the undo
terminal scenarios, `--manual`: BATCH GATE PASS (the proofs ran: 175 theorems).

## Part B3: reopening a file, and B4: the small rows

The parity runner (`scripts/parity.sh --rok`, `tests/parity/ideil/parity.py`) now times M5 from Go to File's Enter
(a `probe file` step right before it), as VS Code's figures start, and records two elaboration rows: the first open
against VS Code's first open (16.0 s) and a later open (PartialSums.lean's tab closed, its worker ended, the file
opened again in the same session) against VS Code's later opens (7.8 s; VS Code's runs closed the tab between,
which ended the file's worker, so its 7.8 s is not a kept worker).

| Figure | IDEiL | VS Code | Load | Verdict |
|---|---|---|---|---|
| M5 elaboration, first open, new project copy (`/tmp/r8-i5b-par1`) | 16.0 s | 16.0 s first open | 9.0 | parity |
| M5 elaboration, first open after an app restart (`par2`, `par3`) | 7.2 s, 7.7 s | - | 9-12.5 | - |
| M5 elaboration, a later open in the session, the tab closed between (`par2`, `par3`) | 4.1 s, 4.6 s | 7.8 s | 9-12.5 | pass |
| M5 text, Enter to the text drawn, before (`par2`) | 51.6 ms | 38 ms | 9 | missed |
| M5 text after the glyph warm-up (`par3`) | 11.0 ms | 38 ms | 12.5 | pass |
| M7 goals after a move (`par3`) | 49.2 ms | 91 ms | 12.5 | pass |
| M8 memory (`par3`) | 3,523 MB | 5,158 MB | 12.5 | pass |
| M6 declarations, a key at line 1 (compiled stub frame, `IDEIL_LFC_PROFILE=1`) | 4.8 ms median | gate 8 ms | 11-14 | inside the budget; see below |

What makes a later open fast is outside the worker: the first open after a reboot or on a new copy pays the
operating system's file cache for Mathlib's `.olean` files and Lake's first set-up of the workspace; IDEiL's
engine process keeps its loaded imports across tabs, so a reopen in the same session (4.1-4.6 s) is faster than
VS Code's (7.8 s, a new worker process). No worker is kept after its tab closes (the owner's decisions 32/33
stand); nothing was built for it. What is inherent in Lean's server: the file's own elaboration.

M5 text: the 40 ms of the first frame of the first file were the editor's glyphs rasterised one by one at their
first draw (the hidden GUI's frame trace: Lean 4.5 ms, drawing 40 ms, swap 7 ms; a second open of the same file
drew in 2.5 ms; 30 files with the same symbols: only the first paid). The loop now has the backend rasterise
printable ASCII and the symbols Lean source uses most once, right after the first frame (`IdeilGui.warmGlyphSet`,
`ideil_gui_mono_warm`, about 0.1 s once; `GlyphWarm.run`): the first file's frame drew in 1.5-3.6 ms after.

M6 at line 1 of 500,001 declarations: the key's cost is three passes over the line array (sampled): the
`LineDiff` walk from the end (about a third), the copy of the array the edit makes because the state still holds
the old buffer, and the free of the old array. All three are linear in the line count and only a different line
storage (a persistent array or a rope behind `lines`: 371 read sites) removes them; not started. Indexing without
`!` in the walk gained nothing measurable (reverted).

Keys typed while the background lexer runs: the hidden-GUI probe on 500,001 lines (`/tmp/r8-i5b-probe`, a Go to
Line then ten steps of keys, the lexer's catch-up and the outline tasks running) gave 4.0-6.5 ms per key, the same
as the keys after it; nothing further found. M10 (goals beside 24 burners, 1.26x against 1.2x): not re-measured;
the previous run's load rose during the phase; it needs a quiet machine.

B3/B4 gate (main `043972cf` merged; it had not moved): `batch-gate.sh --id R8-I5b` with every executable,
`--units GlyphWarm.run,UndoSteps.run,BufferSplit.run,U3Menus.run,IdleFrames.run`, `parity.sh --selftest`, the hidden
goldens (`tests/gui/golden.sh`: all PASS, `pane_math` 4 px of 1,255,548 within its tolerance) and `--manual`: every
step ok but `api` (two new public declarations); after `api-coverage.sh --update` the static steps and the manual:
BATCH GATE PASS. Not run: the GUI smoke suite, the whole stub and terminal suites (run for B1 and B2), provenance,
the disk-image build.

## Defaults taken, pending the owner's review

- The editor's common glyphs (printable ASCII and about 120 symbols, regular and bold) are rasterised once right
  after the first frame, a block of about 0.1 s on the main thread while the window has just appeared.
- No worker is kept after its tab closes (decisions 32/33 unchanged): IDEiL's reopen is already faster than VS
  Code's.
- The undo history keeps up to 1000 steps on any file (it kept three on a file of 500,001 lines).
