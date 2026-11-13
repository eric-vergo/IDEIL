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

- [ ] 1. Toolchain
- [ ] 2. Fixture
- [ ] 3. Probe
- [ ] 4. Decision file
- [ ] 5. Gate and merge
