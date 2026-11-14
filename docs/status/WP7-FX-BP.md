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
- [x] 6. The minor findings, each reproduced by reading or running first (none dropped):
      A4 (regenerate in the background only while shown), A5 (`maxDefParams`; extreme case 66 ms
      on 20,000 `\def\x`), A8 (`withGenerationLock`), B6 (`againForce`), B7 (the banner on pages
      loaded while regenerating), B8 (`finally` for the work folder; a failed data write stops the
      generation), B10 (hexadecimal references), B11 (dead helpers removed), A6 with B9 (checked
      indexing via `CodeSiteTex.chAt`, `conv` with fuel, `closeOver` and `decodeEntities` as
      bounded `for` loops, the rest documented as index-advancing `while` scanners), A7 (package ids
      out of product comments; the style gate not taught two-letter ids: about 520 hits in 19
      files, mostly the lakefile's and the stub suite's per-package ledger blocks). BUGS rows
      `QA10-RVBP-*`.
- [x] 7. Light gate; main merged (`59ba4e32`; BUGS.md and `tests/gui/t1b.sh` both sides kept).
      On the merged tree: `LEAN_NUM_THREADS=8 lake build --wfail ideil-engine ideil-gui
      ideil-gui-test ideil-engine-test ideil-fuzz ideil-product ideil-gui-product` (1333 jobs);
      stub units `CodeSiteUi`, `ServePolicy`, `CodeSiteStatements`, `B8Web`, `AutoBlueprintUi`,
      `SiteGenerator`, `ServeHardening`, `DocsBooks`, `R6D1Help`, `B1Blueprint`, `B7Ready`,
      `R6B2Helpers`, `WebGate`, `WebJumpTrust`: 502 passed, 0 failed; `ideil-fuzz --seed 7
      --count 2000`: PASS (48 targets, extremes ok); `ideil-engine-test --auto-blueprint`: 47
      passed, 1 failed, the failure from main (below); flows `policy docs web gate nodeview stats`
      PASS; proofs gate PASS (118 theorems); style, brand, purity, layer, local headers,
      trust-suites, toolchain-suites PASS. Before the merge also `lean gate noper fresh holes
      library books` and `codesite` (Rokicki 42 expects, restricted 8, Noperthedron 38, the
      statements fixture 38) PASS.
      - From main, not this package: `autobp plugins: the built-in engine cannot run the
        initialiser (what plugins give)` fails with the child's "Restricted mode: blueprint builds
        are off until you trust this folder": since FX-TR2b `IDEIL_TRUST` is a test-build hook and
        `ideil-engine` (the child the check starts) is not a test build. It passed on this branch
        before the merge.

## Docs to write

1. **Guide, Blueprint ▸ generated sites, the headline** (`manual/Manual/Guide/Blueprint.lean`, the
   Project Stats section): on a site generated from code, IDEiL first builds the Comparator
   challenge (`lake build <module>`: the module `comparator.json` names, else
   `Comparator.Challenge`, when its source exists; trusted folders only). When that build fails
   or cannot run, the headline band reads "Not compared: the challenge module could not be built.
   (<module>: <why>)" and the build message ends with "; the headline was not compared (<module>:
   <why>)". Covered by `ideil-engine-test --auto-blueprint` (`challenge: …`).
