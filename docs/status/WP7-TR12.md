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
- [ ] 3. proofs, file by file (order: TrustPolicy, WebPolicy, Screen, Invisible, Recovery, Git,
      Workspace, Serve, ColorQuery, BackupText, Library, RunBlueprintFresh, BlueprintAnchors,
      OwnSource, Tree, ThemeFile, Ignore)
- [ ] 4. chapter, API pages, SECURITY.md cells, BUGS / decision file if needed
- [ ] 5. light gate, main merged

## Unproved (reasons)

- `WebLocation.shown` / `decodePart`: a `while` scanner (`Loop.forIn` is `partial`).
- `Rt.IO.removeAll`: `partial` (FX5's delete rule).
- `BlueprintAnchors.resolveSource`, `within`, `Trust.canonical`: `IO` loops over listings.
- `Url.percentDecode` (so the encode / decode round trip): a `while` loop.
- `SharedRuntime.verify` (EN9), `latexBlueprintAt?` (BP7): `IO`.
- the chokepoint (every subprocess start calls `allowed`): code structure in `IO`.
