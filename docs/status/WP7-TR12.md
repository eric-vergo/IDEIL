# WP7-TR12 status: security proof tranche

Branch `wt-tr12` in `../IDEIL-wt-tr12`, from `2744d375`. Model: Opus.

## Plan

1. Survey the security-relevant pure code; list every target statement with the definition it is about.
2. Statements first: one proofs file per IDEiL module, each statement checked against the code.
3. Proofs, each with a non-vacuity example beside the main statement.
4. Generated chapter (`scripts/proofs-check.sh --update`), API pages, SECURITY.md "Proved by" cells.
5. Light gate; main merged.

## Steps

- [x] 1. survey (targets below)
- [x] 2. statements: 16 files under `proofs/IdeilProofs/` (with `sorry`, elaborating), commit `statements`
- [x] 3. proofs: 46 new theorems in 18 files (54 in all, 19 modules), no `sorry`, the three axioms
      only; a proved example or a `#guard` beside each main statement
- [x] 4. chapter and API pages regenerated; SECURITY.md / HARDENING.md "Proved by" cells; BUGS
      QA10-TR12-01 (the check counted reserved-name lemmas; fixed in `proofs/ProofsCheck.lean`,
      fixture `tests/fixtures/proofs/ProofsPlanted/Generated.lean`); the API pages' proved line
      wraps (`scripts/api-coverage.sh`); decision file `docs/decisions/WP7-TR12-security-proofs.md`
- [x] 5a. light gate before the merge: `lake build --wfail` (844 jobs); proofs-check PASS (self-test
      7 ok); style, brand, purity, layer, local_headers, docs-coverage, api-coverage PASS; manual
      modules `Manual.ProvedProperties` and the 23 changed API pages built
- [x] 5b. main merged (`b5d88bf5`, no conflicts). LB2's mounts changed `Serve.respond`:
      `respond_reads_inside` restated over `servedRoots` (the root, or each mount's) and reproved;
      a mount `#guard` added. `lake build --wfail` (852 jobs); proofs-check PASS (54 theorems,
      845 declarations, 0 faults; self-test 7 ok); style, brand, purity, layer, local_headers,
      docs-coverage, api-coverage PASS; NonLean chapter regenerated; manual modules
      `Manual.ProvedProperties` and the 23 changed API pages built

## Unproved (reasons; the full table is in the decision file)

- `WebLocation.shown` / `decodePart`: a `while` scanner (`Loop.forIn` is `partial`).
- `Rt.IO.removeAll`: `partial` (FX5's delete rule).
- `BlueprintAnchors.resolveSource`, `within`, `Trust.canonical`: `IO` loops over listings.
- `Url.percentDecode` (so the encode / decode round trip): a `while` loop.
- `SharedRuntime.verify` (EN9), `latexBlueprintAt?` (BP7): `IO`.
- the chokepoint (every subprocess start calls `allowed`): code structure in `IO`.
