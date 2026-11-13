# WP7-TR15 status: recovery like VS Code (durable copies, automatic restore, quit without a save prompt)

Branch `wt-tr15` in `../IDEIL-wt-tr15`, from `3f84b1a8`. Model: Opus. Specification: the task brief
(no PLAN-7 block). Decision file: `docs/decisions/WP7-TR15-hot-exit.md`.

## What changed

- `c/ideil_flush.c` (new, plain C): `fcntl(F_FULLFSYNC)`, else `fsync`; behind `Rt.IO.Fd.flushToDisk`.
  `Rt.IO.writeDurable`: temporary name (0600, `O_NOFOLLOW`), flush, rename, the folder's entry flushed;
  `TestHooks.durableStandIn` stands in for a failure at each step (unit tests only, no variable).
- `Ideil/UI/BackupText.lean` (new): the copy's format (header + text), `Backup.decode` refuses damaged or
  hostile copies with one reason; `RestoreItem`.
- `Ideil/Project/Recovery.lean`: durable `write`, names of untitled and scratchpad copies, `scan`,
  `setAside` (`.bad`), `loadFor` (the copies of a root with their files on disk), `stampOf` (local time).
- `Ideil/UI/RunBackup.lean` (new): `State.applyBackups` (pure restore: places, notices, changed / gone
  files), `closeRequestQuit`; `State.quitAsks` / `quitCommand` in `RunCore.lean`; setting
  `askToSaveOnQuit` (`UIConfig`); tab mark `↺` (`EditorDoc.restored`); the notice on a tab switch.
- Shell (`App/Files.lean`, `App/Loop.lean`, `App/Jobs.lean`, `App.lean`): every unsaved buffer's copy
  (`wantedCopies`) written by the task chain 1 s after the last change (at most 3 s while typing), only
  when its source changed; hot-exit quit writes the copies and waits; Discard removes them;
  `initialState` restores; `AppJob.loadBackups` on Open Folder; the crash handler gets the header.
- Tests: `LeanTests/HotExit.lean` (61 checks), fuzz target `recovery-copy`, `tests/pty/test_hot_exit.py`
  (10), GUI flows `t1b.sh hotexit`, `hotexit-quit`; existing recovery tests moved to the new behaviour.
- VS Code observation: `tests/parity/vscode/hotexit.mjs` (session `hotexit` of `run.sh`).

## Steps

- [x] 0. Worktree; parent binaries kept in `/tmp/tr15-parent/` for the parent-commit runs
- [x] 1. Durable writes, the format, reading back
- [x] 2. Copies of every unsaved buffer by tasks; automatic restore; quit without the prompt
- [x] 3. Unit tests, fuzz target; pty tests; GUI flows; existing tests on the new behaviour
- [x] 4. Parent runs: `test_hot_exit.py` 8 of 10 fail on `3f84b1a8` (the two that pass guard unchanged
      behaviour: a tab's close asks; the setting's prompt and Discard); `t1b.sh hotexit`, `hotexit-quit` fail
- [x] 5. Measurements (timing lock, load 47-50): durable copy write 20-30 ms (1 KB and 7 MB alike: the
      flush dominates); `IDEIL_LARGE_FILE_BENCH` parent vs branch, best of three medians, 500k lines end
      3557 / 3152 µs, start 4357 / 4165 µs, middle 3509 / 3591 µs (unchanged within noise)
- [x] 6. Guide (Files: Quitting, Recovery of Unsaved Changes; Settings; Environment; Terminal), architecture
      (Shell, Project), FEATURES, coverage, BUGS, PURITY + chapter, API pages
- [ ] 7. VS Code observed (`run.sh hotexit`), decision file
- [ ] 8. Quick gate; main merged; rebuild; own tests again
