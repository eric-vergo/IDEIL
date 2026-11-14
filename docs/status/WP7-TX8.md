# WP7-TX8 status: the web-view math renderer removed (LeAnTeX is the only engine)

Branch `wt-tx8` in `/Users/eric/Github/IDEIL-wt-tx8`, from main `02d86e10` (FX-TX, TX6, DM3 merged); main merged at
`575e298a` and again at `23909ac4` (FX11). Model: Opus. Spec: the task brief, `docs/PLAN-7.md` sections 1, 2, 3.5 "TX8", 4.2, 5, 6; FX-TX's
"For TX8" list (`docs/status/WP7-FX-TX.md`), QA-TX's answer 2 (`/tmp/ideil-qa/PASS-QA-TX.md`). Scratch `/tmp/tx8-*`.
Decision file: `docs/decisions/WP7-TX8-web-math-removed.md`.

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`proofs/.lake` too); status file (`72e4cc4f`).
- [x] 1. Lean and C: `MathImg`, the request protocol, the bitmap branches, the engine switch, `c/ideil_gui_math.m`,
      `vendor/katex/page.html`, `katex.min.js`, `katex.min.css` removed (`99f0f546`).
- [x] 2. Tests moved onto LeAnTeX's path, the bitmap protocol's checks removed (`e691f31c`, see the lists below).
- [x] 3. Hit digests `image` and `math` re-baselined in their own commit (`d3170d7d`).
- [x] 4. Bundle check, `m1_math` on LeAnTeX, the `math` probe without `pending`, `math_parity.sh --regen` refuses;
      ledgers, THIRD-PARTY, vendor notes (`457415c1`); decision file (`8ff2baed`).
- [x] 5. Main merged (`575e298a`), rebuilt, tests and static checks re-run; the product bundle built before and after.
- [x] 6. Main merged again (`23909ac4`, FX11); the TH15 frame digests of the `image` and `math` scenes re-recorded in
      their own commit (`1bd4ef03`: FX11 had recorded them on main's tree; the same two scenes as the hit digests).

## Evidence

- Build: `LEAN_NUM_THREADS=8 lake build --wfail ideil-gui-test ideil-test ideil-fuzz ideil-engine-test ideil-gui
  ideil ideil-product ideil-gui-product`: clean, on the merged head.
- `ideil-gui-test` (whole stub suite, under a gate slot): 4,944 passed, 0 failed on the first merged head; on the
  second (`23909ac4`) 5,155 passed, 2 failed: the TH15 guard for the `image` and `math` scenes (re-recorded, then
  `IDEIL_TH15_ONLY=1` 27 passed, 0 failed) and TH18's designer budget (timing; alone at load 5: 31 passed, 0
  failed). Before the first merge the first run had 4 failures: the two hit digests this package changes
  (re-baselined) and two theme-designer timing units (TH5b, TH18) at load 24-26, unrelated.
- `ideil-test`: 1,081 passed, 0 failed (second merged head). `ideil-fuzz --seed 7 --count 2000`: FUZZ PASS (48 targets); one earlier run
  failed an extremes timing under load and passed on the re-run.
- Smoke flows (hidden background instances): `m1_math`, `m2_math`, `m2_markdown`, `m2_verso`, `m2_error`,
  `math_store`, `image`, `v7_image`, `markdown`, `v6_infoview`, `v6_1x`: all exit 0; `m1_math` and `m2_math` again
  on the first merged head, `m1_math` on the second.
