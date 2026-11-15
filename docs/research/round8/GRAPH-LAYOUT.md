# PILean's layered layout for the blueprint's dependency graph: measurements and a proposal

Research of batch R8-P4. Decision 112 says the blueprint generator switches from Graphviz's `dot` to PILean's
layered layout "when it is ready and measured". This document measures it on the dependency graphs the
generator really lays out, lists what is missing for parity with the current pages, and proposes how to plug
it in while the fork stays upstreamable. **Nothing is switched in this batch.** Sizes are relative; this
document has no time estimates.

## Summary

1. PILean lays the graphs out **2 to 5 times faster than `dot`** (16 ms against 29 ms on Rokicki's graph,
   640 ms against 3.3 s on 3,000 nodes).
2. Its drawings are **worse on every quality measure**: 8 to 41 % more crossings, 12 to 69 % longer edges,
   19 to 260 % more area. The gap grows with size on area and edge length (3.6 times the area at 3,000 nodes).
3. **Clusters by chapter are not usable yet**: PILean's cluster boxes overlap one another and contain nodes of
   other chapters; with clusters, Rokicki's graph has 1.85 times dot's crossings.
4. Missing for parity: disjoint (containing) clusters, node styling beyond fill, stroke and three shapes
   (font colour, stroke width, double outline, dashed outlines), per-edge style (the statement / proof axes),
   per-node links and ids in the output, and an exchange format the pages can draw.
5. **Recommendation: do not switch yet.** First close the quality gap (crossing reduction with more sweeps
   and transposition, compaction of coordinates) and implement containing clusters; then measure again with
   the same harness. The integration itself is small and is designed below.

## Method

- Graphs: the finalized dependency graphs the generator writes into `blueprint-manifest.json`
  (`graphs[0].nodes`, `graphs[0].edges`) for `/tmp/rok5` (58 nodes, 146 edges) and `/tmp/noper5` (69 nodes,
  111 edges), as built on 2026-11-15 from the pinned fork (`cd3f3c51`). No edge pair appears twice and none
  joins a node to itself. Chapters are the first path component of each node's `href` (6 and 8 chapters;
  `parent` and `groups` are empty in both). The generated site of `/tmp/pnt7` (about 2,866 nodes) was not on
  the machine any more and was not regenerated (it needs a long build of the project); the large sizes are
  measured on PILean's synthetic module graphs of 800 and 3,000 nodes (`PILeanTest.Graphs.moduleGraph`,
  1,077 and 4,019 edges), which are of the same shape (a layered import-like graph).
- PILean: default `LayeredOptions` and `Style`, node widths from the labels (`displayLabel`). The time is the
  wall time of `Graph.layout` inside a compiled Lean program (three runs, nearly identical).
