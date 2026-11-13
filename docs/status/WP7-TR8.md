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

- [ ] 1. Harness trust
- [ ] 2. Suite check
- [ ] 3. Fixtures and accept.sh rows
- [ ] 4. Docs
- [ ] 5. Gate, switch, merge