- Goldens (`gui-regress.sh --no-idle --flow golden`, watch mode honoured): all 12 PASS; the math goldens
  `m2_golden_doc` and `m2_golden_preview` 0 px, `pane_math` 4 px and `v3_6_find` 18 px (within tolerance; FX11 then
  re-baselined `pane_math` on main for the current line's outline); no golden re-baselined here. Run before the
  merges, not repeated after them.
- `tests/gui/math_parity.sh`: PASS, the same numbers as FX-TX (PathsOnly worst 0.20 % at 2x, Paths 1.23 / 2.08 %,
  PathsB 4.84 / 0.13 %, Unicode 5.86 / 14.27 %). `--regen` exits 2 and prints `SOURCE.txt`.
- Static: style, brand, purity (the Non-Lean chapter regenerated), layer, local headers, trust-suites,
  toolchain-suites: PASS.
- Product bundle, `IDEIL_BOOKS_DIR=/tmp/lb2-books bash scripts/bundle-app.sh --no-docs --no-generator`, under a gate
  slot, nothing opened or installed; before = base `02d86e10` in a scratch worktree, after = the merged head
  `575e298a` (which also carries main's FX-TR2a and FX15):

  | | before | after | change |
  |---|---:|---:|---:|
  | bundle, bytes of all files | 428,703,217 | 428,109,567 | −593,650 |
  | bundle, `du -sk` | 419,848 KiB | 419,268 KiB | −580 KiB |
  | `Contents/Resources/katex` | 600 KiB | 300 KiB | −300 KiB |
  | `Contents/MacOS/IDEiL` | 219,584,880 | 219,313,808 | −271,072 |
  | files | 580 | 575 | −5 |

  Provenance: `provenance: PASS (the product build, clean tree; manifests match; no home path in 5 binaries)`;
  `product-check: static PASS`. `--no-docs` because the manual's API pages still name the removed declarations (rule
  8: the documentation package updates them; the manual is not built here), which also leaves the books out;
  `--no-generator` as the generator is unchanged and not built in this worktree.

## Checks removed (they tested only the bitmap path)

- `R6M2Math`: `key: stable and 17 characters`; `key: TeX, display, size, colour and scale each change it`; `result
  lines`; `cells and rows from points` (`MathImg` is gone); `requests: one per formula on screen, marked pending`;
  `requests: a pending key is not asked again`; `requests: none without the renderer (terminal, IDEIL_KATEX=off)`;
  `requests: none with the preview off`; `theme change: the formulas are asked again (new colour, new keys)` (the
  recolour in the same frame is `TexBackend: recolour: a theme change recolours LeAnTeX's formulas in the same
  frame`); `lost: an evicted bitmap is forgotten and asked again`; `placeholder: the approximation while pending`
  (nothing is pending); the five `stub:` checks (`math render` lines, `image mem` draws, the renderer off).
- `TexBackend`: `auto: a formula LeAnTeX rejects goes to KaTeX`; `katex: every formula on screen is asked of KaTeX`;
  `engine: IDEIL_MATH_ENGINE`; `recolour: a KaTeX bitmap for the new ink is asked, the old picture shown meanwhile`;
  `recolour: once it arrives the new picture is shown`.
- `MathEdges`: `advances: with the web view, `auto` asks KaTeX for a formula with other fonts' glyphs`; the
  `(auto)` / `(lean)` duplicates of the store, cut-formula, rejected-formula and advances checks (one run each now).
- `PaneMath`: `infoview: with `auto` it goes to KaTeX, as in the editor`; `infoview: the engine katex asks KaTeX for
  every formula, LeAnTeX draws none`; the hover check's `flow.formulas` clause.

## Checks moved onto LeAnTeX's path (renamed where the name said bitmap)

- `R6M2Math`: `view: the concealed span's cells are blank, the formula drawn over them`; `view: an inline formula
  (place 1) and a display block (place 2), clipped to the text area`; `view: the inline formula covers the span's
  cells on its row, the block its rows below line 3`; `rows: the block takes its laid-out rows (line 4 two rows
  further down)`; `keystroke: an edit outside the formulas lays out none`; `keystroke: an edit in a formula lays out
  its new TeX only`; `counts` (`(2, 1)`); the error, hover, preview, config, vertical-move, typing and Page Down
  checks unchanged in substance (`preview: an inline formula's no-break spaces …`, `preview: the approximation where a
  formula is not drawn (the terminal)`, `preview: formulas listed for the layout`); `timing: a keystroke frame with
  the formulas drawn stays under 9 ms`.
- `TexBackend`: `reducer: a formula LeAnTeX lays out is drawn at once`; `reducer: its cells come from its laid-out
  width`; `reducer: a formula LeAnTeX rejects shows its source and KaTeX's message`; `reducer: a display block takes
  the rows of its laid-out height`; `reducer: a formula with a glyph KaTeX's fonts lack (another script) is drawn
  too`; `reducer: the counts (the probe's `math`)`; `terminal: …` (now also the approximation's cells); `preview: its
  formulas laid out once after the render and drawn`.
- `MathEdges`: `store: Dense.lean zoomed out, palette open: …`; `editor: a formula cut by the right edge …`;
  `editor: formulas LeAnTeX rejects show their source red and squiggled`; `panes: a formula LeAnTeX rejects shows its
  source …`; `advances: the editor measures the characters once and draws them without overlap`.
- `PaneMath`: `infoview: a formula LeAnTeX rejects shows its source, the others drawn`.
- `R6F1Fixes`: `QA9-115 …` (the slack beside a blank, on `FormulaDraw.place`); `QA9-107 1×: an inline formula over two
  rows high is not drawn shrunk; the approximation stays` (a four-row matrix), `QA9-107 2×: the same formula is
  drawn`, `QA9-107 1×: a formula one row high is drawn`; the typing checks' GUI states on LeAnTeX.
- `AttrMath`: `attribute math in the GUI: each of the four docstrings' formulas laid out` (was: a render request for
  each); `… the four formulas are drawn` (`FormulaDraw`s).
- `PixelScroll`: `pixel scroll: the formulas move up with the text, clipped to the text area` (glyph ops 7 points
  higher, clip rectangles equal; was: the formula images).
- `R6B2Helpers`: `hex: hexLower (TexMath's mask keys) lower case, 16 digits` (was `MathImg.hex16`).
- `R6B5aHit`: the `math` scene is LeAnTeX's; its digest and the `image` scene's (`ImageDraw` lost `src`'s `mem`,
  `place`, `clip`) re-baselined.
- Flows: `m1_math` (LeAnTeX with the engine off, `@math:0` reveals the source); `math` probe expects without
  `pending` in `m2_math`, `m2_markdown`, `m2_verso`, `m2_error`, `math_store`, `math_parity`, the three math goldens'
  scripts.

## Resume notes

- The worktree's three `leantex` package folders were cloned from the main checkout's (`c2a35fa`).
- `/tmp/tx8-dist-before` and `/tmp/tx8-dist-after` held the two bundles (removed after the numbers above).

## Docs to write

- Guide, Math chapter (`manual/Manual/Guide/Math.lean`): formulas are drawn by IDEiL's own renderer in KaTeX's fonts,
  in the frame that shows them (no waiting, no web view); a theme change or zoom redraws them at once; "The bitmaps
  follow the theme … IDEiL keeps the bitmaps it has drawn" (lines 132-135) is wrong now; the 1× rule stays (an inline
  formula too tall for its row on a 1× display keeps the Unicode approximation). The error section ("KaTeX cannot
  typeset") stays true in substance: IDEiL rejects exactly the formulas KaTeX rejects, with KaTeX's messages.
- Guide, Environment chapter (`manual/Manual/Guide/Environment.lean` lines 156, 160, 393): `IDEIL_KATEX`,
  `IDEIL_MATH_ENGINE` and `IDEIL_MATH_TRACE` are gone (a value still set is ignored); remove their rows.
- Architecture, UI math (`manual/Manual/Architecture/UiMath.lean`): the section "Bitmaps" (`arch-ui-math-bitmaps`,
  lines 125-175, its example with `mathRender`, `mathRequests`, `mathResults`, `MathImg.key`) and every mention of
  `IDEIL_MATH_ENGINE`, `auto`, KaTeX's bitmaps and `mathRequests` (lines 21, 38, 41, 129-142, 217, 235, 270, 273,
  300-313) describe what was removed. True now: `TexMath.layout` → `State.texCache` (`prepareTexGroup`) →
  `texDrawn?` / `texError?` / `mathShown?` (`Option (Laid × em)`) / `mathSized?` → `FormulaDraw` in
  `Screen.formulas`; `mathLook?` answers `drawn` or `failed` in the GUI and `pending` only in the terminal;
  `mathCounts : Nat × Nat` (laid out, rejected); `mathSig` no longer hashes an engine; `TexMath.Laid` has no `exact`;
  `MathEngine`, `MathImg`, `MathShown`, `mathReadyKey?`, `mathKeyOf`, `mathImgKeyOf?`, `mathBitmaps`, `mathVisible`,
  `mathPanes`, `mathRequests`, `mathResults` are gone; the hover's `Shape` is gone (`shapeOf?` returns
  `TexMath.Sized`), `PxHover.Item.image` and `Flow.formulas` are gone, `Infoview.Lay.formulas` is gone.