- `dot`: Graphviz from `/opt/homebrew/bin/dot`, given the same graph with PILean's node sizes and gaps
  (`shape=box`, `fixedsize`, `nodesep`, `ranksep`, the format of PILean's `writeCompare`); time is the median
  of three `dot -Tplain` runs.
- Measures (PILean's `tools/graph-compare.py`): crossings (pairs of edges that cross, edges sharing a node not
  counted), total edge length (splines flattened the same way for both), area of the drawing's bounding box.
- The machine was loaded (load average 7.4 to 7.9, 11 over 15 minutes) during the runs; times are comparable
  with each other, not with a quiet machine.
- Harness: a scratch Lake project depending on PILean by path (`/tmp/r8-p4-graphs/`), nothing downloaded.

## Results

| Graph | Nodes | Edges | Time PILean / dot (ms) | Crossings P / D | Edge length P / D | Area P / D (10⁶ px²) |
|---|---|---|---|---|---|---|
| Rokicki (`rok5`) | 58 | 146 | 16 / 29 | 330 / 253 (1.30) | 84,836 / 72,583 (1.17) | 4.70 / 3.30 (1.42) |
| No perfect cuboid (`noper5`) | 69 | 111 | 11 / 23 | 99 / 81 (1.22) | 45,282 / 30,720 (1.47) | 5.19 / 2.77 (1.87) |
| Module graph | 800 | 1,077 | 268 / 497 | 8,730 / 6,190 (1.41) | 1,108,710 / 988,805 (1.12) | 50.1 / 41.9 (1.19) |
| Module graph | 3,000 | 4,019 | 640 / 3,282 | 115,173 / 106,605 (1.08) | 21.4 M / 12.7 M (1.69) | 451 / 125 (3.60) |

With one cluster per chapter (`dot`: `subgraph cluster_*`):

| Graph | Time PILean / dot (ms) | Crossings P / D | Edge length P / D | Area P / D (10⁶ px²) | PILean boxes overlapping |
|---|---|---|---|---|---|
| Rokicki, 6 chapters | 15 / 62 | 601 / 325 (1.85) | 107,693 / 88,964 (1.21) | 4.83 / 3.90 (1.24) | 6 of 15 pairs |
| No perfect cuboid, 8 chapters | 11 / 60 | 272 / 270 (1.01) | 67,578 / 58,600 (1.15) | 4.87 / 3.26 (1.49) | 14 of 28 pairs |

dot keeps the chapters as disjoint boxes; PILean gathers a cluster's members after crossing reduction and orders
clusters alike in every layer, but nothing keeps other nodes out of a box, so boxes overlap and hold nodes of
other chapters (PILean's `Graph/Layered.lean` says so).

## Pictures

Side by side, the same graph and node sizes (dot's boxes are empty because the comparison files carry no
labels):

| Graph | PILean | dot |
|---|---|---|
| Rokicki | ![](graph-layout/rok5-pilean.png) | ![](graph-layout/rok5-dot.png) |
| No perfect cuboid | ![](graph-layout/noper5-pilean.png) | ![](graph-layout/noper5-dot.png) |
| Rokicki by chapter | ![](graph-layout/rok5-clustered-pilean.png) | ![](graph-layout/rok5-clustered-dot.png) |

The full-size SVG and PNG files and the 800- and 3,000-node SVGs are in `/tmp/r8-p4-graphs/pictures/` (scratch,
not kept).

## What is missing for parity with the current pages

The graph page draws the generator's DOT through d3-graphviz; at build time the fork runs `dot -Tdot` on each
view's DOT source and the page draws the result with Graphviz's `nop2` engine (positions given)
(`VersoBlueprint/GraphLayout.lean`). Against that:

1. **Clusters**: containing, disjoint cluster boxes (and nesting, for chapters and sections), with the cluster's
   label. Today: `Graph.Cluster` is a name and members; boxes may overlap.
2. **Layout quality**: fewer crossings (more median sweeps, adjacent transposition, a final pass per layer pair)
   and compaction of coordinates (the area gap at 3,000 nodes).
3. **Node styling**: the manifest gives per node `shape`, `style`, `fillcolor`, `color`, `fontcolor`,
   `penwidth`, `peripheries` and a tooltip; PILean's `NodeStyle` has fill, stroke and the shapes box, round
   and ellipse. Font colour, stroke width, double outline and dashed outlines are missing.
4. **Edge styling**: no per-edge colour or dash; the statement and proof axes need it.
5. **Ports**: endpoints are spread along a side (`portStep`); there is no per-edge port choice (not needed by
   the current pages).
6. **Output for the page**: PILean's `Layout` (node boxes, routed edges with points, cluster boxes) is a plain
   Lean structure, but there is no serialised form the page can draw. The page needs either laid-out DOT
   (positions in `pos`, splines in edge `pos`, the cluster `bb`) for the existing `nop2` path, or SVG with the
   ids and classes the page's script and stylesheet use.
7. **Node sizes from labels**: PILean measures labels with its own text engine (the lettering's metrics, or
   the SVG font's assumed widths); dot uses Graphviz's font metrics. Sizes must come from one place so the
   drawn label fits its box in the browser's font.

## Integration design (keeps the fork upstreamable)

The fork must not depend on PILean (an IDE-independent, upstreamable fork), and PILean's core must keep no
dependencies. The seam already exists: a function from a view's DOT source to a laid-out DOT source.

1. **Fork (small, generic, upstreamable)**: generalise `GraphLayout.Config.program` into an engine choice,
   `engine : Engine := .program "dot"`, with a second constructor `.inProcess (layout : String → IO (Except
   String String))` taking DOT in and giving laid-out DOT out, exactly what `layoutDot` returns today. The
   generator's main passes it (`blueprintMainWithPreviewData (graphLayout := ...)`). Nothing else in the fork
   changes; the page keeps drawing with `nop2`. Its test: a stand-in engine that lays nodes on a grid, and the
   page shows those positions. The change is useful upstream on its own (a project can plug any layout).
2. **Adapter (`PILean/verso`)**: `PILeanVerso.graphEngine : String → IO (Except String String)` parses the
   DOT subset the fork writes (nodes with `id`, label, shape and colours; edges with their class; clusters),
   builds a `PILean.Graph` with clusters and node sizes from the label (measured as the page will draw it),
   runs the layered layout and writes laid-out DOT: node `pos`, `width`, `height`; edge `pos` as a B-spline
   through the route's points; cluster `bb` and `lp`. A golden test per fixture graph, and the comparison
   above re-run in CI on the example's and the test projects' graphs.
3. **Switch condition** (decision 112's "ready and measured"): on the test projects' graphs, crossings and
   edge length within 1.1 times dot's, area within 1.25 times, chapter clusters disjoint, every node label
   inside its box in WebKit and Chromium, and the large graph laid out within the fork's existing time limit.
   Until then `dot` stays the default where it is installed and the browser lays out where it is not
   (today's behaviour); the in-process engine can be offered as an option so sites without Graphviz get a
   build-time layout.
4. **Order of work**: (a) PILean: containing clusters and the crossing and compaction passes, measured with
   this harness; (b) PILean: node and edge styling fields; (c) the fork's engine hook on a `feat/` branch;
   (d) the adapter's DOT reader and writer; (e) the measurements again and the owner's decision.

## Not verified

- The `/tmp/pnt7` graph itself (its generated site was gone); the 3,000-node figures are on PILean's synthetic
  graph.
- Times on a quiet machine.
- How the pictures look with labels in dot (the comparison files have none) and in the browser.
