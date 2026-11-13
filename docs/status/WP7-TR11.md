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

- [x] 1. package and theorems (`4d688493`; tree mirrored in `e0023eea`): `proofs/IdeilProofs/Core/Undo.lean`,
      `Core/Buffer.lean`, `Project/Serve.lean`; all eight build unchanged against main
- [x] 2. checker `proofs/ProofsCheck.lean` (`57f63059`): axioms of every declaration, docstrings, titles;
      writes the chapter and `manual/proved.tsv`; a hash of what the chapter shows
- [x] 3. `scripts/proofs-check.sh` and the self-test on `tests/fixtures/proofs/ProofsPlanted/*` (clean,
      sorry, axiom, native_decide, undocumented, untitled; `sorryAx` on the list still refused): all ok.
      A `sorry` planted in `proofs/IdeilProofs/` fails the gate at the build (`--wfail`), and the check
      alone names `sorryAx`
- [x] 4. `qa.sh` stage `proofs` in its own marked block (`d1d0109b`)
- [x] 5. manual requires `../proofs`; chapter in `Manual.lean`'s list (`a272a6d1`); API line (`e6f74fe6`)
- [x] 6. STYLE "Pure code" and "Proofs", PURITY rows (TR11 block), style-enforced `proofs/`, Testing
      chapter, decision file `docs/decisions/WP7-TR11-proofs-package.md`
- [x] 7. Gate. `qa.sh --quick` at `e9594057`+status: every stage ok except `engine-unit` and `pty`,
      both timeouts (exit 124) at load average 75-84 with 15-20 agents running; this branch changes no
      app, test or engine code. `engine-unit` re-run alone at load 79: 350 passed, 4 failed, all four
      `B6 evalScratch` with "file still elaborating, try again" (the worker not done under load).
      `proofs`, `docs` (chapter and links resolve), `api`, `purity`, `style`, `doc-check`, `brand` ok.
      Main (`84f44692`) merged without conflicts; `lake build --wfail` and the three test executables
      built; `proofs-check.sh` PASS; NonLean chapter regenerated (unchanged); `api-coverage.sh`,
      `docs-build.sh` re-run after the merge: both PASS (370 pages; the chapter's three pages show each
      statement and docstring; the Undo API page links its section)

Not run: `accept.sh` (end-of-round batch), the golden suite.
