# WP7-TR8 status: every suite migrated to workspace trust; marker fixtures; trust switched on

Branch `wt-tr8` in `../IDEIL-wt-tr8`, from `56e9ebcc`. Model: Opus.

## Plan

1. The harness's trust, in one place per language: `scripts/home-isolate.sh` (every shell entry
   point that launches IDEiL or a test executable already sources it) and
   `scripts/home_isolate.py` (the pty harness, the scenario runner) write a per-run trust file
   naming the fixture roots (`/tmp`, `$TMPDIR`, the checkout) and export `IDEIL_TRUST` to it
   unless the caller set it; `open -n` gets it through `IDEIL_OPEN_ISOLATE`. The Lean test mains
   set `Trust.override` to such a file (`LeanTests/Support`).
2. A check that every suite goes through it (`scripts/trust-suites-check.py`, a `qa.sh` stage):
   the count of suites migrated equals the count of suites.
3. Fixtures: `t1b.sh` flow `trust-fsmonitor` (a repository whose `core.fsmonitor` writes a
   marker); `accept.sh` rows for the marker and `core.fsmonitor` fixtures.
4. Docs: QA-GUI (how a test is trusted, how it asks for a restricted folder), guide, architecture,
   decision file, FEATURES, PURITY.
5. Quick gate with trust on; then the switch (`Trust.onByDefault := true`) as the last commit;
   main merged.

## Steps

- [x] 1. Harness trust (`home-isolate.sh`, `home_isolate.py`, `trustFixtureRoots` in the Unit, Gui
      and Engine mains; `monkey.mjs` refuses without `IDEIL_TRUST`)
- [x] 2. Suite check: `trust-suites: PASS (30 of 30 suites through the trust set-up)` (21 launching
      scripts, 9 Lean test mains); self-test plants one unmigrated script and main
- [x] 3. Fixtures: `t1b.sh trust-fsmonitor` PASS (restricted: no git call, no monitor; trusted: 8
      git calls, no monitor); `accept.sh` rows `trust-marker`, `trust-fsmonitor` (not run: end batch)
- [x] 4. Docs: decision file, QA-GUI, FEATURES, PURITY + Non-Lean chapter, guide (Environment),
      architecture (Project)
- [x] 5. Gate with trust on. First run found QA10-TR801 (a new file's trust path kept `/tmp`
      unresolved: 15 pty failures); fixed with a test that fails on the parent. Main (TR14, EN5b)
      merged. `qa.sh --quick` with trust on: QA PASS (pty 254 tests OK, gui-test 3570, unit 1073,
      engine-unit 401 on its retry). Then the switch commit.

Not run (end-of-round batch): `accept.sh` (its new rows included), the golden suite, `gui-smoke.sh`
in full, `mac-smoke.sh`.
