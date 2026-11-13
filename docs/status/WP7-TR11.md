# WP7-TR11 status: the `proofs/` package, its `qa.sh` stage, the axiom allow-list, "Proved properties"

Branch `wt-tr11` in `../IDEIL-wt-tr11`, from `e5c2be6d`. Model: Opus.

## Plan

1. `proofs/` at the repository root: its own Lake package (`require ideil from ".."`), library
   `IdeilProofs` built from every file under `proofs/IdeilProofs/` (a glob: a tranche only adds
   files); the spike's eight theorems moved in, one file per area (undo, buffer, site server).
2. `ideil-proofs-check` (Lean, in the package): imports every proofs module, `collectAxioms` of every
   declaration against the allow-list (`propext`, `Classical.choice`, `Quot.sound`; `sorryAx` never),
   a docstring on every theorem, and writes the generated chapter and the module index.
3. `scripts/proofs-check.sh`: build `--wfail`, check, compare the generated files (or `--update`),
   `--selftest` (planted `sorry`, planted axiom, planted `native_decide`, undocumented theorem).
4. `qa.sh` stage `proofs` (own marked block, after the build stages, before the parallel ones).
5. The manual: generated chapter "Proved properties" through the chapter list; one line on each
   module's API page that a theorem is about (`scripts/api-coverage.sh` reads the index).
6. `docs/STYLE.md` rule for new pure code; ledger rows; decision file; docs.
7. Gate: build, own tests, `qa.sh --quick`; main merged.

## Steps

- [ ] 1. package and theorems
- [ ] 2. checker
- [ ] 3. script, self-test
- [ ] 4. qa stage
- [ ] 5. manual chapter, API line
- [ ] 6. docs, ledgers
- [ ] 7. gate, merge
