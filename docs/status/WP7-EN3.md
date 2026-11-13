# WP7-EN3 status: navigation and completion over the external engine (lean-beam and plain `lean --server`)

Branch `wt-en3` in `/Users/eric/Github/IDEIL-wt-en3`, from `64275a53` (main with EN2). Model: Opus.
Specification: the task brief (PLAN-7 EN3 block, the owner's decision 75: both routes), EN1's
contract (`docs/decisions/WP7-EN1-lean-beam.md` section 7), EN2's notes.

## Plan

1. `Ideil/Engine/External/Nav.lean` (both routes): hover, definition, references (in-file and
   every file), completion (+ resolve), rename, code actions (+ resolve), semantic tokens (the
   server's legend); a method the server lacks (-32601) switches its feature off with a one-time
   note; `Ideil/Engine/External/Limits.lean`: every "not available" message in one place (EN4).
2. `Ideil/Engine/Beam.lean`: goalsAfter (removed marks), todo + runAt (`Try exact? here`), runAt
   (scratchpad).
3. Bridge: the external engine's requests go through `startNav` (Poll's "not available" branch
   removed); references from the server on the external engine; the unavailable messages. UI
   refusals of the external engine for rename, auto completion and Open Documentation removed.
4. Tests: unit (converters, a fake server for -32601), engine rows on beam436, oldtc (4.34.1),
   oldtc48 (4.8.0); GUI scripts per route (hidden instance).
5. Docs: decision file, FEATURES, Engine chapter, guide, BUGS; api coverage; gate; main merged.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned.
- [x] 1-2. Nav, Limits, Beam extras, `Engine.projectReferencesAt`, wired in `Project.createExternal`
      (also the loose-file path); builds.
- [x] 3. Bridge: external requests through `startNav` (Poll's branch removed), server references
      (`projectReferencesAt`, `serverRefsOf`), `unavailableUpdate`; UI refusals removed in
      `RunNav.autoCompleteOk`, `RunNav.renameCmd`, `RunDocs.openDocs`.
- [x] 4a. `LeanTests/ExternalNav.lean`: quick checks (`--external` 80/0) and the probe
      `--external-nav`; engine lanes (EN3 block of `tests/engine/run.sh`): beam436 27/0,
      oldtclsp 28/0, oldtc48 23/0, oldtc43 (new: 4.3.0 lacks rename) 9/0.
- [x] 4b. Scenario 45 rewritten (navigation over the external engine, IDEiL's own server for a loose
      file): OK in 8.7 s. `IDEIL_TEST_ENGINES=external tests/pty/test_engine_ui.py` 8 OK.
      `ideil-gui-test` 3767/0, `ideil-test` 1073/0.
- [x] 4c. GUI scripts `tests/gui/nav_external_{beam,plain}.txt` (hidden instances, `expect` steps),
      flow `nav_external` in `scripts/gui-smoke.sh`: both pass; shots read (hover, references in
      two files, quick fix, completion with types).
- [x] 5. Docs: `docs/decisions/WP7-EN3-navigation.md`, Engine chapter (Navigation over the Language
      Server), guide (Engines table), troubleshooting, FEATURES (EN3 block), coverage, PURITY
      functions, API pages, NonLean chapter.
- [x] 6a. Quick gate (slot held, load 11-21): first run failed in this package's files (purity:
      raw `IO.FS` in Nav; style: two manual lines; docs: a `{name}` on a namespace and the new
      modules unnamed in the chapter), fixed; second run only `api` (pages stale after the fix);
      third: `QA PASS (quick, 247s)`. engine-unit timed out once under load in the second run and
      passed alone (463/0).
- [x] 6b. Main `77b6adf5` merged (`2443a1d1`), no conflicts; overlap with this package only in
      `docs/FEATURES.md` (ledger). Purity chapter and API pages regenerated (unchanged). Build
      `--wfail` with every executable: ok. Own tests after the merge: `--external` 80/0, lanes
      beam436 27/0, oldtclsp 28/0, oldtc48 23/0, oldtc43 9/0, scenario 45 OK, gui-smoke flow
      `nav_external` exit 0, `ideil-gui-test` 3947/0, `ideil-test` 1073/0 (one check failed once
      under load, passed on the re-run). Quick gate not repeated (no code overlap).

Scratch removed at the end except the logs `/tmp/en3-qa{1,2,3}.log`, `/tmp/en3-lane*-*.log`,
`/tmp/en3-docs.log`.
