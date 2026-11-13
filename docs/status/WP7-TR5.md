# WP7-TR5 status: tests independent of `elan default`

Branch `wt-tr5` in `../IDEIL-wt-tr5`, from `e048fb13`. Model: Opus.

## Plan

1. One central place fixes the toolchain a suite runs under: `scripts/env.sh` (sourced by
   `scripts/home-isolate.sh`, so every suite gets it) reads the checkout's `lean-toolchain` and puts that
   toolchain's own `bin` (in `$ELAN_HOME/toolchains/`) first on PATH, without asking elan; its Python twin in
   `scripts/home_isolate.py`. A helper names the directory of another toolchain, or none when it is not
   installed (a test then skips with the reason).
2. Sweep: every bare `lean`, `lake`, `elan` in the suites goes through that set-up or by full path;
   `elan toolchain list` replaced by the directory check; `lean --print-prefix` lookups replaced.
3. `scripts/toolchain-suites-check.py` (qa stage `toolchain-suites`, beside `trust-suites`) with a self-test:
   bare calls outside the set-up, bare `elan`, fixtures without a `lean-toolchain`, scripts that write a lakefile
   without one.
4. `scripts/elan-default-check.sh`: a scratch `ELAN_HOME` whose default is 4.36.0-rc2 and whose toolchains are
   links to the installed ones (read-only folder); runs `qa.sh --quick` and the engine suite under it; fails when
   anything under the real `ELAN_HOME` changed. `accept.sh` row `elan-default` (not run: end batch).
5. Docs (decision file, QA-GUI, PURITY + chapter, BUGS rows), quick gate, main merged.

## Steps

- [ ] 1. Central toolchain set-up
- [ ] 2. Sweep
- [ ] 3. Check + qa stage
- [ ] 4. elan-default-check.sh + accept row; the proof run
- [ ] 5. Docs, gate, merge
