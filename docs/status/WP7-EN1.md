# WP7-EN1 status: 4.36 toolchain, test project and lean-beam probe

Branch `wt-en1` in `../IDEIL-wt-en1`, from `e5c2be6d`. Model: Opus.

## Plan

1. Find the newest 4.36 release that ships lean-beam; install it with `elan toolchain install` beside 4.35.0
   (never `elan default`, never an override in the owner's folders); record the download size.
2. Fixture `tests/fixtures/beam436/` made with that toolchain's `lake new` (no Mathlib): a few modules with a
   theorem, a `sorry`, an error and cross-module references.
3. Probe lean-beam on an APFS copy of the fixture under `/tmp/en1-...`: how it starts, which requests it answers,
   framing, errors, start-up and per-request latency, memory. Probe script and transcripts committed under
   `docs/research/round7/en1/`.
4. `docs/decisions/WP7-EN1-lean-beam.md`: the interface contract EN2 implements, what Beam does not answer,
   what TR5 needs. Diff of IDEiL's toolchain files (none changed).
5. Gate: `lake build --wfail`, test executables, `bash scripts/qa.sh --quick`; main merged; rebuild.

## Steps

- [x] 1. Toolchain `leanprover/lean4:v4.36.0-rc2` installed (637,514,990-byte download, 3.0 GiB on disk);
      `~/.elan/settings.toml` unchanged
- [x] 2. Fixture `tests/fixtures/beam436/` (`066b52df`)
- [x] 3. Probe: CLI, LSP with the plugin, MCP, a killed worker; evidence committed
- [x] 4. Decision file `docs/decisions/WP7-EN1-lean-beam.md` with the timed numbers (lock held 21:38–21:41,
      load 71–101)
- [x] 5. First `qa.sh --quick` (before the merge): QA FAIL — `style` (a record id in two ledger rows, fixed in
      `0ae1c483`) and load timeouts (`unit`, `gui-test`, `gui-test-home`, `engine-unit`, `pty`, `api`, `docs`);
      each re-run alone passed (`unit` on the second try; `pty` in 1740 s, one test passed on its retry)
- [x] 6. Main (`9bc7c18c`) merged (`0d31d692`), no conflicts; chapter and api coverage unchanged
- [x] 7. `qa.sh --quick` after the merge: first at load ≈ 60 FAIL (`unit`, `gui-test`, `pty` timing / timeouts),
      then at load ≈ 30 **QA PASS** (346 s)
- [x] 8. Main moved again: `6718e57a` and then `01766ef6` merged (`231ed671`), no conflicts, chapter and api
      coverage unchanged. `qa.sh --quick` on the final head: QA FAIL with `fuzz` (target `web-location`: shown
      "/Ð%2F" for the site path "/%c3%90%2F", deterministic, seed 7; this branch changes no Lean code, so it comes
      with main) and `engine-unit` (timeout under load; 363 passed, 0 failed when run alone); everything else ok

## Scratch outside the repository

All `/tmp/en1-*` scratch (fixture copy, scratch HOME, fetched Beam docs, probe output, the linked ELAN_HOME of
the TR5 check) removed; only the last QA log is left until the hand-back. The toolchain `~/.elan/toolchains/leanprover--lean4---v4.36.0-rc2` stays (EN2, EN3, EN4, TR5 use it).
