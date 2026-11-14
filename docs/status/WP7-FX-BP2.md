# WP7-FX-BP2 status: fixes from the Blueprint QA pass

Worktree `../IDEIL-wt-fx-bp2`, branch `wt-fx-bp2` (from `91db8396`). Spec: the task brief (the QA
pass QA-BP's defects QA10-QABP-01 to -06, -08, -09 and two follow-ups of FX-BP). Preconditions
FX-BP, BP5, BP4c, FX-TR2b: all in `/tmp/ideil-merged/`. Scratch `/tmp/fx-bp2/` (tools, states,
logs). Decisions: `docs/decisions/WP7-FX-BP2-generated-sites.md`.

## Steps

- [x] 0. Worktree, the two links, `.lake`, `manual/.lake`, `proofs/.lake` cloned; `leantex` at the
      pinned `c2a35fad` in all three.
- [x] 1. Reproductions before any change: QA10-QABP-01 (`ideil-engine --code-site` on a Rokicki
      copy: `skipped` holds `Comparator.Solution`, "98% fully proved", "sorry of its own"); the
      inline script inventory of every served site (below); QA10-QABP-05 (below).
- [x] 2. The generation lock names its owner (QA10-QABP-04): a file lock (`flock`) on
      `generation.lock` with the holder in `generation.owner`; the app answers a busy lock at once,
      shows for whom it waits, asks again every second, Build: Cancel stops the wait;
      `ideil-engine --code-site` says on stderr for whom it waits.
- [x] 3. The Comparator challenge is the module left out of a clash (QA10-QABP-01), also when only
      its solution module is there (the `.ilean` files list no theorem proved by `sorry`).
- [x] 4. The content policy allows only the inline scripts of a page's head (QA10-QABP-03); the
      served test pages put their scripts in the head; `t1b.sh policy` gained a real site with one
      more inline script in its body.
- [x] 5. Display names in the generator's input with a word joiner after every `<`.
- [x] 6. Memory (QA10-QABP-05): the manifest read with only the fields its readers use
      (`JsonCap.parsePruned`), the graph nodes' declarations kept per manifest version, whole-file
      reads without an extra copy. Measured below; the site server's second copy of a large answer
      is left (decision file, choice 6).
- [x] 7. A saved non-Lean file of the project while the generated site is shown asks for a check,
      debounced 2 s (QA10-QABP-06).
- [x] 8. Fork (verso-blueprint, branches off `sbs` `c5918d6f`, each merged into `sbs`, pushed to
      `origin` only): `fix/module-doc-markdown` (`551ca6e4`, `0caa70a3`: module docstrings with raw
      HTML shown as text, TeX math spans and Verso's docstring math typeset), `fix/stats-page-opt-out`
      (`52d33a0a`, `f7daad9d`: an opted-out build removes the earlier stats page),
      `fix/toc-backdrop-listener` (`ef7a948b`: the contents backdrop's click bound from the page
      runtime script), `feat/code-site-challenge-not-built` (`671c440d`: `vbp code-site
      --challenge-not-built <reason>`). `sbs` now `0d3ba8fd`. Fork suites on `sbs`: `lake build`
      PASS (1176 jobs), `lake test` PASS (1175 jobs; with GNU coreutils and bash 4 first on `PATH`:
      two `SorryImport` modules call `chmod --` and `[[ -v` in `scripts/with-blueprint-lake-cache`,
      unchanged by this package, and fail with macOS's own tools), browser
      `tests/browser/test_code_site_runtime.py` 10 passed, 10 skipped (Firefox) with the root
      venv copied. No network git call (a git shim refusing remote addresses).
- [x] 9. Pins moved: `generator/lake-manifest.json` VersoBlueprint `c5918d6f` → `0d3ba8fd`
      (`scripts/generator-build.sh` offline: PASS, `libideil_vbp.dylib` 53,656,112 bytes; the
      engine lane runs it on the module docstrings fixture); `/tmp/rok5`, `/tmp/noper5`
      VersoBlueprint `c5918d6f` → `0d3ba8fd` (copies rebuilt: `lake build VersoBlueprint vbp`,
      `lake exe vbp build --output _out/site --reproducible`; their `.lake`, `_out` and
      `lake-manifest.json`, its time kept, swapped in at 05:53; `lake build --no-build
      VersoBlueprint vbp` in place: all targets up to date); verso `ea2e2ab3`, subverso `7202fb62`
      unchanged; the manual pins nothing of verso-blueprint. IDEiL no longer rewrites the stats
      page: it passes `--challenge-not-built "<module>: <why>"` (an older generator gets
      `--no-comparator`). `scripts/generator-build.sh` never takes a partial clone as a source and
      sets `GIT_NO_LAZY_FETCH`.
- [x] 10. Light gate; main merged (`f5a895b5`; one conflict in `LeanTests/AutoBlueprint.lean`'s
      plugin case, which FX16a fixed the same way: main's side taken; `leantex` moved to `856cb93b`
      on main, its three package folders cloned from the main checkout at that revision). On the
      merged tree: `LEAN_NUM_THREADS=8 lake build --wfail` (889 jobs) and `--wfail ideil-test
      ideil-gui-test ideil-engine-test ideil-fuzz ideil-product ideil-gui-product ideil-gui
      ideil-engine` (1368 jobs); stub units `CodeSiteUi`, `ServePolicy`, `B7Ready`, `JsonNesting`,
      `B8Web`, `CodeSiteStatements`, `WebLinkSource`, `ServeHardening`, `DocsBooks`,
      `AutoBlueprintUi`, `SiteGenerator`, `WebJumpTrust`: 400 passed, 0 failed; engine lane
      `--auto-blueprint` 54 passed, 0 failed; `ideil-fuzz --seed 7 --count 2000` PASS; static checks
      style, brand, purity, layer, local headers, trust-suites, toolchain-suites, proofs: PASS; GUI
      flows `t1b.sh policy gate gesture` PASS. Before the merge: `codesite` on the Rokicki copy
      (44 expects, with "100% fully proved" and no `$$<code>`) and its restricted case (8),
      `codesite` on the statements fixture, `nodeview` (both sites), `stats` (both sites), `docs`,
      `noper`, `web`, `holes`, `lean` PASS.

## The content policy: what the served sites carry

Inline executable script elements (no `src`, a JavaScript type or none), per site, measured on the
built files:

| Site | Pages | Distinct inline scripts | In the head | In the body |
|---|---|---|---|---|
| The manual | 363 | 6 | all | none |
| Lean Language Reference | 235 | 10 | all | none |
| Rokicki Verso blueprint (with Project Stats) | 26 | 11 | all | none |
| Noperthedron Verso blueprint | 17 | 11 | all | none |
| Rokicki site generated from code (with Project Stats) | 13 | 11 | all | none |
| Theorem Proving in Lean (not bundled; a Library link) | 15 | 570 | 4 | 566 (copy buttons) |

## Memory (QA10-QABP-05)

Hidden instances, `ps` RSS of `ideil-gui` every 3 s, a copy of `/tmp/pnt7` with its generated
site (2,866 declarations; manifest 183,428,643 bytes, node views 76 MB, HTML cache 68 MB); load
5 to 16:

| Step | Before | After |
|---|---|---|
| Front page → graph page (the node declarations read) | 302 → 832 MB (+530) | 298 → 669 MB (+371) |
| Six reloads of the graph page | 820 → 828 MB | 658 → 714 MB |
| One fetch of the 183 MB manifest from the site server | 298 → 822 MB (+524) | 290 → 640 MB (+350) |
| Three regenerations, graph page shown | QA: 0.91, 2.10, 2.34, 2.43 GB | 0.69, 1.49, 1.77, 1.78 GB (before the whole-file read fix) |

What is left: the site server reads a requested file whole and answers with head and body joined
(a second copy); the graph page fetches its data again after every regeneration.

## Tests and evidence

- Stub (`ideil-gui-test`, `IDEIL_TEST_UNITS`): `CodeSiteUi` (lock: taken and named, one left by a
  process that ended taken at once, a held one waits or answers at once, two never overlap; the
  wait message, the retry, Build: Cancel; the save check; the generator's arguments; the property
  over 2,000 pseudo-random names), `ServePolicy` (head-only hashes, `<body` inside a script's text,
  case, no head end), `B7Ready` (the pruned manifest equals the full parse; on `/tmp/rok5` the graph
  nodes' declarations equal the whole manifest's and are kept), `JsonNesting`, `B8Web`,
  `CodeSiteStatements`, `WebLinkSource`, `ServeHardening`: all pass.
- Engine lane `ideil-engine-test --auto-blueprint`: 54 passed, 0 failed (new: the challenge left
  out, the killed generation, an older generator without `--challenge-not-built`, the module
  docstrings through the shipped generator, a failing generator named with its last line; the
  plugin case's engine child now reads trust from its settings folder: `ideil-engine` honours no
  test hook, so its `IDEIL_TRUST` was ignored and the case failed before this package).
- Fuzz `ideil-fuzz --seed 7 --count 2000`: PASS (48 targets, extremes ok).
- GUI flows (hidden, under the GUI lock): `t1b.sh policy` (fixture 7 and real site 8 expects),
  `docs noper web gate holes gesture lean` PASS.

What each new test would catch on the parent: the killed-generation case (the next generation
waited for the 31-minute age limit); the clash case (the solution skipped, the challenge's `sorry`
counted); the head-only policy checks (the body script's hash in the policy); the name property
(a `<` followed by a letter in `display`); the module docstrings case (no site from the pinned
generator); the save check (no check after a save); the pruned manifest checks (none: they pin the
new reader to the old answer).

## Docs to write

- Guide, Blueprint, generated sites: a generation that finds another generation of the same project
  running shows "Blueprint: waiting for another generation of this site (process N (program));
  Build: Cancel stops waiting" and starts when that one ends; **Build: Cancel** (Lean ▸ Cancel
  Build) stops the wait ("Blueprint: stopped waiting for the other generation; this site was not
  generated"). A generation ended by a kill, a crash or a quit never blocks the next one.
  `ideil-engine --code-site` prints "waiting for another generation of this site (…)" on stderr.
- Guide, generated sites, freshness: a saved file of the project that is not a Lean file (a
  leanblueprint TeX statement, the README, the licence) while the generated site is shown is checked
  two seconds after the last save; the banner follows when it is stale. (`manual/Manual/Guide/`
  text "A TeX edit counts as soon as it is saved" is now true at the save itself.)
- Guide, generated sites, Comparator projects: the challenge module is left out of the site (its
  `sorry`s are not counted), its solution is counted; the front page lists it as skipped with "the
  Comparator challenge, sorry by design: …". When the challenge does not build, the headline reads
  "Not compared: The challenge module has not been built. (<module>: <why>)" (the generator's
  wording; before: "Not compared: the challenge module could not be built. (…)").
- Guide, generated sites, module docstrings: HTML-like text is shown as written; `$…$`, `$$…$$` and
  Verso's `` $`…` `` / `` $$`…` `` are typeset.
- Architecture, Sites (`manual/Manual/Architecture/Sites.lean`): line 424 says `generate` holds
  `generating.lock`: now `generation.lock` (a file lock released with its holder) and
  `generation.owner` (`Owner`, `selfOwner`, `ownerOf?`, `Owner.alive`, `withGenerationLock`'s
  `onBusy`, `Result.busy?`, `AppMsg.codeSiteBusy`, `CodeSiteView.waiting?` / `retryAt` /
  `genForce`); line 430 names `Ideil.Project.CodeSite.notComparedHtml`, which is removed (with
  `replaceElement`, `ageMsOf?`): the not-built reason goes to the generator
  (`CodeSite.Comparison`, `generatorArgs`, `--challenge-not-built`; `--no-comparator` for an older
  generator). This `{name}` reference breaks the manual build until it is rewritten.
- Architecture, Sites / the server: the content policy hashes only the inline scripts of a page's
  head (`Serve.inlineScriptHashes`, `Serve.headEndIn`, `Serve.endsTagName`); the measured inventory
  and what the rule stops and cannot stop are in the decision file, choice 4. The FX-BP
  description ("the hashes of the page's inline script elements") is now "of its head's".
- Architecture, auto-blueprint (`AutoBlueprint.plan`): the Comparator challenge is the module left
  out of a clash, also when its solution module is present (`challengeModuleOf` moved here from
  `CodeSite`, `solutionModuleOf`, `comparatorModuleOf`).
- Architecture, generated sites: `CodeSite.shownName` (display names with a word joiner after `<`;
  ids and `lean:` targets keep the real name).
- Architecture, blueprint manifest: `JsonCap.parsePruned` / `JsonCap.Pruned`,
  `BlueprintManifest.readKeys`, `parse?`, `nodeIn`, `graphNodeDeclsIn`;
  `BlueprintAnchors.graphNodeDeclsOf`, `graphDeclsCache`.
- Architecture, Rt: `Fd.readToEnd` keeps a whole file read at once without a copy.
- Non-Lean surface: `docs/PURITY.md` row for `Ideil/Project/CodeSite.lean` (the file lock and the
  process id); `scripts/generator-build.sh` skips partial clones and sets `GIT_NO_LAZY_FETCH`.
- FEATURES rows: the generation lock names its owner and a killed generation never blocks the next
  (`ideil-engine-test --auto-blueprint` `challenge: a generation killed …`, `CodeSiteUi` lock);
  the wait shown with Build: Cancel (`CodeSiteUi` `codesite: waiting for another generation …`);
  the Comparator challenge left out, the solution counted (`challenge: of a challenge and its
  solution …`, `t1b_web_codesite`); the content policy allows only the head's inline scripts
  (`ServePolicy`, `t1b_served_policy_site`); names without tag-like sequences (`CodeSiteUi`
  `codesite data: no written name …`); a saved statements source checked (`CodeSiteUi`
  `codesite: a saved statements source …`); module docstrings with HTML-like text and Verso math
  (`module docs: …`).
- `docs/QA-GUI.md` / the flow list: `t1b.sh policy` has a second part on a copy of `/tmp/rok5`
  (`t1b_served_policy_site.txt`, skipped without a built site).
- `docs/PLAN-6.md` "Test projects": `/tmp/rok5`, `/tmp/noper5` VersoBlueprint at `0d3ba8fd`.
- The fork's `doc/MANUAL.md` is updated on its branches (module docstrings, the opt-out,
  `--challenge-not-built`).
