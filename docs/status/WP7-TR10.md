# WP7-TR10 status: the fuzz stage (HARDENING H3)

Branch `wt-tr10` in `../IDEIL-wt-tr10`, from `e5c2be6d`. Model: Opus.

## Plan

1. Harness `LeanTests/Fuzz/Harness.lean`: xorshift generator, byte-string inputs (grammar-biased
   alphabets; structured inputs read from a byte-driven choice reader), oracles, Lean panics caught
   per input (stderr redirected to a buffer), shrinking, failing inputs written as
   `tests/fixtures/fuzz/<target>/<hash>.bin`; known-open defects marked.
2. Targets per parser (HARDENING §1 table and the parsers merged packages added or changed: TR2's
   glob, TR3's `WebPolicy`, TR4's `LineCut` / `Recovery.fileName` / LSP body cap, FE5's `Wheel`).
3. Executable `ideil-fuzz` (`LeanTests/FuzzMain.lean`): fixed seed and count, replay, self-test
   (planted bugs found and shrunk; a planted panic caught), extreme inputs, `--long`.
4. `fuzz` stage in `scripts/qa.sh` (own marked block); `scripts/fuzz-long.sh`.
5. Defects found: BUGS rows; not fixed here (outside this package's files).
6. Docs (HARDENING, Testing chapter, PURITY, decision file), gates, main merged.

## Steps

- [x] 1. Harness, runner, self-test (`LeanTests/Fuzz/Harness.lean`, `Runner.lean`)
- [x] 2. Targets: `Text` (lexers, Lean rescan, math scan, TeX, Markdown), `Term` (VT chunks and
      shape, input decoder), `Net` (percent coding, both decoders, server path / range / request /
      host / token, web jumps and site pages, web gate, toolbar location), `Project` (glob, git
      status / hunks, toolchain, recovery name, build output, settings / session / theme, image
      probe, diff), `Streams` (LineCut, LSP frames, worker lines, import key), `Regex` (bounds,
      set-based reference), `Wheel` (rows and remainder, notches); `Extreme` (21 cases)
- [x] 3. Executable `ideil-fuzz`; lakefile block (`lean_exe`, `lean_lib FuzzTests`)
- [x] 4. `qa.sh` block (`fuzz-build`, `fuzz`); `scripts/fuzz-long.sh` + ledger row + chapter
- [x] 5. Findings QA10-TR10-01 (LSP reader, open case stored), -02 (Markdown inline quadratic),
      -03 (TeX approximation quadratic); BUGS rows, HARDENING §2.1; 17 seeded regression cases
- [x] 6. Docs: Testing chapter "Fuzzing", HARDENING, decision `docs/decisions/WP7-TR10-fuzz.md`
- [x] 7. `qa.sh --quick` (twice, before and after merging main `84f44692`+ at `727b989e`); main
      merged; `lake build --wfail` and the test executables rebuilt; `ideil-fuzz` FUZZ PASS again

## Evidence so far

- Stage-equivalent run (`ideil-fuzz --seed 7 --count 2000`): 35 targets, about 64,000 inputs,
  replay 17 cases + 1 open, self-test ok, extremes ok, FUZZ PASS (about 12 s at load average 60).
- Self-test: planted range off-by-one found and shrunk to a 3-byte 1-minimal input; planted
  encoder bug shrunk to `"%"`; planted panic caught and shrunk to `"#"`; written cases replayed.
- Long run (`--long 900 --count 3000`, scale 4): 21 rounds at random seeds, 2,283,750 inputs,
  FUZZ PASS (no failure beyond the known open one).
- First `qa.sh --quick` (load average about 80): fuzz=ok (13.2 s), every gate ok; unit, gui-test-home,
  engine-unit and pty failed on timing checks and timeouts under load (none touch files of this
  package).
- Second `qa.sh --quick`, after the merge (load average 70–85): fuzz=ok, proofs=ok, every gate ok;
  unit (`50k first frame < 150 ms`), gui-test (`R6M2 … under 9 ms`), engine-unit (`B6 evalScratch`
  timeouts) and pty (stage timeout) failed under load. Run again alone: `ideil-test`,
  `ideil-gui-test`, `ideil-engine-test` pass with no failed check; the
  pty suite alone (`tests/pty/run_par.py`): OK (8 skipped).

Not run (end-of-round batch, by the rules of this run): `accept.sh`, the golden suite, GUI flows.
