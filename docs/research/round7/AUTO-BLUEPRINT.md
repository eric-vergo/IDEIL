# Auto-blueprint: a blueprint out of the box for any Lean 4.35 repository

Round-7 research, agent B (Opus), 2026-11-12, branch `wt-r7b`. Evidence: the extractor experiment
[`b/autobp/`](b/autobp/AutoBp.lean) and the dependency-graph probes [`b/blackbox/`](b/blackbox/).

## Summary

- **The data comes out of the compiled project alone, quickly, without touching it.** A
  100-line out-of-tree extractor (`b/autobp/AutoBp.lean`), run with `lean --run` and a `LEAN_PATH`
  that only *reads* the project's and its packages' `.lake/build/lib/lean`, imported the Rokicki
  project's environment (5,331 modules, 490,363 constants, Mathlib included) in **4.0 s** (2.1 GB
  peak) and extracted every own declaration — kind, module, line, docstring, sorry flag and the
  dependency edges among them (81 declarations, 232 edges) — in **0.26 s**. On Noperthedron
  (Lean's `module` system, 5,383 modules) it took 12.9 s cold, 180 declarations, 489 edges; the
  bodies were visible there too.
- **What is missing from the `.olean`s** is only what needs elaboration again: semantic
  highlighting and hovers *inside* proofs. The `.ilean` files (JSON: every declaration's range and
  every reference's position) plus the environment's types and docstrings give signatures, hovers
  on names, go-to-definition and source links without re-elaborating; SubVerso's `highlighted`
  facet (re-elaboration) is the opt-in, per-module upgrade.
- **Three products, one data set**: the dependency graph (sorry / proved colouring, clustering by
  module and namespace, an ego-graph view for scale), API pages from docstrings (signature with
  hovers, rendered math, source links, side by side), and a scaffold that writes a real
  verso-blueprint package from the same structure.
- **The black box** at the bottom right of the dependency-graph page is, with high likelihood,
  **Verso's search-highlight bar** (`#highlight-controls`): the site's search box opens results
  with `?terms=…`, and every page opened that way gets a fixed bar of 720 × 45 px at the bottom
  right (`bottom: 10px; right: 10px`), painted in the page background (`rgb(27, 31, 39)` in the
  dark theme). Reproduced on the Noperthedron site; report only, not fixed (§7).

### Top three recommendations

1. **Extract in-process in the engine, read-only, cached per module by the `.olean` hash**: IDEiL
   is built on Lean 4.35, so `ideil-engine` can `importModules` a 4.35 project's build directly
   (the experiment's code, a few hundred lines more); other toolchains get the same extractor as a
   small `lean --run` script under the project's own toolchain. Nothing is written into the
   project, and a project that is not built is told so (the Noperthedron build had 16 of its 148
   modules).
2. **Make the node page the unit**: one page per node with **LaTeX on the left when there is any
   (blueprint node, leanblueprint `\lean{…}` TeX, or math in the docstring) and Lean on the right
   always** (signature, docstring, source excerpt with hovers, status), opened from a graph click
   in a panel and as its own URL. This answers the owner's ask for projects with and without a
   blueprint with one component.
3. **Ship the graph for scale from the start**: collapse to modules (or namespaces) above about
   300 nodes, an ego graph (k hops around a declaration) as the default for large projects, edges
   through compiler-generated helpers resolved to the next real declaration, and layout computed
   at generation time rather than in the page.

## 1. What "out of the box" means here

Open any folder with a Lean 4.35 Lake project and choose *Blueprint: Open* (or *Auto Blueprint*):
with no blueprint in the project, IDEiL builds a site from the compiled code. Constraints from the
brief: **no blueprint imports** in the user's project, **no changes** to its files, Mathlib-sized
dependencies must work, the site must follow the code (freshness).

What exists to build on:

- IDEiL's blueprint services (`manual/Manual/Architecture/Sites.lean`): build with the resident
  `vbp` session, a freshness fingerprint, the in-process static server
  (`Ideil.Project.Serve`), `Reveal in Blueprint` and the web tab's `Lean` button (via
  `data-lean-decls` on nodes or the site manifest), `lean:` / `ideil:` links back into the editor.
- verso-blueprint (fork `sbs`): `DependencyAnalysis` (walks compiled types and bodies through
  "unassociated helpers" to the next blueprint node), `SorryAnalysis` / `ProvedStatus` (body
  access — available, hidden by import, absent — and a certified "no sorry" closure, with a
  theorem about it), `DeclarationSource` (highlighted source per declaration from SubVerso's
  `highlighted` facet), the graph renderer (Graphviz in the page via d3-graphviz), the preview
  runtime, the `@[blueprint]` attribute with `{includeBlueprintModule}` (chapters from tagged
  declarations — but that needs the attribute *in* the user's code).
- SubVerso (fork `sbs`): `highlighted` module facet, declaration lookup by name / position /
  enclosing name (`SubVerso.Module.Decl`, round 5's `feat/declaration-source`), anchors.
- doc-gen4: the reference for API docs. Its recommended setup is a nested `docbuild/` Lake
  project that requires doc-gen4 and the user's library by path, with
  `packagesDir = "../.lake/packages"`, building `:docs` facets (its README) — out of tree, but a
  new directory inside the project and a second Lake workspace writing into the shared packages
  directory.

## 2. Extracting the data without modifying the project

| Route | Writes into the project | Needs | Gives | Cost |
|---|---|---|---|---|
| **A. Read the build directly** (`importModules` with `LEAN_PATH`; the experiment) | nothing | the project built with a known toolchain | every constant: type, value (dependencies, sorry), docstring, declaration ranges, module, extension data; plus `.ilean` references | 4–13 s import (Mathlib), 0.3 s extraction; 2–2.7 GB peak during import |
| B. Lake facet in an out-of-tree workspace (doc-gen4's `docbuild` pattern, in IDEiL's cache directory) | no files, but a second workspace that may build or update shared packages | a lakefile IDEiL writes; Lake | the same, plus per-module caching by Lake's traces | Lake resolution time; risk of Lake touching `.lake/packages` |
| C. Lake facet in the project (`require` a generator) | the lakefile and manifest | the user's consent | the same | the brief rules it out |
| D. Re-elaborate (SubVerso `subverso-extract-mod`, info trees) | nothing if run with `LEAN_PATH` and output to IDEiL's cache | the toolchain; time ≈ compiling the module | semantic highlighting and hovers inside proofs, tactic states | seconds to minutes per module; Mathlib-heavy modules slow |

**Recommendation: A for everything, D on demand per module.** Route A needs no Lake and no writes:
IDEiL already knows the project's toolchain, its packages and its build directory
(`Ideil.Project.Workspace`). For a 4.35 project the engine imports the modules in its own process
(it links `Lean`); for another toolchain, IDEiL runs a small extractor script with that toolchain's
`lean --run` (the API it needs — `importModules`, `ConstantInfo`, `findDocString?`,
`findDeclarationRanges?`, `Expr.getUsedConstants` — has been stable across 4.x releases, but a
version matrix test is needed).

What the experiment found out on the way (`b/autobp/AutoBp.lean`):

- `importModules (loadExts := true)` needs `enableInitializersExecution`, which is `unsafe`
  (`unsafe def main`); without extensions, docstrings and declaration ranges are not available.
- The Noperthedron package's build had only the modules its blueprint imports; the root module
  `Noperthedron` had no `.olean`. The extractor imported the blueprint's root (`Contents`) and
  filtered by prefix. For a project without a blueprint the roots are the default targets'
  modules; unbuilt ones must be reported ("12 of 148 modules not built — Build?") rather than
  silently missing.
- 149 of Noperthedron's 180 declarations and most auxiliary ones have **no docstring**: API pages
  must stand on signatures and source, with the docstring as a bonus.
- Lean's module system (`module` / `public` / `.olean.private`, used by Noperthedron and by the
  4.35 toolchain itself: every toolchain module has `.olean`, `.olean.server`, `.olean.private`)
  did not hide bodies from `importModules` here; verso-blueprint's `BodyAccess.unavailable` case
  shows that it can (an import that loads only the public part). The extractor must say
  "unverified" for such declarations rather than "no sorry" — verso-blueprint's certified closure
  is the right model to reuse.

### The data model (one JSON per module, plus a project index)

```
node: name, kind (theorem/def/structure/inductive/instance/axiom/opaque), module, file, range
      (from .ilean or findDeclarationRanges?), signature (pretty-printed type), docstring,
      status: proved | sorry-here | depends-on-sorry | axiom | opaque | unverified,
      axioms used (Lean.collectAxioms), attributes of interest (@[simp], @[instance], …)
edges: node → node, kind: statement (from the type) | proof (from the value),
       through helpers: auxiliary constants (`_proof_`, `match_`, `.eq_1`, `_private`) resolved
       to the next user-visible declaration (verso-blueprint's frontier walk)
refs: per module, from the .ilean: identifier positions → constant (hovers, links)
```

The experiment dropped edges into internal helpers instead of walking through them; the real
extractor must walk them (otherwise a proof that goes through a `match_` auxiliary loses its
edges).

## 3. The dependency graph

- **Colouring** (reusing verso-blueprint's vocabulary and colours so the two kinds of site look
  alike): proved (green), sorry in this declaration (orange), depends on a sorry (light green with
  an orange ring), axiom / opaque / `implemented_by` (grey), unverified (dashed). Statement edges
  solid, proof edges dashed, as blueprints do.
- **Clustering**: by module (subgraph per file), with a namespace view as an alternative; clusters
  collapse to one node with counts.
- **Scale**: Rokicki 81 nodes and Noperthedron 180 fit one Graphviz layout. A Mathlib-sized
  *project* (hundreds of thousands of declarations) does not: the default view above about 300
  nodes is the module graph (Mathlib's import graph has about 8,600 nodes — still too many for one
  picture, but clusterable by directory), and declarations are reached through search and the
  **ego graph** (the selected declaration, its dependencies and dependents to k hops, k = 1–3).
  Dependencies on *other* packages (Mathlib for a typical project) are not nodes: they are counted
  per node ("uses 37 Mathlib declarations") and listed on the node page.
- **Layout at generation time**, not in the page: verso-blueprint lays the graph out in the browser
  with d3-graphviz (WebAssembly Graphviz); for a generated site, lay out once at build time (a
  Graphviz `dot` run is the fast route; a Lean Sugiyama layout is the pure route, about 1,000
  lines, and is also what a native graph view in IDEiL would need) and ship positioned SVG.
- **Inside IDEiL**: the graph page is a web tab like the blueprint today; a click on a node opens
  the node page (§5); *Reveal in Blueprint* and the toolbar's `Lean` button work on generated sites
  through the same `data-lean-decls` attribute.

## 4. API docs from docstrings

Per module a page in doc-gen4's spirit, per declaration an entry:

- **signature** with every constant linked and a hover (type + docstring) — from the environment
  and the `.ilean` references, no re-elaboration;
- **docstring** as Markdown with **math rendered** (Verso's Markdown path; the math through the
  TeX renderer of `TEX-RENDERER.md` at build time, or KaTeX until then);
- **source**: the declaration's text (range from the `.ilean`), lexically highlighted (IDEiL's own
  Lean lexer or SubVerso's token classes), with a link that opens the editor at the line in IDEiL
  (`lean:source/<path>:<line>:<col>`, already allowed by the web tab's link rules) and a repository
  link outside IDEiL;
- **side by side**: docstring and statement on the left, source on the right (the layout the test
  projects' local side-by-side edits use; `SBS.png` in the owner's checkout shows the target look:
  informal statement left, highlighted Lean with hovers right);
- **status and uses**: proved / sorry, the declarations it uses and is used by, with links into
  the graph.

Reuse: Verso's manual genre already renders `{docstring}` blocks from an environment (IDEiL's own
API reference does this for 7,216 declarations: `docs/decisions/WP6-D4-api-and-provenance.md`), but
it does so by importing the documented modules *into the document's own build*, which for a user's
project means the document must require it — route C. The generated site therefore renders its
pages from the extracted JSON with Verso's HTML output library (`verso-html`) and the blueprint's
page runtime, not by elaborating a Verso document over the user's modules.

## 5. The node page: LaTeX beside Lean when there is LaTeX, Lean always

The owner's ask, as a design:

| Where the LaTeX comes from | Detected by | Left column | Right column |
|---|---|---|---|
| a verso-blueprint node of the project (`:::theorem` with `(lean := …)`) | the project's built blueprint site / manifest (`BlueprintManifest`) | the node's informal statement and proof | the Lean declaration(s) |
| a leanblueprint (plasTeX) project: `blueprint/src/*.tex` with `\lean{Name}` and `\uses{…}` | the files exist; a small TeX scanner (environments `theorem`/`lemma`/`definition`/`proof`, `\lean`, `\uses`, `\label`, `\leanok`) | the TeX statement rendered as math + text | the Lean declaration |
| the declaration's docstring contains `$…$` | `MathScan` over the docstring | the docstring, rendered | the Lean declaration |
| nothing | — | (no column: the page is Lean only, full width) | signature, docstring, source with hovers, status, uses / used by |

The Lean column is always there: signature with hovers, docstring, the source excerpt
(highlighted, with name hovers from the `.ilean`), status badge with the sorry location, axioms,
"Open in editor". A click on a graph node opens this page in the graph's side panel (verso-
blueprint's `bp_graph_preview` panel, `Dependency-Graph/index.html`, already shows node previews
there) and as its own URL, so links and *Reveal* can target it.

For **real blueprints** the same change is a fork change in verso-blueprint: the graph preview
panel renders the node's informal statement and, beside it, the Lean side from
`DeclarationSource` (which already loads highlighted declaration source for nodes); the test
projects' local side-by-side layout is the model to upstream into the fork's `sbs` branch.

## 6. Freshness

- **Key**: per module the hash of its `.olean` (Lake writes `X.olean.hash` next to each; the
  experiment's build has them), plus the toolchain, the generator's version and the options.
- **Incremental**: a module whose hash is unchanged keeps its JSON; graph assembly and layout
  over the JSON are fast (sub-second for Rokicki-sized projects; layout is the cost for big
  graphs). A save → `lake build` (IDEiL's build) → changed hashes → regenerate those modules →
  reload the open pages, with the stale banner IDEiL already shows for blueprints
  (`Ideil/UI/BlueprintFresh.lean`).
- **Where**: the generated site and caches live in IDEiL's cache directory
  (`~/Library/Caches/ideil/autobp/<hash of the project's real path>/`, the scheme
  `Ideil.Project.BlueprintCache` uses), never in the project.
- **Unbuilt modules**: listed on the site's front page with a *Build* action; the graph marks
  their nodes as unknown rather than leaving them out.

## 7. The black box at the bottom right of the dependency-graph page

Owner's report: a black box at the bottom right of the dependency-graph page. Investigation on
the Noperthedron site (`/tmp/noper5/_out/site/html-multi/Dependency-Graph/index.html`), read and
rendered headless in Chromium at 1440 × 900 and 1000 × 700, light and dark
(`b/blackbox/probe.mjs`, `probe2.mjs`). Nothing was changed.

**Most likely cause: Verso's search-highlight bar.** `-verso-search/search-highlight.js` creates
`<div id="highlight-controls">` (◀, a count such as `0/4`, ▶, ✖) on any page whose URL has a
`terms` query parameter, which is how the site's search box opens a full-text result.
`-verso-search/search-highlight.css` places it `position: fixed; bottom: 10px; right: 10px;
width: 50%; min-width: 400px` with `background: var(--verso-background-color, white)`. Opening
`Dependency-Graph/?terms=graph` shows it: a 720 × 45 px bar at (710, 845) in a 1440 × 900 window,
**`rgb(27, 31, 39)` in the dark theme** — a dark box at the bottom right of the page, over the
"Blueprint Summary →" link (capture: `b/blackbox/terms-dark.png`; without the query: `b/blackbox/graph-dark-1440.png`; the box's buttons are
low-contrast, so it reads as an empty dark rectangle). It stays until ✖ is pressed and comes back
with every search-opened page. A side effect visible in the same capture: the highlighter wraps
the match in the "Graph options" button and the space disappears ("Graphoptions").

**Ruled out or less likely:**

- verso-blueprint's style switcher `#bp-style-switcher` is also `position: fixed; right: 1rem;
  bottom: 1rem`, but on these sites the sidebar script moves it into the sidebar
  (`.bp_sidebar_controls #bp-style-switcher { position: static }`), and at narrow widths a media
  query hides it; it is not at the bottom right in any capture.
- The graph canvas `.bp_graph_canvas { resize: vertical; overflow: hidden }` puts a native resize
  grip at its bottom-right corner (about (1410, 820) at 1440 × 900). Chromium draws two diagonal
  lines; WebKit, which IDEiL's web tabs use, paints its own resizer and was **not** tried here.
  If the box is small (about 15 px) and sits just above the "← Ready to Prove / Blueprint Summary
  →" row rather than over it, this grip is the cause instead.
- IDEiL's overlay holes (`c/ideil_gui_webview4.m` masks a docked page where a toast, menu or
  hover is): a toast sits at the bottom right too; a hole without its toast would show the GL
  view's background. The code keeps holes and toasts in the same frame state
  (`PxChrome.overlayRects` ⊇ `PxDialog.toasts`), so this is unlikely, but it would only show in
  IDEiL, not in a browser.

**Deciding check for the owner** (one minute): does the URL of the page with the box contain
`?terms=`? If yes, it is the search bar (a Verso fork fix: dismiss it on load when the term has no
match on the page, restyle it for the dark theme, or open search results without it). If the box
also appears in Safari on a plain `Dependency-Graph/` URL, it is the resize grip (fork fix:
`resize: none` or a styled `::-webkit-resizer`). If it appears only in IDEiL and goes away when
the toast closes, it is the hole.

## 8. Upgrade path: scaffold a real Verso blueprint

From the same data, *Blueprint: Create from Code* writes a verso-blueprint package **next to** the
user's library (a new `blueprint/` directory with its own lakefile, as the Rokicki project does), so
the library itself is unchanged and the step is explicit:

- `blueprint/lakefile.lean` requiring the project by path, verso-blueprint (fork pin) and Mathlib
  as the project does; `lean-toolchain` copied;
- one chapter per module (or per cluster the user picked in the graph), in dependency order;
- per declaration a node: `:::definition` / `:::theorem` / `:::lemma` with `(lean := "Name")` and a
  generated label, the docstring as the informal statement (else a `TODO` paragraph), and
  `:::proof` stubs for theorems; statement edges become `uses` automatically through
  verso-blueprint's automatic dependency inference (`DependencyAnalysis`), so the scaffold does not
  have to write them;
- a top-level file with the Dependency Graph, Summary and Ready-to-Prove pages;
- for leanblueprint projects: the TeX statements carried over (plasTeX environments to Verso
  directives, `\lean` to `(lean := …)`, `\uses` kept as manual uses), the route verso-blueprint's
  "external TeX attachments" already anticipate.

After that, the project is an ordinary blueprint project and IDEiL's existing build, freshness and
serving apply. LeanArchitect (an `@[blueprint]`-attribute tool that extracts tagged declarations to
leanblueprint TeX) and verso-blueprint's own `{includeBlueprintModule}` are the prior art for
"blueprint from code"; both need the attribute in the user's code, which the scaffold avoids.

## 9. Staged plan

Sizes are relative: S (small), M (medium), L (large); no time estimates.

| Stage | Deliverable | Size (S/M/L) |
|---|---|---|
| 1 | extractor in `ideil-engine` (4.35 in-process; `lean --run` script for other toolchains), per-module JSON cache by `.olean` hash, helper walk, status with "unverified", `.ilean` references; tests on the two test projects and a fixture with sorries, axioms, `module` files | M |
| 2 | generated site: graph (module clusters, ego graph, build-time layout), node pages with Lean column, API pages per module, search; served by `Ideil.Project.Serve`; `Reveal` / `Lean` button integration; freshness and reload | M |
| 3 | LaTeX column: blueprint manifest, leanblueprint TeX scanner, docstring math; the same side-by-side panel in the verso-blueprint fork for real blueprints | M |
| 4 | scaffold (*Create from Code*), incl. leanblueprint import | M |
| 5 | on-demand semantic highlighting (SubVerso re-elaboration of one module into the cache) and a native graph view in IDEiL (optional, needs a Lean graph layout) | M |
| fix | the search bar's behaviour on graph pages (§7), in the Verso fork, once the owner confirms the cause | S |

## 10. Scale notes for Mathlib-sized dependencies

Measured: importing an environment with Mathlib takes 4.0 s warm / 12.9 s cold and 2.1–2.7 GB
peak; extracting own declarations is negligible. Implications: extraction runs in the engine
worker (which is already sized and supervised for Mathlib: `IDEIL_WORKER_MAX_RSS_MB`), once per
change of the build, not per page; the import is shared with any later extraction in the same
session; for a project that *is* Mathlib, per-module extraction (import each module's closure in
turn) is too slow, and one import of the whole library plus a per-module JSON pass is the route
(doc-gen4 has the same shape). Agent C's scale study is the place to measure the Mathlib-as-project
case.

## Not verified

- The extractor's numbers are from two projects on one machine, warm and cold page cache; the
  Mathlib-as-project case was not run (no extra downloads).
- That `importModules` hides bodies under some import of `module` files (verso-blueprint's
  `BodyAccess.unavailable`) — not reproduced here.
- The black box: the search-bar cause is reproduced in Chromium, not in IDEiL's WebKit, and the
  owner's exact view (URL, theme, window size) is unknown; the WebKit resize grip was not
  rendered.
- The extractor API's stability on other 4.x toolchains; the leanblueprint TeX format beyond its
  well-known macros; doc-gen4's setup from its README only.
- Sizes are estimates.
