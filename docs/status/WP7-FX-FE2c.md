# WP7-FX-FE2c status: goals while a file is checked, the find widget and Replace All in very large files, the
keystroke cost with the chrome on

Branch `wt-fx-fe2c` in `/Users/eric/Github/IDEIL-wt-fx-fe2c`, from main `52c59dee`. Model: Opus. Spec: the task
brief (QA-FE2 defects QA10-QAFE2-04, -05, -06, -09 and the memory question). Scratch and logs `/tmp/fx-fe2c-*`
and `/tmp/fx-fe2c/`; test copies `/tmp/<project>-fx-fe2c`. The first session was cut off after step 5's code
(its numbers below are from its transcript); the second resumed from the commits.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`proofs/.lake` too, leantex at the pin); build OK.
- [x] 1. QA10-QAFE2-04: the current symbol by index (`EditorDoc.currentSymIdx?`, the frame cache keeps the
      index); the per-frame work that grew with the document: line splits and joins and the per-line caches'
      splices copy the line array once at most; a large outline answer arrives marked as shared
      (`App.sharedHere`) and the outline it replaces is let go on a job thread (`AppJob.releaseSymbols`).
      `LeanTests/LargeFileChrome.lean` (timing unit and splice checks).
- [x] 2. QA10-QAFE2-09: Replace All replaces every match (`Find.replaceEvery`), one undo step.
- [x] 3. QA10-QAFE2-05: the find bar searches a document of more than 20,000 lines in a task
      (`AppJob.findSearch`, batches of 20,000 lines, `AppMsg.findBatch`); a newer query cancels the older one;
      the count reads `…` / `n…` while it runs; a small edit is followed without a new search
      (`FindState.followEdit`); the literal search reads each line in place (`Find.literalInLine`).
      `LeanTests/FindLarge.lean`.
- [x] 4. QA10-QAFE2-06: goals asked and shown while the file is checked once the progress passed the position
      (`EngineBridge.goalsReached`), `(updating…)` for a position not reached; the progress counts only from a
      poll that holds the current text. `LeanTests/GoalsWhileChecking.lean` (stub),
      `LeanTests/GoalsSlowTail.lean` (`ideil-engine-test --goals-slow-tail`).
- [x] 5. Parity rows on a file of 500,001 declarations (M6: keys at the start, middle and end, a far jump);
      recovery copies on in M6's runs. Decision file.
- [ ] 6. Memory over mixed edits (report).
- [ ] 7. Gate, main merged (merged once at `fcbd5162`; again at the end).

## Measurements (first session, same probes before and after; the base was a build of `52c59dee`)

- Keystrokes, unit (`IDEIL_LARGE_FILE_CHROME_BENCH=1 ideil-gui-test`, 500,001 declarations, chrome and side bar
  on, timing lock, load 5-15): line 1 4.4 → 5.2 ms, line 400,000 8.2 → 3.9 ms, end 9.3 → 3.7 ms; Enter and
  Backspace in the middle 9.0 → 5.3 ms; the frame adopting the outline answer 23.7 → 0.05 ms.
- Keystrokes, hidden GUI (25 keys 60 ms apart after Go to Line, ft tl - t0; recovery on, engine off; lock; load
  12-14): line 250,000 median 7.6 → 4.4 ms (over 8 ms: 3 → 0); line 400,000 9.1 → 3.9 ms (25 → 1); end 3.6 → 3.5;
  Enter/Backspace 10.8 / 11.5 → 5.7 / 4.9 ms; background frames after edits max 19.6-22.1 → 3.6-4.4 ms (after
  `sharedHere`; load 5). With the default engine at the end: keys 4.2 → 4.0, Enter/Backspace 7.5 → 6.3 ms.
- Find bar, the QA's six keys (`f 4 9 9 9 9`, 2.5 s apart; lock; load 13-27): 1.9 / 12.6 / 79.7 / 812 / 806 /
  785 ms → 1.6-11.1 ms each (three runs); the search runs in its task (`findsearch` trace: 4 ms to 1.1 s).
  Timing unit `FindLarge.timing`: find keys 1.2-1.3 ms, an editor keystroke 3.8 ms.
- Replace All of `Nat` → `Int` over 500,001 lines: parent replaced 10,000 (183.7 ms frame, "10000+ left"); now
  500,001 (447.6 ms frame, the saved file has 500,001 `Int`, load 22-24). Unit: 385 ms reducer frame, resident
  memory 275 → 335 MB (the replaced lines and the undo step's snapshot).
- Goals while checking (`/tmp/pnt7` copy, Wiener.lean, cursor 51:3, supervised engine; lock; load 13-22): open
  to the first goals at line 50: parent 15.2 s and 22.4 s, equal to the open-to-idle time; now 8.9 s and 10.3 s
  while the check ends at 16.8 s and 20.0 s.
- M7 (`parity.sh --only m7 --rok`, load 23-25): 55.4 ms median, PASS (gate 91 ms).
- M6 declaration rows (`parity.sh --only big`, load 16-20): start p95 8.21 ms (median 5.59), middle 7.04, end 6.71,
  Go to Line far jump 4.71 ms; the comment-file rows unchanged (key p95 5.82 ms).

## Docs to write

(filled in at the end)
