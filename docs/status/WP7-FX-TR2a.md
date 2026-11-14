# WP7-FX-TR2a status: unsaved work is never lost without a word

Branch `wt-fx-tr2a` in `/Users/eric/Github/IDEIL-wt-fx-tr2a`, from `5557c9f1`. Model: Opus. Spec: the
task brief (the confirmed RV-TR2 findings A2, A3, B3, B4 and the minor A12, A13, B5; record in
`/tmp/ideil-review/RV-TR2-*`). Preconditions TR15, FX8, TR10 merged (`/tmp/ideil-merged/`). Scratch
`/tmp/fx-tr2a-*`. Light gate (no `qa.sh`, no `accept.sh`). Decision file
`docs/decisions/WP7-FX-TR2a-unsaved-work.md`.

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual). Read the rules, the plan, TR15's records.
- [x] 1. Reproduced on the unfixed build (`/tmp/fx-tr2a-repro/check.py`, `b3.py`: the reviewers'
      scripts pointed at this worktree): A2 h1 (recovery folder 0500), bfile (a file in its place),
      h2 (`notes.lean ` with a trailing blank): each quit at once and the text was gone; A3 branch 1
      (Ctrl-S overwrote the newer non-UTF-8 file without a question) and branch 2 (the copy's text in
      a tab that cannot be saved, the copy removed within 5 s); B3 (the plain delete question, the
      typed text gone, the copy removed); B4 (0 of 2,000 inputs reached either oracle).
- [x] 2. A2: copy writes record their outcome and read back (`Recovery.writeChecked`,
      `Files.copyOutcomes`); the quit checks after writing (`Files.uncopied`, `quitKeeping`, from
      `Cmd.quit`) and asks naming the uncopied tabs (`State.uncopiedQuit`); `backupsOn` from a start
      probe (`Recovery.probe`) and each write (`noteCopyResults`); `State.recoveryOn` for restoring;
      one message on a failed write, one per tab that can have no copy.
- [x] 3. A3: `restoreFresh` (existed, no mtime: Save asks), `restoreBlocked`, the kept copy named,
      `restoreRecovery` refuses a tab with a load error.
