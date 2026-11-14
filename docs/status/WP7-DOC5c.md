# WP7-DOC5c status: the manual builds on main again

Worktree `../IDEIL-wt-doc5c`, branch `wt-doc5c`, from `9e5ab6b3` (main did not move meanwhile).
Preconditions DOC5b, FX-BP2, FX-PV, FX-TX2, FX-SC: in `/tmp/ideil-merged/`.

## Steps

- [x] 1. `bash scripts/api-coverage.sh --update`: 16 pages changed, 1 added
      (`Api/IdeilGui/MaskStore.lean`); no module had gone, so no page was deleted. Own commit.
- [x] 2. The three modules named: `Ideil.Core.JsonDepth` (Architecture, Core, with the chapter's
      import), `Ideil.Project.JsonCap` (Project, Modules), `IdeilGui.MaskStore` (GuiRender, the
      Images item). `docs-coverage.sh` reported no further module.
- [x] 3. The manual build and the checks rejected, each repaired with the true wording:
      Sites chapter (the file lock `generation.lock`, the holder in `generation.owner`, the reason
      the challenge did not build passed to the generator, `--no-comparator` for an older one;
      `notComparedHtml` is gone); FEATURES lines 539, 606, 609 (track press jumps) and 1054 (the
      external engine's `misbehaving server: …` checks FX-ENb renamed, and the row's text, which
      now says a second crash on the same text switches the feature off); Guide, Files, quitting
      (the scratchpad's input line is named when recovery copies are on but cannot be written).
      The generated API page of `CodeSite.generatorArgs` failed the build on its docstring: a code
      span broken over two lines left `<why>` as raw HTML; the docstring (comment only) now ends
      the span on one line. The three module pages were regenerated (they now link to their
      chapter).
- [x] 4. Green on the head: `docs-build.sh` PASS (511 pages), `docs-coverage.sh` PASS (394/394
      modules, 925/925 rows), `feature-coverage.sh` PASS, `api-coverage.sh` PASS.

## Gate

`LEAN_NUM_THREADS=8 lake build --wfail` (889 jobs) built; style, brand, purity, layer, local
headers PASS (style: the 15 violations left are in `docs/research/round7/c/probe/`, outside the
enforced list, not touched). Not run: the test executables' suites (no test or product code
changed; the one source change is a docstring), `qa.sh`, `accept.sh`.

## Docs to write

Nothing beyond what this package wrote. Still on the other packages' lists (not done here): new
guide text, new FEATURES rows, new architecture sections and screenshots of FX-BP2, FX-SC, FX-TX2,
FX16a, FX16b, FX-ENb, FX-PV; the Guide's Comparator paragraph (`Guide/Blueprint.lean` around line
390) still quotes the headline as "Not compared: the challenge module could not be built." where
the generator now words it "The challenge module has not been built. (<module>: <why>)".
