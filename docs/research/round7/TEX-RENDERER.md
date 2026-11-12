# A pure-Lean TeX math renderer at KaTeX parity

Round-7 research, agent B (Opus), 2026-11-12, branch `wt-r7b` from main `fb090bb9`. For Eric, to
choose from. Evidence and the throwaway spike are under [`b/`](b/): the layout spike
[`b/texspike/`](b/texspike/README.md), KaTeX's function list as a table
[`b/katex-functions.tsv`](b/katex-functions.tsv).

## Summary

- **It is feasible, and the spike says the hard part is volume, not uncertainty.** A 230-line Lean
  spike that transcribes KaTeX's rules for symbols, spacing, scripts (TeXbook rule 18) and
  fractions (rule 15), with KaTeX's own metric tables, gives **the same height and depth as KaTeX
  0.19.1 to 1e-4 em and the same width to 0.0016 em on 20 formulas in text and display style**,
  measured against the vendored KaTeX in a headless browser. Parse plus layout costs **about
  2.4 µs a formula**; KaTeX in the offscreen web view takes 717–732 ms for the first batch after
  launch and 18 ms for one new formula (`docs/status/WP6-M2.md`).
- **"KaTeX parity" is a list you can count**: KaTeX's support table has 1,130 rows of which about
  1,000 are supported (`b/katex-functions.tsv`), built from 47 function modules, 649 symbol
  definitions, 336 macros and 18 environments. Parity is tracked by generating that list from
  KaTeX's sources and gating on it, and proved by a differential test against KaTeX itself.
- **Recommended shape**: its own Lake package (working name `TexMath`), depending on `Init` and
  `Std` only (so IDEiL's UI core, which may not import `Lean.*`, can use it, and so can the Verso
  forks), with KaTeX's fonts and generated metric tables, laying out to a back-end-neutral display
  list (positioned glyphs, rules, paths). Three back ends: glyph runs through the GUI's existing
  text path, the same inside hovers and the infoview, and KaTeX-compatible HTML at site build time
  in the Verso forks.
- **Size**: L to parity in the editor (stages 1–4 below, each M), M more for the web back end in
  the forks (Sizes are relative: S (small), M (medium), L (large); no time estimates.); it can ship in stages behind a fallback to today's KaTeX, so every
  stage is useful on its own.

### Top three recommendations