- Architecture, GUI web (`manual/Manual/Architecture/GuiWeb.lean` lines 22, 182-193): the offscreen math web view is
  gone; web tabs (sites, the manual, books) are the only web views.
- Architecture, GUI rendering (`manual/Manual/Architecture/GuiRender.lean` lines 86-88, 123): images are image files
  only; the in-memory store (`c/ideil_gui_imgmem.c`) holds LeAnTeX's path masks, drawn by chrome op 14; the "math
  renderer is told the same scale" sentence is wrong (the WebKit scale hook in `c/ideil_gui_scale.c` is gone).
- Architecture, Term (`manual/Manual/Architecture/Term.lean` line 91): `ImageSrc` is gone; `ImageDraw` has `path`
  (a file) and no `place` or `clip`.
- Architecture, Gui (`Gui.lean` line 75), Overview (line 151: "the math renderer"), Ui (line 92: "to the bitmap"),
  UiState (line 34: "the preview's bitmaps"), GuiTesting (line 111: "the math bitmaps' counts"): reword; the `math`
  probe prints `ready R failed F drawn D`.
- API pages: delete `manual/Manual/Api/Ideil/UI/MathImg.lean` and its include and list entry in
  `manual/Manual/Api/Layer/UI.lean` (lines 55, 300, 610); remove `{apiDecl}` rows for `Ideil.Term.ImageSrc`
  (`Api/Ideil/Term/Screen.lean` line 49), `State.mathRequests` / `mathResults` (`Api/Ideil/UI/MathView.lean`),
  `IdeilGui.Raylib.mathRender` and `katexDir` (`Api/IdeilGui/Raylib.lean`), and the removed `State` declarations
  (`mathBitmaps`, `mathKeyOf`, `mathKeyAnyInk`, `mathImgKeyOf?`, `mathImgKey?`, `mathImg?`, `MathShown`,
  `mathReadyKey?`, `mathVisible`, `mathPreviewTab`, `mathPanes`, `mathKeep`) and `Ideil.UI.MathEngine`,
  `Backend.mathAvailable` / `mathRender` / `mathPoll`, `Stub.stubMath`; `api-coverage.sh --update`.
