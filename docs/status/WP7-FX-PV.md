# WP7-FX-PV status: fixes from the provenance, Library and disk-image review (RV-PV)

Branch `wt-fx-pv` in `../IDEIL-wt-fx-pv`, from `7cd3723f`. Model: Opus. Preconditions PV4, LB3, DM1,
PV1: merged (`/tmp/ideil-merged/`). Source: the review RV-PV (`/tmp/ideil-review/RV-PV-result.json`,
`RV-PV-AB.md`, `RV-PV-verdicts.md`), findings AB1 (confirmed by running) to AB9 (minor, unverified).

## Steps

- [x] 0. Worktree, symlinks, APFS clones of `.lake` and `manual/.lake`; the build is current.
- [x] 1. AB1 reproduced (main's `ideil`: `IDEiL.app/`, `/.`, `//`, `.` inside the app: exit 0,
      "Terminal editor absent"). `BuildVerify.check` takes the app's real path once (a link: the
      app it points to, named in the report), the editor beside that. verify-build.sh +7 checks,
      BuildVerifyTests +5. Folder argument one step wider: `LeanTests/FolderArg.lean` (15 checks:
      `DIR/`, `DIR/.`, `DIR//`, `DIR/./`, `./DIR`, `./DIR/`, plain and Lake folder, Sub/.):
      nothing differs (rootOfDir normalises; every key derives from that root).
- [x] 2. AB2 reproduced (main's `ideil`: "uncaught exception: permission denied"). `check` and the
      new `BuildVerify.job` (shell and CLI) never throw; errors on one line. Tests: verify-build.sh
      (mode 000 folder in the manual), BuildVerifyTests (check, job, a throwing locator).
- [x] 3. AB3: `recordValueOk`, `commitOk`, `recordSafe` on write and read, first line of a key
      counts; lean-toolchain and the record read with `readControlText`. LeanTests.Library `record`
      (the reviewer's scenario through a real `file://` Get), fuzz target `library-record`.
- [x] 4. AB4: `partialId?`, `running`, owner file `.git/ideil-library-owner`, `sweepPartials` at
      scan (`scanDir`) and fetch start, `stopAll` from the quit command. LeanTests.Library
      `partials`. walk-check site registered.
- [x] 5. AB5: dialogs worded by `State.trashOn` (VS Code's words; Cancel selected); trust dropped
      after the move (`trustRecorded` checks the exact record); true failure messages. Reducer
      checks, `trustAfterMove`, the `library` flow (IDEIL_TRASH=off: Delete, irreversible) PASS.
- [x] 6. AB6 reproduced (AttributeError); also a bytes key in a property list broke the digest
      (TypeError, found by the new mutations). Fixed; dmg_layout_test `wrong_shapes`, crafted
      retype, mutations rename/retype records and check the CLI statuses: 12/0 (`--no-image`);
      against main's reader: 3 cases fail.
- [ ] 7. AB7: the checked excerpt's staleness test against the current range.
- [x] 8. AB8: `findSpec?` by `List.range`/`find?` (`occursAt`), planted fault check; `walk`
      `termination_by maxWalkDepth - depth`; `sizeOf` structural on depth; `for h : i in` access.
- [x] 9. AB9: `Git.filterReadArgs`, `filtersOf?`, `guardedArgv` (runner parameter) used by
      `Git.git` and `Library.guardedGit`; `filterRead` checks (a config git cannot read refuses both).
- [ ] 10. Light gate, main merged, re-run.

## Notes

- `scripts/walk-check.py` fails on main already (ElanToolchain `installedIn` / `forDirIn`), not
  this package's; this package's site is registered.
- The tests' quit check cannot keep git itself running at the moment of `stopAll` (a local fetch
  is too quick); the process-tree kill on cancel is covered by `runGit`'s existing cancel checks.

## Docs to write
