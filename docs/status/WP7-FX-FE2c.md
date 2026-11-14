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
- [x] 6. Memory over mixed edits (report, below). On the way: the product's frame loop kept every state for
      scripts it does not have (`IdeilGui.Probe.wanted`, FX-FE2c-01 in `docs/qa/BUGS.md`).
- [x] 7. Gate (light), main merged (`fcbd5162`, then `d42e1dde` with FX-FE2b), rebuilt and re-run.
- [x] 8. Landing round 1: main `bed6d5e4` (FX-FE1a) merged in `8bcc4ba2`; `parity.py`'s self-test keeps
      both blocks (the declaration rows and the M3 keystroke rows), the parity ledger rows take main's function
      lists plus `m6_decls`, both BUGS blocks kept; rebuilt with `--wfail` (the test and product executables
      too), the package's units, timing units and engine case, the digest guards and the static checks re-run.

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

## Measurements on the merged head (second session, timing lock, load 3-6)

- `LargeFileChrome.timing`: line 400,000 3.5-4.1 ms, line 1 4.3-4.9 ms; Enter/Backspace 5.4-5.8 ms; adoption
  frames 31-58 µs; a keystroke at the end 3.4 ms, 5.3 ms with each frame's state kept in a global reference as the
  test build's loop keeps it (what the product no longer pays). `FindLarge.timing`: find keys 1.3-1.4 ms.
- Hidden GUI (test build, recovery on, engine off): keys median 4.4 / 4.1 / 3.6 ms at 250,000 / 400,000 / end,
  the first key 11-13 ms (the undo step's copy); Enter/Backspace 6.0 / 4.9 / 5.9 ms; background frames at most
  6.0 ms. Default engine at the end: keys 4.1, Enter/Backspace 6.3, one background frame of 15.6 ms.
- Find bar, six keys: 1.7-3.9 ms (the frame after Cmd-F once 21.9 ms, 2-9 ms in the other runs); the task's
  searches 4 ms to 0.44 s. Replace All: 500,001 replaced, 444.8 ms frame, the saved file all `Int`.
- Goals while checking (Wiener.lean): first goals 19.5 s (cold, first launch after a reboot) and 5.3 s after the
  open, while the check ended at 26.9 s and 14.7 s.

## Measurements on the landing-round head (`8bcc4ba2`, timing lock, load 3.6-4.2)

- `LargeFileChrome.timing`: line 400,000 3.5 ms, line 1 4.4 ms; Enter/Backspace 5.2 ms; adoption frames
  26-51 µs; a keystroke at the end 3.3 ms. `FindLarge.timing`: find keys 1.1-1.3 ms. Replace All of 500,000
  matches: a 359 ms reducer frame.

## Memory over mixed edits (QA's question; report, nothing unbounded found)

Flow: 180 cycles of Go to Line (a spread line), 6 typed characters, Enter, `abc`, Backspace, undo, redo, Page
Down, C-End, C-Home on the 500,001-line file of declarations, about 6.5 minutes, hidden, recovery copies on.
RSS sampled every 10-15 s, `vmmap -summary` near the start and at the end.

- RSS rises as the QA pass saw: engine off 910 → 1,006 MB, default engine 989 → 1,304 MB, most of it in the first
  minute, then 1-3 MB a minute. RSS counts clean pages too: the binary's text (857 MB resident of `__TEXT`, the
  test build is 220 MB and the system libraries are shared) and freed heap pages the allocator keeps.
