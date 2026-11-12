# WP6-F3: blueprint pages without the network (QA9-313)

2026-11-12, F-3. F-2 found that the Noperthedron site's dependency graph did not draw offline or on
the phone hotspot (`docs/status/WP6-F2.md`, `t1b_web_noper`): every page loaded `marked` from
cdn.jsdelivr.net in its `<head>` (a blocking script), and the graph page loaded D3 and d3-graphviz
from there (`-verso-data/Commands/graph.mjs`).

## Where each request came from

| request | emitted by | fix |
|---|---|---|
| `marked@11.1.1/marked.min.js` in every page's `<head>` | **verso**, the manual genre's page template (`VersoManual/Html.lean`), not verso-blueprint | verso fork |
| `d3@7.9.0/dist/d3.min.js`, `d3-graphviz@5.6.0/build/d3-graphviz.min.js` on the graph page | verso-blueprint, `Commands/graph.mjs` | verso-blueprint fork |

The brief named only the verso-blueprint fork. `marked` cannot be removed from there: verso writes
the tag unconditionally, before any genre hook, and a post-processing pass over the generated HTML
would be a hack nobody upstream would take. So the verso fork got one small change too, in the same
spirit (a vendored copy instead of a CDN) and nothing else. **This is a deviation from the brief**,
recorded here.

## The changes (both on `feat/vendor-web-assets` off each fork's base, merged into `sbs`, pushed to `origin` only)

* **verso** `69f90db7` (`sbs` `af43fa3d`): the highlighting assets (`HighlightedCode.highlightAssets`,
  the only user of `marked.parse`) bring Verso's own vendored `marked` (`vendored-js/marked`, MIT,
  already used by the literate-HTML genre) as `-verso-data/marked.umd.min.js`, with its licence in
  the site's licence information (`Licenses.marked.js`); the CDN tag is gone. The vendored copy is
  marked 17.0.5 (the CDN tag named 11.1.1); the call the hovers make, `marked.parse(str)`, is the
  same in both, and IDEiL's manual has run its docstring hovers on the vendored 17.0.5 since D1
  (it adds the file itself).
* **verso-blueprint** `25a1113b`, `62ff2137` (`sbs` `01221494`): `static-web/vendor/` holds D3 7.9.0
  (ISC) and d3-graphviz 5.6.0 (BSD-3-Clause; it bundles `@hpcc-js/wasm` 2.20.x, Apache-2.0, whose
  WebAssembly module is Graphviz 12.1.0, EPL-1.0, with Expat, MIT), each with its licence files, a
  README (versions, sources, the npm tarballs' `sha512` integrity, which matched the registry) and
  `SHA256SUMS` (the files are byte-identical to what jsDelivr served at the old URLs). The generator
  writes them to `-verso-data/vendor/`; `graph.mjs` resolves its default URLs against its own
  `import.meta.url`; a page's `libraries` option still overrides them. A new `lakefile.lean`
  `input_dir` makes a change of the files rebuild the library. Browser test
  `test_graph_draws_without_the_network`: every request outside the site's server refused, the
  graph draws and asks the network for neither library (the fork's own tests build against upstream
  verso, whose page template still loads `marked`, so the test leaves that request to verso).

Not touched: `VersoBlueprint/Widget.lean` (the infoview widget in an editor, not a site page) still
imports D3, d3-graphviz and KaTeX from jsDelivr; the blog genre's template in verso still has its
CDN `marked`. Both are outside "blueprint pages".

## Fork suites

* verso-blueprint `sbs`: `lake build` and `lake test` exit 0; `./scripts/validate-test-blueprints.sh`:
  panel regression OK, browser **6 failed, 93 passed, 95 skipped**. The baseline was 6 / 92 / 94: the
  same six failures (slides static shell, two graph-layout tests, docstring Markdown, proof-uses
  panel, grouped uses alignment); the new offline test is the one more pass (Chromium) and the one
  more skip (the other browser).
* verso: `lake build VersoManual` exit 0 on the feature branch (the sites below build with `sbs`).

## Test projects

`/tmp/rok5` and `/tmp/noper5` (first on the APFS clones `/tmp/f3-rok`, `/tmp/f3-noper`):
`lake update VersoBlueprint verso subverso` (cache: "No files to download"), `lake build`, `lake exe vbp
build --output _out/site --reproducible` (the originals: into `_out/site.f3`, then swapped in, so a
concurrent copy never saw a half-written site). Pins now: verso `sbs` `af43fa3d`, verso-blueprint `sbs`
`01221494`, subverso `sbs` `7202fb62` (unchanged). `docs/PLAN-6.md` "Test projects" updated.

## Proof: the pages load with the network unavailable

A Playwright (Chromium) run over the built sites served from `127.0.0.1`, every request to anything
else aborted (`internetdisconnected`) and logged:

| site | pages | requests | non-local requests | graph |
|---|---|---|---|---|
| Noperthedron, before (`/tmp/noper5` at verso `bcdd9406`, verso-blueprint `9624b32a`) | index, Dependency Graph | 49, 50 | `marked` on both; `d3` on the graph page | **no node in 30 s**, a page error |
| Noperthedron, after | index, Dependency Graph, The Noperthedron, Ready to Prove, Introduction, Cayley coordinates | 49–55 each | **none** | 69 nodes, 188 ms |
| Rokicki, after | index, Dependency Graph, The main theorem, Ready to Prove, Rokicki's constant | 49–54 each | **none** | 58 nodes, 198 ms |

A text scan of both rebuilt sites finds no `https://cdn…`, `unpkg` or font URL in any HTML, JS, MJS or
CSS file, and no `<script>`, `<link>`, `<img>` or `<iframe>` with a remote source. In IDEiL itself,
`t1b_web_noper` again checks the graph's `<svg>` (the stronger form F-2 had to drop) and that the
flow's pages recorded no resource outside the local server (`performance.getEntriesByType`): PASS
on the new site (22 expects, 15 s); on a copy with the old site it fails at that step, naming
`marked`, `d3` and `d3-graphviz` on cdn.jsdelivr.net (the machine was online, so the `<svg>` step
before it passed there).
