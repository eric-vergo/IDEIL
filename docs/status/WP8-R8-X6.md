# R8-X6: statement math in node views typeset when the site is built

Seat O3, round 8. Worktree `IDEIL-wt-r8-x6`, branch `wt-r8-x6`. Decision record:
`docs/decisions/WP8-R8-X6-node-statement-math.md`.

## Pins

| Package | Pin | Where |
|---|---|---|
| VersoBlueprint | `@VB@` (trunk `v4.35.0`, with pull request #8 of `eric-vergo/verso-blueprint` merged) | `generator/lake-manifest.json`; `/tmp/rok5`, `/tmp/noper5` (manifests; packages checked out from the local clone; sites rebuilt offline) |
| LeAnTeX | `45cae009`, unchanged | as before |

## What was built

- **Fork** (pull request #8): after a site is written, each build-time formula in
  `blueprint-node-views.json` becomes a reference (a `code` element with the TeX source and a key), and
  each distinct formula is written once, in an inert `<template>`, into every page that has a
  dependency graph; its glyph outlines join the page's one set. The page's script replaces a reference
  by a copy of the template's nodes. A formula LeAnTeX rejects stays TeX for KaTeX, alone. The
  statements of `vbp code-site` are typeset at build time. A dollar sign in a site's data no longer
  keeps KaTeX. The showcase test blueprint's manifest names `leantex`.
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

@GATE@
