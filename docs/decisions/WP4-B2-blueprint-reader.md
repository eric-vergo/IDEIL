# WP4-B2: the blueprint reader tab (both shells)

Round 4, package B2 (`docs/PLAN-4.md` "B2 reader tab (both shells)"; design in
`docs/plan4/b-blueprint-web-tools.md` section 3). Status: `docs/status/WP4-B2.md`. Builds on B1
(`docs/decisions/WP4-B1-blueprint-build.md`).

## What landed

* `Ideil/Project/Html.lean`: `HInline | text | em | strong | code | link | math`, `HBlock | heading |
  para | list | code | box | details | table | rule`, `tokenize` / `build` (a tolerant DOM: comments,
  doctype, raw `script`/`style`, void tags, unmatched closes ignored, the nearest open element closes),
  `parse` (blocks; `script style nav header footer svg head template button noscript iframe canvas`,
  `aside`, `[hidden]`, `template` and the Verso heading extras / relation panels / permalink widget
  dropped), `decodeEntities`, `texToUnicode`, `tocLinks`, `title?`, `inlinesText`.
* `Ideil/Project/Blueprint.lean`: `readSite info` (manifest + html cache with `Lean.Json`, tolerant
  field access; index + chapter pages + sub-pages; `provedStatus` for the 4.34 (`containsSorry`) and
  4.35 (`incomplete {knownSorry, unverified}`) encodings; declarations from `externalDecls`
  (`canonical`, `provenance.inWorkspace.sourcePath`, `selectionRange.pos`, 1-based) and
  `literateDeclarations` (`sourceLocation.location`, 0-based); node status from the declarations,
  else from the graph statuses; `builtAt` from the index page's `Compiled …`, else the manifest
  mtime).
* `Ideil/UI/BlueprintSite.lean` (data) + `Ideil/UI/Blueprint.lean` (layout): `BpStatus`, `BpDecl`,
  `BpNode`, `BpChapter`, `UIBlueprintSite`, `RowAction`, `BpRow`, `BlueprintPage` with `layout th
  width`, `toggle id`, `bufferLines`, `openChapter`, `toContents`, `actionAt`, `segmentActionAt`,
  `foldIdAt`, `nodeRow?`, `cardRange?`, `nodeOfAnchor?`; `Blueprint.tocLines`, `chapterPageLines`,
  `cardLines`, `wrapLines` (over `Infoview.wrapLineCellsSpans`, so the action spans follow the wrap).
* `DocKind.blueprint (page)` (+ `blueprint?`, `isBlueprint`), `BlueprintState.page?`,
  `AppJob.readBlueprint root outDir` / `findDecl root name`, `AppMsg.blueprintRead` / `declFound`,
  `Project.Search.findDecl` (+ `declaredName?`).
* `Ideil/UI/RunBlueprintDoc.lean`: `openBlueprintDoc`, `blueprintReadMsg`, `bpGotoLean`,
  `declFoundMsg`, `bpGotoLabel`, `bpRunAction`, `bpActivate`, `bpFold`, `bpKey`, `bpMouse`,
  `bpPointer?`, `blueprintKick`, `jumpFromUrl`, `webMsgB2`; `RunBlueprintDoc.decos` (GUI card
  outlines), `View.drawBlueprint` (terminal `│` edge). `RunBlueprint.openBlueprint` / `firePending`
  now read the site (`readSite`) instead of the B1 message.
* Fixture `tests/fixtures/blueprint/_out/site/html-multi/{index.html, chap-a/index.html,
  -verso-data/blueprint-manifest.json, -verso-data/blueprint-html-cache.json}` (schema 10, two
  nodes, a `uses` edge, inline + display math, a `<details>` proof, a code panel, a table);
  `tests/fixtures/blueprint/A.lean` now declares `Test.thm_a` (line 3) and `Test.lem_b` (line 6;
  proved, not `sorry`: a `sorry` makes the plain status bar's check label so long that B1's
  `| blueprint :8123` no longer fits at 160 columns).
  `fake-lake.sh` keeps a site that is already there (a rebuild in the tests re-reads the fixture).
* Tests: `LeanTests/B2Blueprint.lean` (in `ideil-gui-test`), `tests/scenarios/88_blueprint_reader.txt`,
  `tests/gui/blueprint_reader_mouse.txt` (gui-smoke r14).

## Deviations from the contract (and why)

