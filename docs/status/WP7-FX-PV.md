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
- [x] 7. AB7: `declCommand` compares the command with the source at the range Lean records now
      (of the name, its owner or a name its command defines), exactly (`commandMatches`: blank
      lines and line comments before it only), and fails when no range is known. RoleChecks:
      guards (the grown-at-end case) and `staleOnRealData` on Buffer's real JSON; elaborated:
      exactly the six expected errors. Planted run in a scratch APFS copy of the worktree: the
      JSON's `OwnSource.relOk` command cut by its last line, range a line shorter; with this
      check the Docs chapter fails "older than Ideil/Project/OwnSource.lean"; with main's
      `Excerpt.lean`/`Checks.lean` the same chapter built.
- [x] 8. AB8: `findSpec?` by `List.range`/`find?` (`occursAt`), planted fault check; `walk`
      `termination_by maxWalkDepth - depth`; `sizeOf` structural on depth; `for h : i in` access.
- [x] 9. AB9: `Git.filterReadArgs`, `filtersOf?`, `guardedArgv` (runner parameter) used by
      `Git.git` and `Library.guardedGit`; `filterRead` checks (a config git cannot read refuses both).
- [x] 10. Light gate; main (`f5a895b5`) merged (`02d7a589`; BUGS.md both sides kept; LeAnTeX
      clones replaced by main's at the new pin `856cb93b`); rebuilt and re-run (see below).
- [x] 11. The whole manual on the merged head (`scripts/docs-build.sh`, gate slot 2, log
      `/tmp/fx-pv-docs-build.log`): highlighted sources, the manual's Lake build and
      `ideil-manual --output _out` (364 s) built; role checks 6 broken uses, 6 errors, each as
      expected; docs-ratchet PASS. The script ends FAIL only in docs-coverage, for three modules
      of other packages that no Architecture chapter names yet (`Ideil.Core.JsonDepth`,
      `Ideil.Project.JsonCap`, `IdeilGui.MaskStore`): the documentation package's.

## Notes

- `scripts/walk-check.py` fails on main already (ElanToolchain `installedIn` / `forDirIn`), not
  this package's; this package's site is registered.
- The tests' quit check cannot keep git itself running at the moment of `stopAll` (a local fetch
  is too quick); the process-tree kill on cancel is covered by `runGit`'s existing cancel checks.

## Gate (light), after the merge

- Build: `lake build --wfail` (default targets) and `ideil ideil-gui ideil-test ideil-gui-test
  ideil-engine-test ideil-engine ideil-fuzz ideil-product ideil-gui-product`: green.
- Stub units BuildVerifyTests 57, FolderArg 15, Library 70, LibraryPointer 2, DocsBooks 23,
  RepoHardening 26, WorkspaceTrust 37: 230/0. Unit suite 1082/0. Fuzz `build-manifest`,
  `build-normalise`, `library-record`: PASS. `tests/build/verify-build.sh` PASS.
  `tests/build/dmg_layout_test.py --no-image` 12/0. pty `test_verify_build.py` 3 OK.
  `tests/gui/t1b.sh <out> library` PASS (before the merge also every default t1b flow, by an
  out-dir slip: PASS). `manual/tests/RoleChecks.lean`: the six expected errors only.
- Static: style, brand, purity, layer, local_headers, trust-suites, toolchain-suites PASS;
  walk-check fails only on main's ElanToolchain entries.

## Docs to write

- Guide (`manual/Manual/Guide/Lean.lean` lines 343-344, the Library): Update and Remove now say
  what happens to the copy. With a Trash: Update "The current copy goes to the Trash; you can
  restore it from there, with any changes you made in it."; Remove "Are you sure you want to
  delete '<id>' and its contents?" / "You can restore this folder from the Trash, with any changes
  you made in it." with **Move to Trash**. Without a Trash (`IDEIL_TRASH=off`): Update "…is then
  permanently deleted. This action is irreversible!"; Remove "…permanently delete '<id>' and its
  contents?" / "This action is irreversible! …" with **Delete**. Both: "IDEiL also forgets that
  you trusted it." Cancel selected. The trust record is dropped only after the copy has gone.
