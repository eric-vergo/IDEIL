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
- [x] 2. A1: `AutoBlueprint.projectRoot`, used by `run`, `CodeSite.folderIn` / `folder?`,
      `existing?`, `check` (keys, inputs) and `generate`. Stub test `CodeSiteUi` `nested` (a copy of
      `tests/fixtures/nestedpkg` opened at `Sub/`: one root and one cache folder, fresh, then stale
      after the workspace's module is rebuilt; it would catch the folder and the keys of the open
      folder being used).
- [x] 3. B5: `CodeSite.buildChallenge` before the extraction and the generator; `--no-comparator`
      and `notComparedHtml` when it does not build. Engine lane `--auto-blueprint` section
      `challenge` (fixture `tests/fixtures/codesite-challenge`, challenge library not a default
      target, stand-in generator: the edited challenge is rebuilt before the generator compares
      it; a broken one is not compared and the page says why; restricted builds nothing); stub
      `CodeSiteUi` `notCompared`. On the Rokicki copy with the project's own `vbp`: the negated
      statement now shows "Statement differs"; a statement that does not elaborate shows "Not
      compared: the challenge module could not be built. (Comparator.Challenge: lake build failed:
      error: Comparator/Challenge.lean:29:25: Function expected at)".
- [x] 4. A3: `Record.statements` (each file the statements were read from, `stampOf`),
      `Record.generator` (`generatorId`), format `ideil-code-site-2`; `check` names each reason.
      Stub `CodeSiteUi` (a TeX edit, a manifest built since, another generator, an older record)
      and the lane's `statements` (the files read recorded; generate, fresh, TeX edited, stale).
- [x] 5. The content policy (`Serve.contentPolicy`, `inlineScriptHashes`, `policyFor`, in
      `Serve.head`): measured choices in `docs/decisions/WP7-FX-BP-content-policy.md`. Stub module
      `LeanTests/ServePolicy.lean` (the directives, the hashes, every response kind, the wire);
      hidden GUI flow `t1b.sh policy` (7 expects: no handler, no script address, nothing from
      another origin, no later script, no base or form elsewhere, the policy's refusals seen); new
      flow `t1b.sh docs` (the manual's search page and a hover, the Reference's formulas and search,
      no request leaving the server, the Library's Open: 21 expects). Existing flows under the
      policy: `web lean gate noper nodeview stats fresh holes library books` PASS. Proofs gate
      PASS (118 theorems, the server's unchanged).
- [ ] 6. The minor findings.
- [ ] 7. Light gate; main merged.

## Docs to write

(filled in as the steps land)
