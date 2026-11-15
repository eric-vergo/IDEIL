# R8-X6: statement math in node views typeset when the site is built

Seat O3, round 8. Worktree `IDEIL-wt-r8-x6`, branch `wt-r8-x6`. Decision record:
`docs/decisions/WP8-R8-X6-node-statement-math.md`.

## Pins

| Package | Pin | Where |
|---|---|---|
| VersoBlueprint | `10e889c1` (trunk `v4.35.0` with pull requests #7 and #8 of `eric-vergo/verso-blueprint` merged; the trunk's head `2904f44c`, pull request #9, differs only in two browser test files) | `generator/lake-manifest.json`; `/tmp/rok5`, `/tmp/noper5` (manifests; packages checked out from the local clone; sites rebuilt offline) |
| LeAnTeX | `9badbe4c` (origin `main`: the SVG writer writes no empty `preserveAspectRatio`) | root `lakefile.lean` and manifest, `manual/`, `proofs/` and `generator/` manifests; the three package folders checked out from the local worktree (nothing fetched); the fork's lakefile and manifests |

## What was built

- **Fork** (pull request #8): after a site is written, each build-time formula in
  `blueprint-node-views.json` becomes a reference (a `code` element with the TeX source and a key), and
  each distinct formula is written once, in an inert `<template>`, into every page that has a
  dependency graph; its glyph outlines join the page's one set. The page's script replaces a reference
  by a copy of the template's nodes. A formula LeAnTeX rejects stays TeX for KaTeX, alone. The
  statements of `vbp code-site` are typeset at build time. A dollar sign in a site's data no longer
  keeps KaTeX. The showcase test blueprint's manifest names `leantex`. Pull request #9: two browser
  tests follow the statement's source line and the reworded mark titles.
- **The app's generator**: the bundle carries the five New Computer Modern files the generator reads
  (`Contents/Resources/fonts/newcomputermodern`, with the package's `License.txt` and `README`), and
  IDEiL names the folder in the generator's environment (`SiteGenerator.mathFontsDir?`,
  `CodeSite.runGenerator`). Notices: `docs/THIRD-PARTY.md`, `mac/Credits.html`, the manual's Licences
  chapter, `vendor/licenses/New-Computer-Modern-License.txt` and `LPPL-1.3c.txt`;
  `bundle-app.sh --test` checks the files against the generator's `leantex` package.
- **Reading statements back**: `CodeSiteStatements.htmlToMarkdown` reads a reference to a stored
  formula by the source it carries (it already did, as a formula left to KaTeX; a unit test pins it).
  The preview cache IDEiL reads (`blueprint-html-cache.json`) keeps its form.
- **Flows**: `nodeview` checks that no reference is left in a node view, that the pictures draw from
  the page's glyph set and that the templates are inert; `codesite` accepts a statement typeset at
  build time or by KaTeX and checks the same; `bundle-codesite` adds a theorem with formulas in its
  docstring to the fixture copy and checks, in each of its three runs, that they were typeset when the
  site was built and that the page has no KaTeX.

## Figures

Sizes in bytes; "first node view" is the page with the graph plus `blueprint-node-views.json`.

"Before" is the fork at `9f432f0d`, "after" at the merged branch head (which also has pull request #7's
wording, a few KB per page). Machine load while the sites were built: 9 to 12 (load averages); no
timings were taken.

| Site | Item | Before | After |
|---|---|---|---|
| Rokicki, written blueprint | `blueprint-node-views.json` | 3,468,913 | 1,604,296 |
| | page with the graph | 365,968 | 919,928 (249 templates, 92 glyph outlines) |
| | first node view | 3,834,881 | 2,524,224 |
| | `blueprint-html-cache.json` | 2,978,238 | 2,978,238 |
| | whole site | 23,972,463 | 22,780,555 |
| Noperthedron, written blueprint | `blueprint-node-views.json` | 6,527,561 | 4,300,043 |
| | page with the graph | 375,815 | 1,105,422 (323 templates, 136 glyph outlines) |
| | first node view | 6,903,376 | 5,405,465 |
| | whole site | 32,790,828 | 31,382,061 |
| Rokicki, generated from code | `blueprint-node-views.json` | 1,793,790 | 1,885,297 |
| | page with the graph | 1,005,796 | 1,569,173 |
| | `blueprint-html-cache.json` | 1,567,371 | 4,364,963 |
| | all 13 pages | 8,050,396 | 9,785,035 |
| | pages that load KaTeX (about 1.4 MB with its fonts) | 13 of 13 | 1 of 13 (a docstring formula) |
| | formulas typeset at build time | 0 of 538 | 538 of 538 |
| | whole site | 19,793,189 | 24,456,944 |
| Noperthedron, generated from code | `blueprint-node-views.json` | 16,747,687 | 16,956,984 |
| | page with the graph | 5,418,849 | 6,221,654 |
| | `blueprint-html-cache.json` | 13,766,339 | 18,162,843 |
| | pages that load KaTeX | 52 of 52 | 0 of 52 |
| | formulas typeset at build time | 0 of 871 | 871 of 871 |
| | whole site | 133,078,658 | 141,219,017 |
| FiniteCongruence, generated from code (no informal statements) | every item | unchanged apart from #7's wording | 12,263,006 to 12,408,453 |

Of the Rokicki code site's cache, 1.84 MB are glyph outlines repeated in each picture (0.9 MB if each
cached fragment carried an outline once; 52 KB is the site's whole set of 92 outlines). The cache's
form was not changed in this batch.

## The bundle

Test bundle without the manual (`bundle-app.sh --flavour test --no-docs`, in scratch): 499,184 KiB, of
which the font folder is 4,620 KiB and the two licence texts 56 KiB; without them 494,508 KiB. The
product bundle assembled the same way passes the product check (`product-check.sh static`) and the
provenance check. `t1b.sh bundle-codesite` on the test bundle passes (three runs, 13 expects each: the
docstring formulas typeset when the site was built, 2 templates or more, no KaTeX in the page). On a
scratch copy of the bundle with the font folder removed the same flow fails at the first formula check
and the page loads KaTeX: without the fonts the generator leaves every formula to KaTeX, as expected.
`bundle-app.sh --test` (which opens the app) was not run; its new font checks were made by hand: the
seven files equal the generator's `leantex` package's, nothing else is in the folder, both licence
texts equal the package's.

## Display formulas and the slash of `\ne`

Measured, no change needed (`docs/decisions/WP8-R8-X6-node-statement-math.md`): display formulas agree
with KaTeX within 0.005 em in width and 0.0004 em in height at the same font size (pinned by a fork
browser test at 0.01 em); the slash is New Computer Modern's own (0.25 em below the baseline, as LuaTeX
sets it with that font), KaTeX's and Computer Modern's are 0.215 em.

## Defaults taken, pending the owner's review

1. Preview cards (the small card on hover, `blueprint-html-cache.json`) keep their formulas inside the
   fragment; only node views use the templates. On a site generated from code the cache therefore
   grows (Rokicki: 1.57 MB to 4.36 MB). The alternative is every formula in every page that can show a
   preview.
2. A page that builds a graph by its own script has no templates; a node view there shows a formula's
   TeX source unless the page loads KaTeX.
3. Formulas in docstrings stay on the browser path; a page with one keeps KaTeX.
4. A dollar sign in a site's data no longer keeps KaTeX on the site's pages (default 4 of R8 FX-T2
   is withdrawn): nothing typesets text between dollar signs.
5. The slash of `\ne` stays New Computer Modern's own.
6. The bundle carries five font files, not the package's 29.

## Gate

Two runs on the branch with main `054aac59` merged in:

1. `bash scripts/batch-gate.sh --id R8-X6 --targets "ideil ideil-gui ideil-gui-test ideil-test ideil-engine"
   --units LeanTests.TexBackend.run,LeanTests.MathEdges.run,LeanTests.MathCost.run,LeanTests.PaneMath.run,AttrMath.run,TexMacrosTest.run,LeanTests.SubPoint.run,LeanTests.SiteGenerator.run,LeanTests.CodeSiteUi.run,LeanTests.CodeSiteStatements.run
   --test "bash tests/gui/math_parity.sh" --test "T1B_PILEAN=/tmp/r8-x6-pilean bash tests/gui/t1b.sh … nodeview
   stats codesite policy staticmath books library figures" --test "IDEIL_BUNDLE_APP=/tmp/r8-x6-dist/IDEiL.app bash
   tests/gui/t1b.sh … bundle-codesite" --manual`. Every step passed except `style` (one test line of 101
   columns) and `api` (the API page of `SiteGenerator` not regenerated).
   - The flows passed on the shared test projects rebuilt at the new pins: nodeview (Rokicki, Noperthedron; 36
     expects each), stats, codesite (Rokicki 53 expects and the restricted run, Noperthedron, pnt7, stmt),
     policy, staticmath (14), books, library, figures (47; PILean `372f5de`, its example generator built in a
     scratch copy from an earlier build's packages), bundle-codesite (three runs).
   - `books-tpil` was skipped (the book is not built).
2. After the line was shortened and the API page regenerated: the same gate without the three `--test`
   commands: **BATCH GATE PASS** (build, units, every static and documentation check, proofs, manual).

Not run (left to the sentinel): auto-blueprint crashdump dmg-build engine-unit engine-unit-build fuzz
fuzz-build gui-<k> gui-timing provenance pty unit unit-timing.

Fork: `lake build` and `lake test` exit 0 at the pull request's head; browser suite (Chromium) on the
trunk head `2904f44c`: 140 passed, 6 failed, 140 skipped; the six are the baseline recorded in
`docs/status/WP8-R8-FXD.md`. LeAnTeX: `lake build --wfail`, `lake test`, the style checker on the changed
files.

An independent check (a Sonnet agent that wrote none of it) on the sites built at the branch head: the
files of five sites (2,225 references, each with exactly one template whose source equals the
reference's text; ids unique; template contents only pictures, MathML and text; KaTeX loaded on one
page, for a docstring formula), 47 node views in headless Chromium (no reference left, no KaTeX loaded
or requested, glyphs found, theme colours, MathML and copyable source, keyboard, 390 px), and the
`nodeview` flow in the hidden web view. It reported the empty `preserveAspectRatio` attribute, fixed in
LeAnTeX `9badbe4c` before the merge. Its `codesite` run failed for a reason of the brief it was given
(a generator built against upstream Verso, whose pages have no theme switch); the gate's `codesite`
run above is the valid one.

## For later batches

Reported against the public Rokicki site, outside build-time math, not taken here:

1. The graph page logs a d3-graphviz `useWorker` warning (no worker script; the graph draws).
2. The graph is clipped at the left and right edges at 1500 px, and the "used by" popover is partly
   under the sidebar.
3. "Open in editor" links use the `lean:` scheme, which does nothing in a public browser.
4. Data files carry absolute build paths (`sourcePath`) unless `--reproducible` is given, which also
   drops the commit and build time from the front page.

The Rokicki repository's pin of the fork: `10e889c1fd8ce6cab08a450ea1247feff775d0d7` (or the trunk
head `2904f44c`, which differs only in two browser test files).

The fork's `tests/browser` suite ran `lake update` in `project_template/` and cloned the packages of
`tests/test_blueprints/preview_runtime_showcase` from the network when first run in the new worktree
(the suite's own fixtures do that); the changed template files were restored each time.
