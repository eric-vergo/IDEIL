# R8 FX-T2: fixes for the review RV-T2 (LeAnTeX, PILean, verso-blueprint, IDEiL pins)

Seat O3, round 8. Worktree `IDEIL-wt-r8-fxt2`, branch `wt-r8-fxt2`.

## Pins

| Package | Pin | Where |
|---|---|---|
| LeAnTeX | `45cae009` (origin `main`) | root `lakefile.lean` and manifest, `manual/`, `proofs/` manifests; the three package folders checked out from the local worktree (nothing fetched) |
| VersoBlueprint | `9f432f0d` (trunk `v4.35.0`, with pull requests #5 and #6 merged) | `generator/lake-manifest.json` (with `leantex` `45cae009`); `/tmp/rok5`, `/tmp/noper5` (manifests; packages checked out from local clones; sites rebuilt offline) |
| PILean | `f54b8cf` (origin `main`) | not pinned by IDEiL; its `pilean-leantex` package pins LeAnTeX `45cae009` |

## What changed, per finding

- F1 (P1). Metric files whose ligature programs never end are refused by `Tfm.read`, which follows rule 14's ligatures from every pair, the same check `tftopl` makes for infinite ligature loops. The layout charges every program step it walks (the kern, ligature and skew queries) and every atom it inserts, and it caps one atom's ligature rounds. Tests use a synthetic TFM built in the test, not a committed derived file: read refusal for the `|=:|`, `=:|` and `|=:` kinds; a font past the reader stops at the cap; `leantex-render` runs under a CPU limit. The reviewer's `op3` reproduction now ends in 1.6 s CPU with a refusal warning; before, it was killed at 588 s.
- F3. `runHostile` looks at every result and counts lists and errors; each error must name a cap. PILean: the hostile-graph probe now draws the SVG it claimed to draw, and the self-loop case's memory bound was raised to 384 MiB to cover the drawing. The graph benchmark prints the simplex results it times.
- F4. `parity/DOC.md`, `docs/documents.md`, README and STATUS give the first held-out set's blind figure (8 of 20), the defect fixed since and the four re-recorded fixtures. They describe the second set as run once and never tuned to.
- F10. Each formula the TeX-rule layout refuses, although the metric files are present, is recorded. The document's warnings give the count and the offsets and reasons of the first three; `leantex-render` prints them and `parity/DOC.md` lists them. A 16,000-atom inline formula has stated behaviour (one box from the KaTeX-compatible layout, with the warning), and a test checks it.
- F11. `spacingTable_total` (vacuous) is replaced by `spacingTable_eq_two_iff`. `spacingTable_before_close` now states the punctuation exception that TeX's table has. An example shows that the hypothesis of `interAtomGlue_script` can be met.
- F12. Table cells of `parity/DOC.md` escape control characters, and a test checks that the file has none.
- F2. Notices only, as the owner decided: THIRD-PARTY.md and `docs/math-boxes.md` say exactly what `fixtures/math-box/*.jsonl` hold, and that the metric files are read from an installed TeX. They give the known terms (Knuth's statement) and say that no formal licence text accompanies the metric files. No dimension-free comparison was written.
- F5. In the NCM back end, KaTeX's private-use characters are mapped to the glyph of the same symbol (`FontSet.privateUse`). `\ne` and `\not` place the slash over the relation (`FontSet.placement`), in both layouts. The symbol sweep (687 commands against KaTeX in Chromium) found three more groups: `\surd`, the short bars, and symbols KaTeX's fonts lack (`\origof`). All are fixed and pinned by checks. The IDE's own drawing uses KaTeX's fonts, so it already drew these glyphs correctly. PILean labels now apply the placement, with a check.
- F7. LeAnTeX gained a MathML writer. The fork now writes MathML, a copyable source and `aria-hidden` pictures for each build-time formula. Inline formulas wrap at KaTeX's break points, and wide display formulas scroll.
- F6, F8, F9. On the fork:
  - F6: size and baseline are pinned against KaTeX's metrics, and a planted `p.top` fault fails the test.
  - F8: glyph outlines are written once per page, and KaTeX's files are removed from pages that cannot need them.
  - F9: fonts are found through Lean's search path, and a missing folder gives one warning that names the folders looked in.
  - The README names the New Computer Modern outlines and the GUST licence, and the PR text notes the dependency weight.
- Fork hygiene. The comparator scratch project is removed without following links. A test checks that removing a tree that holds a link leaves the linked files in place. `dcc6f9cc` is on the trunk. The shared Lake cache and its opt-out are documented.
- R8-D2-01. The prelude table and `math.js` now go on every page (fork #5), and KaTeX stays on every page when the site's data carries TeX statements, as code sites do (fork #6). On the IDEiL side, `CodeSiteStatements.htmlToMarkdown` reads a build-time formula of a blueprint's statement back by its copyable source. At `824254d1` such formulas were dropped from code-site statements; with the source span alone they were escaped as text. A unit test covers the conversion.

## Defaults taken, pending the owner's review

1. A formula past the TeX-rule budget (from about 12,000 to 16,000 inline atoms) is set as one KaTeX box with a warning; the budget is not raised.
2. The per-atom ligature cap is 256 rounds that do not consume the next atom, and the read-time check gives up after 256 steps per pair.
3. A piece of an inline formula that is wider than the line is scaled down rather than scrolled.
4. KaTeX's files stay on every page of a site whose data files contain any dollar sign outside build-time sources and docstrings.
5. The app bundle does not ship New Computer Modern for the generator, so a site the bundled generator writes should take the KaTeX path, with the warning. This is not verified: the `bundle-codesite` flow was not run.
6. The sweep's borderline glyphs (dot spacing in `\ldots`, `\centerdot`, `\diagup`, size of some AMS triangles and other design differences) are left as they are.

## Gate

Two runs on the merged head:

1. The first run was `bash scripts/batch-gate.sh --id FX-T2 --targets "ideil ideil-gui ideil-gui-test ideil-test" --units LeanTests.TexBackend.run,LeanTests.MathEdges.run,LeanTests.MathCost.run,LeanTests.PaneMath.run,AttrMath.run,TexMacrosTest.run,LeanTests.SubPoint.run,LeanTests.SiteGenerator.run,LeanTests.CodeSiteUi.run,LeanTests.CodeSiteStatements.run --test "bash tests/gui/math_parity.sh …" --test "T1B_PILEAN=/tmp/r8-rvt2-pilean bash tests/gui/t1b.sh … nodeview stats codesite policy staticmath books library figures" --manual`. Every step passed except `style`: one docstring line was 104 columns.
   - The stub units passed (429).
   - math-parity passed.
   - The flows passed: nodeview, stats, codesite (Rokicki, Noperthedron, pnt7, stmt), policy, staticmath (now runs, 14 expects), books, library and figures.
2. After the line was rewrapped, the same gate ran without the two `--test` commands, on code that differs only in that comment: **BATCH GATE PASS** (build, units, every static and documentation check, proofs, manual).

Not run (left to the sentinel): auto-blueprint crashdump dmg-build engine-unit engine-unit-build fuzz fuzz-build gui-<k> gui-timing provenance pty unit unit-timing.

Notes:
- `figures` ran with the PILean checkout `/tmp/r8-rvt2-pilean` (PILean `678c204`, its example generator already built), not PILean `f54b8cf`.
- `books-tpil` was skipped (the book is not built).
- The `bundle-codesite` flow was not run.