1. **Build it as a KaTeX port, not a fresh TeX**: same parser semantics, same rules, same metric
   tables, same fonts (MIT). Parity then means "the same numbers", which a differential test can
   check formula by formula; an OpenType-MATH engine (Typst's route) cannot reach KaTeX parity by
   construction.
2. **Lay out synchronously in `prepareFrame`** and draw glyphs directly: the 2.4 µs layout removes
   the asynchronous bitmap round trip, the placeholder phase and the late re-layout that the
   display map has to absorb today, and formulas follow theme and zoom for free.
3. **Start with the differential harness and the parser** (stage 1): the harness from the spike
   (`b/texspike/diff.mjs`) grown to the KaTeX screenshot corpus, the support table's 1,130
   examples, the 752 formulas of the two blueprint sites and about 2,300 in Mathlib's docstrings,
   then the parser and macro expander with KaTeX's exact error messages. Stage 1 alone replaces
   KaTeX's error squiggles and costs nothing visible if the later stages are cut.

## 1. What there is today

| Surface | How math is shown | Numbers |
|---|---|---|
| GUI editor (Lean comments, docstrings, Markdown, Verso roles) | `Ideil/Lang/MathScan.lean` finds spans; `Ideil/UI/DisplayMap.lean` maps buffer columns to cells; `c/ideil_gui_math.m` typesets batches of 16 in one offscreen `WKWebView` running vendored KaTeX 0.19.1 (`vendor/katex/page.html`), snapshots each formula, crops it, un-premultiplies it and stores it in the image store (`c/ideil_gui_imgmem.c`); the answer comes back on a later frame and the line is laid out again at the bitmap's size | cold 717–732 ms (web process, page, fonts, 9 formulas); warm 18 ms one formula; keystroke frame with 420 formulas 16.86 ms (vsync); 600 KB of KaTeX in the bundle |
| GUI Markdown preview | the same scanner, keys and renderer | as above |
| Hovers, infoview | no math: TeX shows as source | — |
| Terminal UI | Unicode approximation (`Ideil/Lang/TexUnicode.lean`, 271 lines) | stays (brief) |
| Manual and blueprint sites | client-side KaTeX: Verso emits elements of class `math inline` / `math display` and `-verso-data/katex/math.js` calls `katex.render` on page load; verso-blueprint emits `bp_math` elements plus a per-node TeX *prelude* (macros) that its page script prepends | Verso's KaTeX is **0.16.22**, the editor's 0.19.1 (`docs/THIRD-PARTY.md`): two versions today. 576 math elements on the Noperthedron site, 176 on Rokicki's |

What the native renderer costs in non-Lean code: `c/ideil_gui_math.m` (98 lines of Objective-C),
`vendor/katex/page.html`, `katex.min.js` (third-party), the WebKit dependency for a non-web
feature, and the asynchronous protocol in `Ideil/UI/MathImg.lean` / `MathView.lean`.

## 2. What "KaTeX parity in math mode" means

Four properties, each testable against KaTeX itself (pinned: 0.19.1, the version IDEiL ships):

1. **Acceptance**: the renderer accepts exactly the inputs KaTeX accepts in math mode, with the
   same options IDEiL uses (`throwOnError`, `strict: "warn"`, `trust: false`, macros), and rejects
   the others **with KaTeX's message and position** (IDEiL shows the message in a squiggle hover).
2. **Structure**: the same boxes. Height, depth and width of every formula, and the position of
   every glyph and rule, within 1e-3 em (KaTeX itself rounds to 1e-4 em in its CSS).
3. **Glyphs**: the same glyph from the same font face for every symbol (KaTeX's 20 faces: Main,
   Math, AMS, Caligraphic, Fraktur, SansSerif, Script, Typewriter, Size1–4, in their weights).
4. **Pixels**: rendered at 2× in IDEiL's text path, the formula matches KaTeX's rendering in WebKit
   within an anti-aliasing tolerance (the golden-image comparator `tests/gui/golden_cmp.py`'s
   approach).

Text mode inside math (`\text{…}`, `\mbox`) is included to the extent KaTeX supports it (it is
small: no line breaking, no paragraphs). **Not** included: KaTeX's MathML output (an accessibility
back end can come later from the same tree), `\href`/`\url`/`\includegraphics` (off in IDEiL
today: `trust: false`), and the `\html*` extensions beyond `\htmlClass` for the web back end.

### The function list and how to track it

