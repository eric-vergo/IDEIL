# WP7-FX-BP status: fixes from the Blueprint review

Worktree `../IDEIL-wt-fx-bp`, branch `wt-fx-bp` (from `9511aa0f`). Spec: the task brief (the
review RV-BP's findings on IDEiL's side: B5, A1, A3, a content policy for served pages, the minor
findings). Preconditions BP5, BP4c, BP7, TR12: all in `/tmp/ideil-merged/`. Scratch `/tmp/fx-bp-*`,
the Rokicki copy `/tmp/rok5-fx-bp`.

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake` cloned; `proofs/.lake/packages/leantex`
      cloned from the main checkout and checked out at the pinned `c2a35fad`.
- [x] 1. Reproductions (before any change, the worktree's build of `9511aa0f`):
      - B5: `/tmp/rok5-fx-bp`, `ideil-engine --code-site` (the project's own `vbp`): "Proved";
        `Comparator/Challenge.lean` edited to `theorem rho_irrational : ¬ Irrational rho`, `lake
        build` (default targets), generated again: the card shows `¬ Irrational rho` with
        "Proved".
      - Content policy, measured in IDEiL's web view (hidden instance, `Open URL in Web View` on a
        scratch server): see the decision file.
- [ ] 2. A1: one project root for the generated site.
- [ ] 3. B5: the challenge built before the generator; "not compared" otherwise.
- [ ] 4. A3: the record covers the statements' sources and the generator.
- [ ] 5. The content policy in the site server; tests; the site flows.
- [ ] 6. The minor findings.
- [ ] 7. Light gate; main merged.

## Docs to write

(filled in as the steps land)