- FEATURES rows (`docs/FEATURES.md`): line 770 `IDEIL_KATEX` and 772 `IDEIL_MATH_ENGINE` and 773 `IDEIL_MATH_TRACE`:
  delete. Line 1034 (TX4's row): drop "`IDEIL_MATH_ENGINE=auto` … KaTeX's web view for the rest … a web-view formula
  keeps its previous picture" and the checks `TexBackend: auto: …`, `lean: nothing is asked of KaTeX`, `recolour: a
  KaTeX bitmap for the new ink is asked`; name `TexBackend: reducer: a formula LeAnTeX lays out is drawn at once`
  instead. Line 1037 (TX6's row): drop "the editor's engine switch (`IDEIL_MATH_ENGINE`)" and "a formula LeAnTeX
  does not draw is KaTeX's bitmap once drawn"; the check `PaneMath: infoview: with ` is gone. Every row that names an
  `R6M2Math` check removed above (`R6M2 requests: …`, `R6M2 stub: …`, `R6M2 key: …`, `R6M2 lost: …`, `R6M2
  placeholder: …`, `R6M2 theme change: …`) or one renamed above (`R6M2 view: …`, `QA9-107 …`, `MathEdges … (auto)`,
  `attribute math in the GUI: a render request …`, `pixel scroll: the formula images …`) needs the new name. The
  M1 row (line 1100) says "Unicode approximation (GUI placeholder)": in the GUI the approximation is only the 1× rule.
- Testing chapter / QA-GUI: `tests/gui/math_parity.sh` compares with the stored KaTeX shots only; `--regen` refuses
  (the references were shot with the removed web view; new ones need KaTeX 0.19.1 in a browser). `m1_math` runs on
  LeAnTeX with the engine off.
- `docs/MAC-APP.md` and any bundle description: `Contents/Resources/katex/` holds KaTeX's fonts and `LICENSE` only
  (no `page.html`, `katex.min.js`, `katex.min.css`); the bundle is about 580 KiB smaller.
- Screenshots: none changed (the math goldens are 0 px); manual screenshots that show a formula in the GUI are still
  right.