KaTeX documents its functions twice: alphabetically (`docs/support_table.md`, 1,130 rows; parsed
into [`b/katex-functions.tsv`](b/katex-functions.tsv): about 1,000 supported, about 130 listed as
unsupported, deprecated or aliases) and by kind (`docs/supported.md`: accents, delimiters,
environments, HTML, letters and Unicode, layout, logic and sets, macros, operators, relations,
arrows, special notation, style / colour / size / font, symbols, units). The implementation
behind them (KaTeX's `src/`, now TypeScript on main; 0.19.1 is what IDEiL vendors):

| Source | What it defines | Count (main, 2026-11-12) |
|---|---|---|
| `src/symbols.ts` | symbol → (font, group, replacement code point) in math and text mode | 649 `defineSymbol` calls (many in loops: the real count of symbols is higher) |
| `src/macros.ts` | built-in macros (`\neq`, `\dots`, `\colon`, `\operatorname`, AMS aliases …) | 336 `defineMacro` |
| `src/functions/*.ts` | the functions with arguments: `genfrac`, `sqrt`, `op`, `supsub`, `accent`, `delimsizing`, `color`, `font`, `sizing`, `styling`, `text`, `operatorname`, `arrow`, `enclose`, `horizBrace`, `html`, `phantom`, `smash`, `lap`, `raisebox`, `rule`, `kern`, `mclass`, `mathchoice`, `cr`, `def`, `char`, `pmb`, `vcenter`, `verb`, `tag`, `environment` … | 47 modules |
| `src/environments/*.ts` | `matrix` (and `p`/`b`/`B`/`v`/`V`/`small`/`*`), `array`, `cases`, `rcases`, `aligned`/`align`, `alignat`, `gather`, `gathered`, `equation`, `split`, `subarray`, `CD` | 18 public environments |
| `src/fontMetricsData.js` | per face, per code point: depth, height, italic correction, skew, width (em) | 18 faces, 96 KB of JSON-like text |
| `src/fontMetrics.ts` | TeX's σ and ξ font parameters for text, script and scriptscript size | 30 parameters × 3 |
| `src/svgGeometry.ts`, `src/stretchy.ts` | SVG paths for radicals, stretchy arrows, braces, `\widehat` … | a few hundred paths |
| `src/spacingData.ts` | inter-atom spacing table | 8 × 8 classes |

**Tracking parity** — a generated ledger, gated like IDEiL's other ledgers:

- A small generator (Python, build-time only, like `scripts/gen-abbrev.py`) reads KaTeX's
  `symbols.ts`, `macros.ts`, the `names:` arrays of `functions/*.ts` and the environment names, and
  writes `TexMath/Parity.lean`: every KaTeX name with its kind. The Lean package registers its
  implemented names; a test fails if a KaTeX name is neither implemented nor on an explicit
  "not yet" list with a reason. The not-yet list is the progress bar, and the support table's
  "Rendered" column gives one example per name for the differential test.
- The tables (metrics, σ/ξ, symbols, spacing, SVG paths) are **generated, not transcribed**, from a
  pinned KaTeX tag, so an upgrade of KaTeX is: regenerate, run the differential suite, port the
  changed rules (`git diff` of KaTeX's `src/functions` between the two tags names them).

## 3. Architecture

```
 TeX string ─▶ Lexer ─▶ MacroExpander ─▶ Parser ─▶ ParseNode tree  (KaTeX's 'parseTree')
                 (catcodes,   (\def, \newcommand, \gdef,   (math / text mode, functions
                  control     \let, #1…#9, \expandafter,   with typed arguments, environments,
                  sequences)  \noexpand, prelude macros)   errors with positions)
                                                 │
                                   Layout (Options: style, size, font, colour)
                                   TeXbook Appendix G as KaTeX implements it
                                                 │
                              Box tree: HBox / VBox / Kern / Glue / Rule / Glyph / Path
                                                 │
                         DisplayList: positioned glyphs (face, glyph, size, x, y),
                         rules (rectangles), paths (SVG path data, transform), colour runs
                       ┌─────────────────────────┼──────────────────────────────┐
             GUI glyph ops (editor,       Raster (alpha bitmap, Lean)     HTML (KaTeX markup +
             Markdown, hovers, infoview)  for tests and image export      KaTeX CSS) / SVG
```

Design choices, each with its reason:

- **Port KaTeX's parser and macro expander faithfully** (`Lexer.ts`, `MacroExpander.ts`,
  `Parser.ts`, `defineFunction` argument types). Acceptance and error messages are where users
  notice differences first, and the blueprint sites depend on macro preludes (the Noperthedron
  site's nodes carry `data-bp-tex-prelude` macros). The expander's semantics (expansion limits,
  `\gdef` scope, `\@ifnextchar`-style internals that `macros.ts` uses) are TeX-like and must be
  copied, not reinvented.
- **Layout to boxes, not to CSS.** KaTeX's output is HTML/CSS spans whose geometry the browser
  computes (vlists with `top:` offsets, struts, `em` sizes per sizing class). The Lean layout
  computes the geometry itself, which is what the spike does, and the HTML back end then emits
  KaTeX's markup *from the computed tree* so a browser with KaTeX's CSS draws the same thing.
  This duplicates a few of KaTeX's conventions (null delimiters at the base size, `mtight`,
  `scriptspace` as a margin) and the differential test is what keeps them honest — the spike's
  first run found one (a nested fraction 0.071 em too narrow because KaTeX's null delimiters do
  not scale with the style).
- **Floats or fixed point**: the spike uses `Float` in em. For deterministic output across
  platforms (and for proofs, if wanted later: agent C's topic) a fixed-point em (for instance
  1/65536 em, TeX's `sp` idea) is better; KaTeX's own numbers are decimal fractions with 4–5
  digits, so fixed point at 2⁻¹⁶ em loses nothing. Recommendation: fixed point from stage 2 on.
- **Glyph identity by code point and face**, as KaTeX's metrics are keyed: the back ends turn
  (face, code point) into a glyph id of the font file (a `cmap` lookup, in Lean or by the
  platform's font API).

## 4. Layout: TeXbook Appendix G and what KaTeX changes

KaTeX's builders cite Appendix G's rules by number; the port follows them module by module:

| Appendix G | KaTeX module | Notes for the port |
|---|---|---|
| Rules 1–6 (atom classes, bin → ord) | `buildHTML.ts` (`buildExpression`) | spike: done |
| Rule 8 (accents), 12 (accent placement with skew) | `accent.ts`, `accentunder.ts` | skew from the metrics table |
| Rule 11 (radicals) | `sqrt.ts`, `delimiter.ts` | KaTeX draws the radical as an SVG path sized to the content (not stacked glyphs): needs the Path primitive |
| Rule 13 (operators, limits), 13a | `op.ts` | display-style big operators from Size2; `\limits` / `\nolimits` |
| Rule 15a–e (fractions, `\atop`, `\choose`, `\genfrac`) | `genfrac.ts` | spike: `\frac` done; delimiters per style (`delim1`/`delim2`) |
| Rule 17 (sub-/superscript placement after the nucleus) | `supsub.ts` | spike: done, incl. italic correction and `scriptspace` |
| Rule 18a–f | `supsub.ts` | spike: done |
| Rule 19 (`\left … \right`), delimiter construction (TeXbook ch. 17, `\delimitershortfall`, `\delimiterfactor`) | `delimsizing.ts`, `delimiter.ts` | sizes from Size1–4, then stacked pieces (top, repeat, middle, bottom) for larger ones: TeX's extensible recipe; KaTeX uses SVG for some (`\vert` stacks are spans) |
| Rule 20 (inter-atom spacing) | `spacingData.ts` | spike: the pairs the corpus needs; the full 8 × 8 table is data |
| Arrays (TeXbook ch. 22, `\halign`) | `environments/array.ts` | column alignment, `\hline`, `\arraystretch`, `\jot`; the largest single module |
| Stretchy arrows, braces, `\widehat`, `\overrightarrow`, `\xrightarrow` | `stretchy.ts`, `svgGeometry.ts` | SVG paths scaled horizontally: Path primitive with a transform |

The rest is options plumbing (`Options.ts`: style, size index, font family/shape/weight, colour,
`maxSize`, `minRuleThickness`) and font selection (`buildCommon.ts`: `mathnormal` vs `mathit`
vs `boldsymbol`, Unicode letters via `wide-character.ts`).

**What the spike settled.** `b/texspike/Spike.lean` with `Metrics.lean` (a 193-line slice of
`fontMetricsData.js`, generated by `gen_metrics.py`) and `diff.mjs` (KaTeX in headless Chromium,
reading KaTeX's strut height and depth and measuring the width):

| | text style (20 formulas) | display style (20 formulas) |
|---|---|---|
| worst \|Δ\| height | 0.0001 em | 0.0001 em |
| worst \|Δ\| depth | 0.0000 em | 0.0000 em |
| worst \|Δ\| width | 0.0016 em | 0.0016 em |

(`b/texspike/result-text.txt`, `result-display.txt`; the width difference is the browser's glyph
advance rounding at 48 px.) The corpus is small and only covers ords, bins, rels, scripts and
fractions, so it settles the *method* (transcribing rules and tables reproduces KaTeX's numbers)
and the *speed* (2.4 µs per formula for parse + layout, compiled, with a linear-scan metrics
lookup and string-keyed parameters — a real implementation is faster), not the coverage.

## 5. Fonts and licences

| Option | Faces | Licence | Metrics source | KaTeX parity |
|---|---|---|---|---|
| **KaTeX fonts** (recommended) | 20 faces (Main, Math, AMS, Caligraphic, Fraktur, SansSerif, Script, Typewriter, Size1–4) in ttf / woff / woff2; IDEiL vendors the woff2 (`vendor/katex/fonts/`) | MIT (KaTeX's `LICENSE` and the `katex-fonts` repository's `LICENSE`, both Khan Academy) | `fontMetricsData.js`, generated by KaTeX from the TFM files: a table to generate into Lean | by construction |
| Latin Modern Math | one OpenType MATH font | GUST Font License (LPPL-like) | its `MATH` table (constants, italics, kerns, variants, assembly) | no: different metrics and design |
| STIX Two Math | one OpenType MATH font | SIL OFL 1.1 | `MATH` table | no |
| New Computer Modern Math (Typst's default) | OpenType MATH | GUST / OFL | `MATH` table | no |

The recommendation is the KaTeX fonts with generated tables: no font parsing at run time beyond
what the back end needs to draw (a `cmap` lookup and the outlines or the platform's rasteriser),
100 KB of tables, and parity for free. An **OpenType MATH back end** is a worthwhile later option
(Typst's layout code shows the shape: `font.math().radical_vertical_gap` and friends in
`crates/typst-layout/src/math/radical.rs`): it would need a `MATH`-table reader in Lean (the
table is documented and regular; about 1,000–1,500 lines) and would give other fonts — but not
KaTeX's look. Keep the layout's font parameters behind one interface (σ/ξ constants, per-glyph
metrics, delimiter variants and assemblies) so both can plug in.

Two font-format facts that matter for the back ends:

- IDEiL vendors only **woff2** files today. raylib and stb_truetype read TrueType, not woff2
  (Brotli-compressed); CoreText reads woff2 on recent macOS but that was not verified here. The
  simplest route is to vendor KaTeX's **ttf** files too (KaTeX ships them in `dist/fonts/`, same
  licence) for the native back end.
- A **pure-Lean glyph rasteriser** (TrueType `glyf` quadratic outlines, non-zero winding,
  coverage anti-aliasing) is about 800–1,200 lines and is the piece that makes the math path
  independent of CoreText, which matters for `PORTING.md` and `NON-LEAN-PORTING.md`. It is not
  needed for the first stages on macOS.

## 6. The back ends

### 6.1 Editor and Markdown preview (GUI): glyph runs, no web view

Today the GUI asks for a bitmap and lays the line out again when it comes. With a synchronous Lean
layout:

1. `prepareFrame` lays out each formula on screen (cached by the key `MathImg.key` already uses:
   TeX, display, size, colour, scale — minus colour and scale, which no longer change the layout),
   so `⌈width / cell width⌉` is known in the same frame. `MathImg`'s pending state, the
   placeholder phase and the late re-layout go away; `DisplayMap` keeps its contract (a span is a
   number of cells, a display block a number of rows).
2. The formula is drawn as a **display list in window coordinates**: new backend operations, in
   the same family as `ChromeOp` (`Ideil/Term/Screen.lean`), which today places text and rectangles
   on whole points:
   - `glyph (face, glyphId, size, x, y)` with positions in 1/64 point, colour per run;
   - `rule (x, y, w, h)` with fractional extent (fraction bars are 0.04 em: 0.5 pt at 13 pt);
   - `path (id, transform)` for radicals and stretchy pieces: rasterised once per (path, size,
     scale) to an alpha mask in Lean and drawn through the existing in-memory image store
     (`c/ideil_gui_imgmem.c`), or drawn as triangles if a tessellator is preferred.
3. The native side gains one loader for the KaTeX faces (from files: CoreText today, raylib's
   `LoadFontEx` with exact code points or the Lean rasteriser later) and one draw call for a glyph
   at a sub-pixel position. The text atlas code (`c/ideil_gui_uitext.c`, `c/ideil_gui_ct.m`)
   already does glyph-by-glyph drawing on device pixels; it needs a face table and fractional
   origins, a few dozen lines of C/ObjC.

Alternative kept open: **render the display list to a bitmap once** (in Lean, with the Lean
rasteriser, or into a render texture) and keep today's bitmap protocol. It changes less in the
backend but keeps the cache and gives up crisp zoom; it is the natural route if the GUI moves to a
pure-Lean software renderer (`NON-LEAN-PORTING.md` §3).

The terminal UI keeps `TexUnicode` (brief). The same parser can improve it later (the
approximation would read the parse tree instead of scanning text), at no risk to the GUI.

### 6.2 Hovers and the infoview

Hover and infoview text is Markdown from the server (docstrings with `$…$`) and goal displays.
Today `PxHover` / `PxInfoBody` lay text out in lines of the UI font (`UiMetrics`). The change:

- run `MathScan` over the hover's and infoview's Markdown (the scanner already handles Markdown),
- lay each formula out, and place it as an inline box in the text line (a line's height becomes
  the maximum of the text line box and the formulas' height + depth; display formulas get their
  own block),
- draw with the same glyph operations, clipped to the hover box.

The work is in the line layout of two painters (they assume one line height today) and in hit
testing (a click in a hover's link must still land). The infoview's *goal* display is Lean
syntax, not TeX, and is out of scope; only docstrings and messages that carry `$…$` change.

### 6.3 Web pages (manual and blueprint), at site build time — work in the Verso forks

Today both sites ship KaTeX's JavaScript and render on page load. At build time instead:

- **Verso** (`verso` fork): the math inline/block in the HTML genre emits `math inline` / `math display` elements
  plus `math.js`. Replace with a call into `TexMath` that returns KaTeX-compatible HTML (the
  `katex-html` span tree with the computed `vlist` offsets and struts) and ship KaTeX's **CSS and
  fonts only**; no script. Pages render without JavaScript, search snippets and print get math,
  and the site's KaTeX (0.16.22) and the editor's (0.19.1) become one renderer. A switch keeps the
  client path for formulas `TexMath` rejects (render the source with an error class, as KaTeX's
  `throwOnError: false` does).
- **verso-blueprint** (`verso-blueprint` fork): `bp_math` nodes with their preludes go through the
  same function at build time; the prelude becomes the macro environment of the expander (the
  per-node prelude table moves from the page into the build). The LaTeX column of the
  side-by-side view (see `AUTO-BLUEPRINT.md`) uses it too.
- **SVG** is a second web back end from the same display list (standalone images, Open Graph
  cards, PDF via a later path), not needed for the sites.

Fork work stays on the `sbs` branches, pushed to `origin` only, like round 6's.

## 7. Tests

| Layer | What | Source of truth | Size |
|---|---|---|---|
| Acceptance | parse ok / error, error message and position | KaTeX 0.19.1 run in Node (`katex.renderToString` with IDEiL's options; Node, not a browser, is enough) | all corpora below |
| Structure | per formula: height, depth, width; per glyph: face, code point, position; per rule: box | KaTeX in headless Chromium or WebKit: the strut, then `Range.getClientRects` on every text node and rule span | all corpora |
| Pixels | 2× renders compared with a tolerance | KaTeX in WebKit (IDEiL's own `WKWebView` in a test hook, or Playwright's WebKit) vs the GUI's glyph path (`IDEIL_GUI_SCALE=2` shots) | a few hundred: the screenshot corpus and a sample |
| Unit | rules in isolation (each Appendix G rule, spacing pairs, delimiter choice) | expected numbers from KaTeX | small |

Corpora: KaTeX's screenshotter cases (`test/screenshotter/ss_data.yaml`, 128 named cases, each a
hard formula), KaTeX's `katex-spec` unit tests (parse and error cases), the support table's 1,130
examples (`b/katex-functions.tsv`, one per name), the 752 formulas of the two blueprint sites
(576 Noperthedron, 176 Rokicki, with their preludes), about 2,300 `$…$` / `$$…$$` in Mathlib's
docstrings (counted in `/tmp/rok5`'s Mathlib: 2,087 inline, 199 display in 8,624 files), and the
formulas of IDEiL's own manual and tests. The harness is test tooling (Node + Playwright, like
`tests/harness/`), listed in `docs/PURITY.md`'s test group; the expected values can be recorded
once per KaTeX version into fixture files, so the Lean test suite runs without a browser and the
browser runs only when KaTeX is upgraded.

**Gate**: a parity report per stage (accepted / rejected-as-KaTeX / mismatched, per corpus), and
the CI rule "no mismatch on a formula that matched before".

## 8. Performance budget

| Measure | Today (KaTeX in WKWebView) | Budget for TexMath |
|---|---|---|
| First formula after launch | 717–732 ms (9 formulas) | ≤ 30 ms (font face load + layout) |
| One new formula, warm | 18 ms (asynchronous) | ≤ 0.05 ms layout + draw in the same frame (spike: 0.0024 ms layout) |
| Keystroke frame with 420 formulas on screen | 16.86 ms (one vsync interval) | unchanged: one 60 Hz frame; layout cached by key, only changed formulas laid out |
| Worst single formula (a 10 × 10 matrix with `\left…\right`) | not measured | ≤ 1 ms |
| Memory | web content process (not measured here) + bitmaps up to 64 MB / 2048 entries | tables ~0.2 MB; glyph atlas pages per face and size; no per-formula bitmaps |
| Site build | client-side: 0 at build, KaTeX on every page load | ≥ 10,000 formulas / s at build time |
| Bundle | 600 KB KaTeX JS/CSS/fonts in the app, more in each site | fonts (ttf + woff2) ~1 MB, no JS |

## 9. Package boundary

- **Its own Lake package and repository** (working name `TexMath`; the owner's account), Apache
  2.0 for the Lean code with KaTeX's MIT notice for the ported algorithms and generated tables
  (a port of KaTeX's code is a derivative work: keep `vendor/licenses/KaTeX-MIT.txt`-style notice
  in the package and in IDEiL's credits).
- **Imports `Init` and `Std` only.** IDEiL's layer gate forbids `Lean.*` in the UI core
  (`scripts/layers.txt`); a renderer that imported `Lean` would have to live in the shell layers.
  The parser does not need the `Lean` library.
- **No IDEiL dependency.** IDEiL requires it (by git, pinned, or by path during development);
  the Verso forks require it for the web back end. The display list is its public output, plus
  `toHtml` (KaTeX markup) and `toSvg`; the GUI drawing stays in IDEiL.
- **Fonts** are data of the package (a `fonts/` directory and generated tables); IDEiL's bundle
  copies the files it needs.
- **Public API sketch**: `TexMath.parse (src : String) (opts : Options) : Except ParseError Tree`,
  `TexMath.layout (t : Tree) (style : Style) (size : Float) : Box`, `Box.toDisplayList`,
  `Box.toHtml`, `Box.toSvg`, `TexMath.Macros` (preludes), `TexMath.Parity.names`.

## 10. Migration from bundled KaTeX, staged

| Stage | Deliverable | Visible effect | Size (S/M/L) |
|---|---|---|---|
| 0 | spike (done) | — | — |
| 1 | package skeleton; differential harness on all corpora with recorded expected values; lexer, macro expander, parser of the whole function list (parse trees only), KaTeX's error messages | error squiggles from Lean, synchronously; parity report for acceptance | M |
| 2 | layout core: symbols and fonts (all faces, `wide-character`), spacing, styles and sizes, scripts, fractions and `\binom`/`\genfrac`, big operators and limits, accents, `\left…\right` and sized delimiters, `\sqrt` (Path), colour, `\text`, `\operatorname`, phantoms, kerns, rules | — (tests only) | M |
| 3 | GUI back end: face loading, glyph / rule / path operations, `prepareFrame` layout, `IDEIL_MATH_ENGINE=lean|katex|auto` (auto: Lean when it accepts and supports the formula, else today's KaTeX path) | editor and Markdown preview draw math without the web view for the supported part; first render instant | M |
| 4 | arrays and environments, stretchy arrows and braces, `\xrightarrow`, `\cancel`, `\boxed`, `\tag`, `CD`, the rest of the not-yet list; hovers and infoview | parity on the corpora; math in hovers and infoview | M |
| 5 | web back end in the Verso forks (verso, verso-blueprint): build-time HTML, KaTeX CSS + fonts only | manual and blueprint pages without KaTeX JS; one KaTeX version | M |
| 6 | remove the web-view renderer: `c/ideil_gui_math.m`, `vendor/katex/page.html`, `katex.min.js`, `MathImg`'s pending protocol | 1 Objective-C file and 1 HTML file fewer in the ledger; 600 KB less | S |
| later | OpenType MATH reader; pure-Lean rasteriser; MathML output for accessibility; Unicode-approximation from the parse tree in the TUI | other fonts; no CoreText in the math path; screen readers | M each |

Each stage is shippable: stage 1 already improves errors, stage 3 already removes the cold-start
cost for most formulas, and stage 5 is independent of stages 3–4.

## 11. Prior art

| Project | Language | Approach | Output | Use for us |
|---|---|---|---|---|
| [KaTeX](https://github.com/KaTeX/KaTeX) | TypeScript (main) / JS (0.19.1) | TeX-faithful parser and macro expander, Appendix G layout to HTML/CSS spans, TFM-derived metrics, SVG for stretchy parts | HTML + MathML | the reference: port target, tables, test corpora (`test/screenshotter/ss_data.yaml`, `katex-spec`) |
| [MathJax](https://github.com/mathjax/MathJax-src) v3/v4 | TypeScript | TeX input → internal MathML → CHTML or SVG output with its own font data (v4: `mathjax-newcm` fonts) | HTML, SVG | SVG output design; larger TeX coverage than KaTeX (not our target) |
| [Typst](https://github.com/typst/typst) math (`crates/typst-layout/src/math/`) | Rust | own syntax; layout from the OpenType `MATH` table (verified: `radical.rs` reads `radical_rule_thickness`, `radical_vertical_gap`, … from `font.math()`); default font New Computer Modern Math (`typst-library/src/math/equation.rs`) | PDF, SVG, PNG | the model for an OpenType-MATH back end |
| [ReX](https://github.com/ReTeX/ReX) | Rust | TeX math layout with OpenType math metrics, XITS font bundled | SVG | small reference for a MATH-table layout; README says "not intended to be used … other than for testing" |
| [pulldown-latex](https://github.com/carloskiki/pulldown-latex) | Rust | pull parser, KaTeX/Temml-inspired | MathML only | parser structure; claims about 95 % of KaTeX's functions; plans to run KaTeX's and Temml's test suites |
| [mitex](https://github.com/mitex-rs/mitex) | Rust/WASM | LaTeX → Typst code conversion, Typst lays out | Typst | macro / command-spec approach; converted 32.5k OI Wiki equations in about 2.3 s |
| [MicroTeX](https://github.com/NanoMichael/MicroTeX) | C++17 | box tree (HBox, CharBox, GlueBox, RuleBox …), platform drawing back ends (Cairo, GDI+, Qt) | native drawing, SVG | proof that the "box tree + thin platform painter" split works natively; MIT |
| Lean | — | **no Lean math typesetter found**: `kmill/LeanTeX` prints Lean expressions *as* LaTeX; `alok/Leantix` is a 10-commit port of a TeX-like document system with no stated math layout | — | nothing to reuse; TexMath would be the first |

## 12. Risks

- **Long tail**: arrays, `\left`/`\right` with extensible delimiters, stretchy SVG pieces and the
  macro expander's edge cases are most of the effort; the differential harness makes the tail
  visible but does not shorten it.
- **Two renderers during migration** (stage 3's `auto`): the formula a user edits may switch
  renderer when it gains an unsupported command. Mitigation: make `auto` per document session and
  log the fallbacks; the parity report drives them to zero.
- **Font rendering differences** (CoreText hinting vs WebKit): pixel parity will be "close", not
  exact; the gate is on structure, the pixel comparison is a tolerance check.
- **KaTeX upgrades** need a port of changed rules; the generated tables and the recorded expected
  values keep this a diff-driven task.
- **Licence**: KaTeX's code and fonts are MIT; the port must carry the notice. No GPL/LGPL code is
  involved.

## Not verified

- The spike covers 20 formulas and five constructs; parity of everything else is an estimate, as
  are all sizes above.
- The KaTeX source counts (symbols, macros, modules) are from KaTeX **main** on 2026-11-12, not
  from the 0.19.1 tag IDEiL vendors; `support_table.md`'s supported/unsupported split in
  `b/katex-functions.tsv` is a text heuristic over the "Rendered" / comment cells.
- KaTeX's `katex-fonts` licence was read from the repository's `LICENSE` file (MIT); the
  provenance of the original Computer Modern-derived outlines was not traced further.
- Whether CoreText loads woff2 directly on this macOS; whether raylib's loader can read KaTeX's
  ttf files with their `cmap`s (expected, not tried).
- ReX's use of the OpenType MATH table, MicroTeX's font handling, MathJax v4's font data: from
  READMEs and file names only. Typst's use of `MATH` constants was checked in one source file.
- The Mathlib count is a regular-expression count over doc comments of the local Mathlib copy.
- The performance budget's targets for arrays and site builds are not measured.