2. **Guide, generated sites, freshness**: a generated site is now also stale when a file its
   informal statements were read from changes (a leanblueprint TeX file, a Verso blueprint's
   manifest, HTML cache or front page) or the generator changes (an app update, the project's
   VersoBlueprint rebuilt); the reasons read "the informal statements' source changed: <file>"
   and "the site generator changed". A TeX edit counts as soon as it is saved (no build needed).
   A folder that is a path package of a workspace (Noperthedron's `Noperthedron/`) shows the
   workspace's generated site.
3. **Guide, generated sites, Build and Rebuild (force)**: a Rebuild (force) during a running
   generation says "Blueprint: Rebuild (force) runs once the running generation ends" and runs
   forced afterwards, also when the running one failed; a stale site opened by Blueprint: Open
   shows the regenerating banner on its pages; a check's answer regenerates in the background
   only while the site is shown. Two generations of one project never run at once (the second
   waits for the first).
4. **Architecture, sites and the server** (`manual/Manual/Architecture/` chapter on Serve / the
   web tabs): every response of `Ideil.Project.Serve` carries a Content-Security-Policy
   (`Serve.contentPolicy`, set in `Serve.head`): `default-src 'self'; script-src 'self'
   'wasm-unsafe-eval' <hashes>; script-src-attr 'none'; style-src 'self' 'unsafe-inline';
   object-src 'none'; base-uri 'self'; form-action 'none'; frame-src 'none'; frame-ancestors
   'none'`, the hashes those of the page's inline script elements (`inlineScriptHashes`,
   `policyFor`). Defence in depth for the manual, the books, blueprint sites and generated sites;
   the measured choices are in `docs/decisions/WP7-FX-BP-content-policy.md`. User-visible
   consequences to mention: the backdrop behind Verso's contents panel in narrow windows no longer
   closes it on a click (its toggle does); the Language Reference's "Live" links do nothing in
   IDEiL (Open in Scratchpad remains).
5. **Architecture, generated sites** (the chapter on `Ideil.Project.CodeSite`):
   `AutoBlueprint.projectRoot` decides a folder's project once (used by `run`, `folder?`/
   `folderIn`, `existing?`, `check`, `generate`); `generate` holds `generating.lock` in the
   project's cache folder (`withGenerationLock`), builds the challenge (`buildChallenge`), then
   extracts and runs the generator (`--no-comparator` and `notComparedHtml` when the challenge did
   not build); the record `site.json` is format `ideil-code-site-2` with `statements` (file,
   stamp) and `generator` (`generatorId`); `CodeSiteStatements.Gathered.read` lists the files read.
6. **API pages**: new public declarations in `Ideil.Project.Serve` (`contentPolicy`, `lowerByte`,
   `bytesAt`, `findBytes`, `tagAttrs`, `runsInline`, `normalizeNewlines`, `hexBytes`,
   `scriptHash`, `inlineScriptHashes`, `policyFor`; `head` takes the policy), `Ideil.Project.
   CodeSite` (`folderIn`, `stampOf`, `generatorId`, `currentGenerator`, `Challenge`,
   `challengeModuleOf`, `challengeModule?`, `buildChallenge`, `replaceElement`, `notComparedHtml`,
   `statsPage`, `lockName`, `ageMsOf?`, `lockLimitMs`, `withGenerationLock`; `Record.statements`,
   `Record.generator`; `generate`'s `gen?`/`cache?`, `check`'s `gen?`),
   `Ideil.Project.AutoBlueprint.projectRoot`, `Ideil.Project.CodeSiteStatements` (`texFilesRead`,
   `Gathered.read`, `refChar?`, `hexValue?`, `entityText?`), `Ideil.Project.CodeSiteTex`
   (`maxDefParams`, `chAt`; `conv`'s `fuel`), `Ideil.UI.CodeSiteView.againForce`. Removed:
   `Ideil.Project.BlueprintManifest.uriComponent` and `nodeFragment`: their entries in
   `manual/Manual/Api/Ideil/Project/BlueprintManifest.lean` (lines 40 and 42) are now wrong.
7. **FEATURES rows**: the site server's content policy (tests: `LeanTests/ServePolicy.lean`,
   `t1b.sh policy`); a generated site's headline compares a freshly built challenge or says it was
   not compared (`ideil-engine-test --auto-blueprint`, `challenge`); a generated site is stale
   when its statements' sources or its generator change (`CodeSiteUi`, lane `statements`); a
   path package's folder shows the workspace's generated site (`CodeSiteUi` `nested`).
8. **`docs/QA-GUI.md` / the flow list**: `tests/gui/t1b.sh` gained `policy` (in the default list)
   and `docs` (not in the default: the built manual and books, `T1B_DOCS`, `T1B_BOOKS`).