- Guide (the Library): a download interrupted by a quit or a crash leaves no hidden folder: Quit
  cancels a running download (git and its children end); the next scan or Get removes a partial
  folder `.<id>.partial-<digits>` that no running download owns.
- Command reference / This Build page (`manual/Manual/ThisBuild.lean` around line 96):
  `ideil --verify-build PATH` accepts `IDEiL.app/`, `IDEiL.app/.`, `.` inside the app and a
  symbolic link to the app; the app checked is the real path, named on the `App:` line, and the
  terminal editor is looked for beside it. A failure while reading (a folder that cannot be listed)
  is "This build could not be verified: <reason>", exit 1, never an exception; the dialog shows it
  the same way.
- Architecture, Docs chapter (`manual/Manual/Architecture/Docs.lean` line 79): the excerpt check
  now compares the command with the file's text at the range Lean records now
  (`Lean.findDeclarationRanges?` of the name, its owner or a name its command defines), exactly
  (only blank lines and line comments may precede), and fails when Lean records no range; the
  pure part is `commandMatches` (`matchesSource` is gone).
- Architecture (Library / project chapter): `Library.recordSafe` (record values validated on write
  and read: commit 40 hex digits, no control, bidirectional or invisible characters, first line of
  a key counts); `lean-toolchain` and the record read with `Rt.IO.readControlText`; partial
  folders: `partialId?`, `running`, owner file `.git/ideil-library-owner`, `sweepPartials`
  (scan via `scanDir`, fetch start), `stopAll` (the quit command); the trust record dropped after
  the move (`trustRecorded`).
- Architecture (git calls): one filter read for every IDEiL git call: `Git.filterReadArgs`,
  `Git.filtersOf?` (exit 0 entries, 1 none, else failure), `Git.guardedArgv` with the runner as a
  parameter, used by `Git.git` and `Library.guardedGit`; no call unless the read succeeded.
- Architecture (Verify This Build): `BuildVerify.check` (real path once, then `checkReal`; never
  throws), `BuildVerify.job` (shell job and command line), `oneLine`; `walk` is a terminating
  definition (`termination_by maxWalkDepth - depth`), `findSpec?` by `List.range`/`find?`
  (`occursAt`).
- Testing chapter (`manual/Manual/Architecture/Testing.lean`, fuzz targets): new target
  `library-record` (the Library's record: values within their rules, five lines, a round trip).
- API pages: new public declarations `BuildVerify.checkReal`, `job`, `oneLine`, `occursAt`;
  `Library.recordValueOk`, `commitOk`, `recordSafe`, `partialId?`, `ownerName`, `selfPid`,
  `running`, `unnamedGraceS`, `partialOwned`, `sweepPartials`, `scanDir`, `trustRecorded`,
  `stopAll`, `fetchInto.fetchIn`; `Git.filterReadArgs`, `filtersOf?`, `guardedArgv`;
  `Library.updateDialog` / `removeDialog` take `trash`. Nothing public was removed or renamed in
  `Ideil` (so `api-coverage.sh --update` was not needed).
- FEATURES rows: Verify This Build's row may add the path forms and the error-as-report
  (tests: `BuildVerify: PV4 a changed terminal editor is reported with the app named IDEiL.app/`,
  `BuildVerify: PV4 a manual folder that cannot be read: the job's report says why`,
  `tests/build/verify-build.sh`); the Library rows may add the Trash wording (`Library: Library
  Remove, no Trash: VS Code's permanent delete, irreversible, Cancel selected`), the partial-folder
  sweep (`Library: Library partial: the next scan removes partial folders no running fetch owns`),
  quit during a download (`Library: Library quit during a fetch: cancelled, no partial folder, no
  git process left`) and the record's rules (`Library: Library record: a lean-toolchain with a
  commit line keeps the fetched commit`). The cited check `Library: LB3 Remove: asks first; the
  folder to the Trash; the row is Get again` still exists (it now runs with a Trash).
- The flow `tests/gui/t1b_library.txt` now expects Remove's button **Delete** (it runs with
  `IDEIL_TRASH=off`); no screenshot shows the Library dialogs as far as found.