- The physical footprint (dirty memory, what the system charges) **fell** over the run: engine off 783 → 542 MB,
  default engine 974 → 780 MB; peaks 929 MB and 1.2 GB, at the open (the lines, the lexer's catch-up and the
  outline tasks at once). The Lean heap (mimalloc's arenas, which `vmmap` lists as `IOAccelerator`, most likely
  by mimalloc's default VM tag): 507 → 256 MB dirty engine off, 700 → 481 MB with the engine (the bridge's copy of
  the text, diagnostics, semantic tokens and the engine's outline). Malloc zones about 80 MB (36 MB allocated),
  GPU memory 78 MB, surfaces 14 MB; all flat.
- What the state holds (`IDEIL_LFC_MEM=2300 IDEIL_LARGE_FILE_CHROME_BENCH=1 ideil-gui-test`, the reducer with the
  catch-up and outline jobs run): the undo history 3 snapshots of about 1.5 M lines (bounded by
  `Undo.lineBudget`, 2 M lines; the strings are shared, each snapshot is one pointer array), redo 0, the lexer's
  change log 8 steps (`LineLog.depth`), its per-line states 1,043 or 0 (the catch-up's), 43 shown span rows, the
  outline one symbol a line. Each is bounded by a constant or by the document. The bench's RSS also rises
  (317 → 829 MB in 2,000 frames) while these counts stay put: the allocator keeping freed pages of the task
  threads' scans (each outline answer is half a million new symbols), as the falling footprint confirms.
- Not unbounded: nothing found that grows with the session. The undo history is bounded by lines, not bytes: a
  history of Replace Alls over 500,001 long lines keeps up to four copies of every line's text (each snapshot's
  strings differ), about 60 MB each here.

## Docs to write

- Guide, Infoview chapter (`manual/Manual/Guide/Infoview.lean`, and `Guide/Lean.lean` near its `(updating…)`
  text): goals now show while the file is being checked, as soon as Lean has checked past the cursor's line; a
  position not reached yet shows the last goals marked `(updating…)` until the check passes it; the goals are asked
  for once more when the check ends.
- Guide, Find and Replace chapter: in a document of more than 20,000 lines the find bar searches in the
  background; the count reads `…` before the first match and `12…` while matches arrive; Next / Previous during the
  search go to a match already found or wait for it; Replace All replaces every match of the document (no 10,000
  limit), as one undo step; the highlight still stops at 10,000 (`10000+`).
- Architecture, UI shell / jobs (`manual/Manual/Architecture/UiShell.lean` or where `AppJob` is described): new
  jobs `AppJob.findSearch` (answers `AppMsg.findBatch`, one batch per `Find.batchLines` lines, a newer search
  stops an older one through `findLatest`), `AppJob.findCancel`, `AppJob.releaseSymbols` (a replaced large outline
  freed on a job thread); `State.findTask`; `FindState` fields `searchWanted`, `searchJob`, `searchedTo`,
  `searchNear`, `showWhenFound`, `pendingStep`; `FindState.followEdit`; `Find.bigLines`, `Find.batchLines`,
  `Find.searchRange`, `Find.literalInLine`, `Find.replaceEvery`; `App.sharedHere` (large job answers marked
  shared in their task).
- Architecture, engine bridge (`manual/Manual/Architecture/EngineBridge*.lean` or the goals section): `goalsStep`
  takes `stale` (the text not held) apart from `elaborating` and the progress line; `goalsReached`;
  `Local.elaborating`, `Local.progressAt`, `Local.goalsWhileBusy`, `Local.goalsWaitKey`; the progress counts only
  from a poll that holds the current text.
- Architecture, GUI loop (`manual/Manual/Architecture/Gui.lean`): `IdeilGui.Probe` keeps presented frames in the
  test build only (`Probe.wanted`); the product keeps none.
- Architecture, frame cache: `EditorDoc.encCache` also holds the innermost symbol's index
  (`EditorDoc.currentSymIdx?`, `enclosingIdx`, `encEntry`); `Chrome.currentSymbol?` reads it.
- Parity / QA chapter or `docs/qa/round8/parity/` notes: M6 has rows on a file of 500,001 declarations (keys at
  the start, the middle and the end, a Go to Line far jump), reported like M6's other rows; M6's runs have recovery
  copies on; `docs/decisions/WP7-FX-FE2c-large-files.md` says which rows should follow the product's defaults.
- FEATURES rows: "goals while the file is checked" (`LeanTests/GoalsWhileChecking.lean`,
  `ideil-engine-test --goals-slow-tail`); "find bar in very large documents searches in the background"
  (`LeanTests/FindLarge.lean` run and timing); "Replace All replaces every match, one undo step"
  (`LeanTests/FindLarge.lean`); "keystrokes in a large file of declarations with the chrome on"
  (`LeanTests/LargeFileChrome.lean` timing).
- The API pages of the new and changed public declarations above (`bash scripts/api-coverage.sh --update`); no
  declaration was removed or renamed except `EditorDoc.encCache`'s type and `goalsStep`'s arguments.