1. **Two UI modules, not one.** `Ideil/UI/AppMsg.lean` must carry the read site, but it sits below
   `Ideil.Term.Input`, which `Ideil.UI.Infoview` imports; a `UI/Blueprint.lean` that imports
   `Infoview` (for the wrapping) cannot be imported by `AppMsg`. The data types live in
   `Ideil/UI/BlueprintSite.lean` (imports only `Ideil.Project.Html`), the layout in
   `Ideil/UI/Blueprint.lean`. The UI stays free of `Lean.*` (`Project/Html.lean` has no `Lean`
   import; `Project/Blueprint.lean` uses `Lean.Data.Json` and is imported by `App.lean` only).
2. **`HBlock.box` has a fifth field `label`** (the wrapper's `title` attribute, else its `id`): the
   manifest nodes are matched to the page's boxes by label; a code panel (`bp_code_panel_wrapper`)
   is a box of kind `"code"`, which the reader skips (the `Lean:` names come from the manifest).
3. **Card rows start one column in.** The terminal draws the card edge `│` in the first text
   column; the GUI leaves it blank inside the rounded outline. So the heading is ` ▾ Theorem 2.3 …`
   and the body is indented three cells (the proof row five). Enter uses the cursor *column*
   (`Ideil.Term.prefixWidth`) to pick the segment under it, so the find bar (which leaves the cursor
   on a match) reaches `Lean:` names and `uses:` labels by keyboard; Left / Right fold / unfold the
   card or proof at the cursor; Backspace returns to the contents.
4. **`BlueprintPage.toggle id` only flips the fold**; the caller re-lays out with `layout th
   width` (the theme and width are the caller's). Fold ids: card `2n + 2`, proof `2n + 3` for node
   `n`; prose `<details>` / unmatched boxes count from `100000` per page; `openChapter` seeds the
   folds (`defaultCollapsed`: `foldProofBlock` proofs, closed `<details>`).
5. **Chapter titles** are Verso's `<h1>` text (`2. Rokicki's constant`); the pages show `Chapter 2
   Rokicki's constant` (`chapterHeading`) and unnumbered pages (`Dependency Graph`, `Blueprint
   Summary`) by their title. Sub-section pages (`<dir>/<sub>/index.html`, found through the
   chapter page's TOC links, else the directory listing) are appended to their chapter.
6. **The web `jump` dispatch is in `RunBlueprintDoc.webMsgB2`**, hooked at the
   `.app (.webEvent ..)` line of `Update.updateCore`; `RunWeb.jumpHook` stays a stub because
   `RunWeb` cannot import the reader (`RunNav`) without a cycle. `jumpFromUrl` takes
   `…#--informal-preview-<label>--statement` anchors (node → first declaration) and `lean:Name` /
   `ideil:Name` URLs (→ `findDecl`).
7. **`BlueprintState.page?`** holds the page as last installed (site + chapter + folds); the tab's
   `DocKind.blueprint page` is the live copy. B5 reads the site from `page?` (the statuses it needs
   are on every `BpNode`: `statementStatus`, `proofStatus`, `decls` with locations).
8. **Status rule**: a node with declarations takes the worst declaration status (`sorry` >
   `missing` > `axiom` > `proved`; a non-`present` external declaration is `missing`); without
   declarations the graph decides (`proofStatus formalized*` → proved, `incomplete` → sorry,
   `statementStatus mathlib` → proved, `formalized` for a definition → proved, `ready` → missing,
   else unknown). The manifest schema version is not checked (9 on Lean 4.34's VersoBlueprint, 10
   on 4.35; the same fields).
9. **Relative manifest paths** (`sourcePath: "A.lean"`) are resolved against the workspace root
   (`State.bpRoot`: the open folder, else three levels above `outDir`); real manifests write
   absolute paths.
10. **The pty check is a scenario** (`88_blueprint_reader.txt`, embedded engine on the fake
    toolchain with the fixture `_out` copied in), not `tests/pty/test_b2.py`.

## Open items

* The Blueprint Summary and Dependency Graph pages are JavaScript-driven: the reader shows their
  static text (summary cards read `Total entries58completed: …` because the spans carry no
  separators; the graph page shows its legend and controls as text).
* `texToUnicode` covers the common macros; `\mathcal`, `\operatorname` arguments are kept as text,
  superscripts other than digits / signs / letters stay `^(…)`.
* No scroll position memory per chapter; `uses:` to a node of another chapter opens that chapter at
  the card.
