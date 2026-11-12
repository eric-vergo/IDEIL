# WP7-BP2: the node view of a real blueprint's dependency graph

The owner: "When one clicks on a dependency graph node, it would be preferred if we get a side-by-side
latex/lean shown (if available). Lean should always be shown (necessary for projects with no
blueprint)." PLAN-7 §3.4 BP2: a graph node click opens a node view, in the graph's preview panel and
as its own URL, LaTeX left when there is any, Lean right always, full width without LaTeX; Verso's own
light / dark control; the Lean button and Reveal *can* target the node URL.

## What there was

A click on a node pinned a 34 rem panel over the graph with the informal statement only (the html
cache's `<label>--statement` fragment). The data for the Lean side was all generated already: the
manifest entry's `codeData.externalDecls` (status, provenance, ranges), the cached signature rows of
each Lean declaration, the side-by-side layout's highlighted source (`DeclarationSource`, on chapter
pages only), `uses` / `usedBy` with their chapter links. Neither test site has a graph node without
prose (Rokicki 58 nodes, Noperthedron 69; Noperthedron has one without Lean, `«thm:main»`).

## The design (verso-blueprint fork, `feat/graph-node-view`)

- **One component, plain data**: `Informal.NodeView` (`src/VersoBlueprint/Informal/NodeView.lean`):
  title, chapter link, status glyph and text, informal statement (optional), informal proof (folded,
  optional), Lean column parts, declaration names, axioms (optional, for generators that know them),
  uses / used by. `NodeView.render` decides the layout: both columns, Lean alone or prose alone, at
  full width, never an empty column. It reuses the side-by-side card classes (`bp_sbs`, `bp_sbs_grid`,
  `bp_sbs_informal`, `bp_sbs_formal`), so it looks like a node on a chapter page and follows the dark
  tokens; `div`s only (page styles position `header` / `footer`). This is the unit BP4's generated
  site renders from its extracted JSON (the Lean column always, BP3's axioms in the `axioms` row).
- **Rendered with the site**, not composed in the browser: the generator writes
  `-verso-data/blueprint-node-views.json` (`{entries: [{label, html}]}`), one view per graph node.
  The Lean column is the highlighted source of each defining command (the chapter pages' cards) with
  its hovers registered in the html cache's hover table (`renderDeclarationSourcePartsWithCacheHovers`,
  the page renderer generalised over the hover table), else the declaration's signature rows; inline
  Lean code fragments follow. The status is the chapter heading's (`CodeSummary.statusMark?`, shared
  with `renderParts`): "Proved in Lean", "Stated in Lean, proof incomplete (… sorry in the proof)",
  axiom-like, missing. `DeclarationSource.prepare` moved before the preview data so both see the same
  source. A separate file, not new html-cache entries: cache entries are joined to manifest entries by
  key, and a node view is not a manifest preview; the file is loaded on the first click only.
- **The panel**: in pinned mode (the default) a click shows the node's view and the panel widens
  (`data-bp-preview-size="node"`, up to 72 rem; below a 760 px card the columns stack, as on chapter
  pages). Hover mode keeps the compact statement preview. Verso binds its Lean tooltips once at load,
  so the graph binds the same tooltips (Verso's hover table `-verso-docs.json`, docstrings through
  `marked`) on an inserted view. Links to used / using nodes switch the panel in place.
- **Its own URL**: the open view is named by `#node=<label>` (URI-encoded), set with
  `location.replace` (no history entry; a same-document navigation, which IDEiL's web tab sees as
  `nav` and keeps in the tab's URL). Loading the graph with the fragment opens the view; closing
  leaves `#node=` (a bare `#` would scroll to the top). A re-render (resize, view switch) reopens it.
- **Light / dark**: nothing new; the card uses the theme's tokens, and Verso's own control switches it
  (checked in WebKit and Chromium).

## IDEiL side

- `BlueprintAnchors.pageDecls`: on a page with the graph's data script, every graph node's
  declarations from the site manifest under the id `node=<label>`
  (`BlueprintManifest.graphNodeDecls`), so the toolbar's Lean follows the open view;
  `WebTab.leanTargets` counts those only when the URL's fragment names one (without a view the graph
  page still documents none and Lean stays dimmed). `BlueprintManifest.nodeFragment` builds the
  encoded fragment for a caller that wants to open a node's view.
- Not changed: *Reveal in Blueprint* still goes to the node on its chapter page (see the open choice
  below); `RunWebJump` / `RunWebTab` and the Objective-C are untouched.

## Open choice for the owner (not decided here)

The spec asks for the view "in the graph's preview panel and as its own URL", which leaves two
product-visible questions. Captures in `docs/qa/round8/bp2/` (Rokicki, 1440 × 900):

1. **Where the view lives.** (A, built) the graph's panel widened over the graph, URL
   `Dependency-Graph/#node=<label>` (`opt-a-panel.jpg`); (B) a split: the graph on the left, the view
   in a full-height column on the right (`opt-b-split.jpg`, a CSS mock-up); (C) in addition a page of
   its own per node (`Nodes/<label>/`), the same view full width (`opt-c-page.jpg`, a mock-up).
2. **What Reveal in Blueprint opens.** (a, today) the node on its chapter page, which on these sites
   is already the side-by-side card (`opt-reveal-chapter.jpg`); (b) the graph with the node's view
   open (`#node=`, one line in `RunWebJump.reveal` once chosen).

## Not done

- Axioms used by a declaration: the component has the row, but a real blueprint's data has only the
  axiom-like status of the declaration itself (collecting axioms needs the environment at generation
  time); BP3's extractor provides them for generated sites.
- Size: the views of Noperthedron are 3.9 MB of JSON (1.4 MB for Rokicki), loaded once on the first
  click; split per node if that matters for published sites.