- [x] 4. B3: `dirtyUnder`, `dirtyDeleteText`, `treeDeleteDialog` (VS Code's wording, Cancel selected).
- [x] 5. B4: `copyGen`, `sessionGen`, `Gen.mutate`, `Target.reaches` / `minReachPct`, planted writer
      bugs in `Runner.selftest`. Reach at seed 7: 0 → 998 (49 %) and 0 → 1052 (52 %); 100,000 inputs
      each: 50 % and 52 %, no failure.
- [x] 6. A13 (`c/ideil_term.c`: beside, flush, rename; still 99 lines), A12 (`Recovery.readCopy`
      header first; 200 × 1 MiB copies of another root: 839-908 → 298-401 ms to the first frame, load
      23-25), B5 (`Backup.fits`, the contract, the oracle).
- [x] 7. Tests: `LeanTests/UnsavedWork.lean` (39 checks, `IDEIL_UNSAVED_ONLY=1`),
      `tests/pty/test_unsaved_work.py` (8 tests), `tests/gui/t1b.sh hotexit-quit` (two new scripts),
      the fuzz targets; BUGS rows, PURITY row and the Non-Lean chapter, decision file.
- [x] 8. Main merged (`9511aa0f`; BUGS kept both sides; the root and manual `leantex` checkouts
      replaced by copies of the main checkout's, at the new pin `c2a35fad`), rebuilt `--wfail` with
      every executable touched, own tests and static checks again (all pass).

## Test evidence (what each new test catches)

- `test_unwritable_recovery_folder`, `test_file_at_the_recovery_folders_name`,
  `test_name_that_cannot_name_a_copy`, `test_text_over_the_copy_limit`: a quit that exits without a
  question while the text is in no copy (A2).
- `test_restore_over_an_unreadable_file_asks_before_saving`: a save over a newer unreadable file
  without the question (A3 branch 1). `test_restore_into_a_tab_that_cannot_load_keeps_the_copy`: the
  copy applied to a tab that cannot be saved and then removed (A3 branch 2).
- `test_delete_with_unsaved_changes_asks`: the plain delete question for a dirty file (B3).
- `test_crash_handler_replaces_the_copy_whole`: the copy rewritten in place by the crash handler
  (A13: the inode stays the same).
- `UnsavedWork` `quit:` / `restore:` / `delete:` / `shell:` / `load:`: the same at the reducer and the
  shell (a failing write by `TestHooks.durableStandIn`), and a start reading other roots' texts (A12).
- Fuzz: the 35 % floor fails the old generators (0 %); the self-test's planted writer bugs were
  missed by the old generators (the verifier's `Planted.lean`).

## State

Done; handed back for landing.

## Docs to write

- Guide, Files ▸ Quitting (`manual/Manual/Guide/Files.lean`): a quit (Cmd-Q, the menu, the close
  button, a quit request from macOS, Ctrl-Q in the terminal) skips the question only for unsaved
  buffers whose current text is in a recovery copy written and read back; for any other unsaved tab
  it asks with the quit dialog "No recovery copy could be written for a.lean." + the reason + "Your
  changes will be lost if you don't save them." (Save All / Discard / Cancel; Cmd-Q again discards,
  Cmd-S saves all). Discard keeps the other tabs' copies. When copies cannot be written at all (the
  folder cannot be written, a full disk) the quit asks about every unsaved tab as with recovery off.
  The scratchpad's input is not asked about.
- Guide, Files ▸ Recovery of Unsaved Changes: the messages `Recovery copies cannot be written (why);
  a quit asks before discarding unsaved changes` (once) and `No recovery copy of <tab>: <why>; a quit
  asks before discarding its changes` (a name or path that cannot name a copy, a text over 128 MiB, a
  file that could not be read); a restored copy of a file that no longer reads as text: notice "the
  file on disk can no longer be read as text (a save asks before overwriting it)", Save asks
  Overwrite / Revert / Cancel; started on such a file, the copy is kept and named ("the recovery copy
  of a.lean is kept, not restored ..."), File ▸ Restore from Recovery Copy refuses that tab.
- Guide, Explorer ▸ Delete (`Files.lean` or the Explorer section; `CommandReference.lean` if it
  describes the dialog): with unsaved tabs under the file or folder, VS Code's question "You are
  deleting a.lean with unsaved changes. Do you want to continue?" / folder "You are deleting a folder
  d with unsaved changes in N files. Do you want to continue?", detail "Your changes will be lost if
  you don't save them.", Move to Trash (or Delete) / Cancel, Cancel selected; it is the only question.
- Architecture, Shell (`manual/Manual/Architecture/UiShell.lean`): copy writes record their outcome
  (`Files.copyOutcomes`, `copyReports`, `CopyResult`), read the copy back (`Recovery.writeChecked`);
  `Cmd.quit` with `quitKeeps` runs `Files.quitKeeping` (write, wait, `uncopied`, then quit or
  `State.uncopiedQuit`); `State.backupsOn` = copies can be written now (start probe `Recovery.probe`,
  then each write via `noteCopyResults`), `State.recoveryOn` = copies kept at all (restore at start
  and Open Folder); `State.quitUncopiedAsked`; `keepCopies` moved from `Loop` to `Files`.
- Architecture, Project (`manual/Manual/Architecture/Project.lean`): `Recovery.loadFor` reads a copy's
  header first (`Recovery.readCopy`, `readHead`, `Backup.headerRoot`) and only the opened root's copies
  in full; `Backup.fits` and the encode/decode contract; the terminal crash handler writes
  `<copy>.crash.tmp` and renames it over the copy.
- Architecture, testing / fuzzing chapter: `Target.reaches`, `Target.minReachPct` (a run fails below
  the floor), `Gen.mutate`; `recovery-copy` and `settings-session` generators (`copyGen`,
  `sessionGen`) and their reach (about half of the inputs); the self-test's planted copy and session
  writer bugs.
- FEATURES rows: "A quit asks about unsaved tabs whose text is in no recovery copy"
  (`test_unsaved_work.py` quit tests, `UnsavedWork` `quit:`/`shell:`, `t1b.sh hotexit-quit`);
  "Restoring a copy of a file that no longer reads as text never overwrites or loses it"
  (`test_unsaved_work.py` restore tests); "Explorer delete with unsaved changes asks as VS Code"
  (`test_unsaved_work.py::test_delete_with_unsaved_changes_asks`, `UnsavedWork` `delete:`).
- Manual text made wrong: `Guide/Files.lean` and `Architecture/UiShell.lean` where they say the quit
  quits at once whenever copies are kept, or that the close button never waits on a dialog (now: it
  asks when a tab has no copy); wherever `backupsOn` is described as fixed at start; the TR15 decision
  file's "Quitting" and "The close button" paragraphs (history; now refined by this package's
  decision file). API pages for `RunTreeOps` (`pathUnder` moved up, `dirtyUnder`, `dirtyDeleteText`),
  `RunBackup`, `RunCore` (`uncopiedQuit`), `App/Files`, `Project/Recovery`, `BackupText`,
  `Fuzz/Harness`, `Fuzz/Runner`, `Fuzz/Project` need regenerating (`api-coverage.sh --update`).
- Screenshots: none changed (no golden scene shows these dialogs).
