# WP7-TR10 status: the fuzz stage (HARDENING H3)

Branch `wt-tr10` in `../IDEIL-wt-tr10`, from `e5c2be6d`. Model: Opus.

## Plan

1. Harness `LeanTests/Fuzz/Harness.lean`: xorshift generator, byte-string inputs (grammar-biased
   alphabets; structured inputs read from a byte-driven choice reader), oracles `ByteArray → Option
   String`, Lean panics caught per input (stderr redirected to a buffer), shrinking (chunk deletion,
   byte simplification), failing inputs written as `tests/fixtures/fuzz/<target>/<hash>.bin`.
2. Targets per parser (HARDENING §1 table and the parsers merged packages added or changed: TR2's
   glob, TR3's `WebPolicy`, TR4's `LineCut` / `Recovery.fileName` / LSP body cap, FE5's `Wheel`).
3. Executable `ideil-fuzz` (`LeanTests/FuzzMain.lean`): fixed seed and count, `--replay`,
   `--selftest` (planted bugs found and shrunk; a planted panic caught), `--long` random seeds.
4. `fuzz` stage in `scripts/qa.sh` (own marked block); `scripts/fuzz-long.sh` for the long run.
5. Defects found: BUGS rows (fixed here only in files this package owns).
6. Docs (HARDENING, architecture chapter on testing, PURITY, decision file), gates, main merged.

## Steps

- [ ] 1. Harness
- [ ] 2. Targets
- [ ] 3. Executable and self-test
- [ ] 4. qa stage, long-run script
- [ ] 5. Findings
- [ ] 6. Docs, gates, merge
