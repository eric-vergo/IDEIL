# WP7-TX4: the math preview drawn by LeAnTeX

Spec: `docs/PLAN-7.md` §3.5 "TX4 - Editor back end (stage 3)" and the task brief. Status: `docs/status/WP7-TX4.md`.
Code: `Ideil/UI/TexMath.lean` (display lists as ops), `Ideil/Core/PathFill.lean` (the path fill),
`Ideil/Core/CssColor.lean`, `Ideil/UI/State/Math.lean` and `Frame.lean` (`prepareTexGroup`), `Ideil/UI/PxFrame.lean`
(`formulaOps`), `IdeilGui/Render.lean` (`fillMasks`), `ChromeOp.bitmap` and `Screen.formulas`
(`Ideil/Term/Screen.lean`), C: `c/ideil_gui_imgmem.c` (masks put, held, drawn), `c/ideil_gui_px.c` (op 14),
`c/ideil_gui_monotext.c` (the baseline for Lean), `c/ideil_gui_uitext.c` and `c/ideil_gui_tiles.c` (quarter-pixel
TeX glyph sizes). Tests: `LeanTests/TexBackend.lean`, `tests/gui/math_parity.sh` (+ `.py`, the three `Paths*`
fixtures), the two math goldens.

## 1. Paths: a rasteriser in Lean

The display list's `path` items (surd, stacked and stretchy delimiters, stretchy accents and arrows, braces, cancel
strokes, `\phase`, the ovals of `\oiint`) have no FE11 op. The alternatives were a Lean rasteriser filling masks into
the existing image store, or a path op in plain C.

**Chosen: Lean.** Each path is filled once per key (path data, view box, aspect, size and sub-pixel place in device
pixels, mirror, scale) and kept in the backend's store; a frame that draws masks it drew the frame before stores
nothing. What is drawn per frame is one tinted texture quad per path, the same in either design, so the choice only
moves the one-time fill. Measured (same segments, 2x, load average 8 to 14, `/tmp/tx4-bench`):

| path at 2x | segments | Lean: parse + flatten | Lean: coverage | C: coverage (same algorithm, -O2) |
|---|---|---|---|---|
| `\sqrt{\frac{a}{b}}`, 52 × 73 px | 203 | 79 µs | 155 µs | 1.7 µs |
| `\xrightarrow{abcdefgh}`, 103 × 16 px | 63 | 66 µs | 53 µs | 0.5 µs |
| `\widehat{abcdef}`, 87 × 13 px | 21 | 21 µs | 35 µs | 0.4 µs |

(Those are the first fill, a signed-area accumulation; the exact non-zero fill below costs 0.2 to 1 ms a path in Lean.)
C is about ninety times faster, but a path is filled once and the cost is well under a frame; C would add a parser of
SVG path data and a cache to the C layer (two files already at the 100-line limit) and give up nothing else. The
owner's rule prefers the main language.

**The fill.** First a signed-area accumulation (font rasterisers' method). The pixel comparison found it wrong for
KaTeX's surd: the surd's outline and a separate bar both cover the vinculum, and accumulation counts the overlap twice
at the anti-aliased edges (two solid device pixels instead of 1.16; `QA10-TX401`). The fill is now exact under SVG's
non-zero rule along sixteen sample lines per pixel row (sorted crossings, winding spans, exact horizontal coverage);
vertical error at most 1/32 pixel. Overlaps count once.

**The viewport.** Two placements were measured against WebKit on the path-only fixture: the path in its exact
rectangle (cut by the snapped box), or in its rectangle snapped to device pixels (as a browser snaps an element's box).
Mean absolute difference over the ink, per formula band, exact / snapped: 1x 28.8 / 18.7, 36.6 / 25.5, 62.4 / 37.7,
41.8 / 33.5, 26.2 / 18.9; 2x 20.7 / 19.9, 34.3 / 19.6, 15.6 / 12.5, 24.9 / 17.9, 47.2 / 35.9. **Chosen: snapped.**

## 2. Drawing

- **Formulas as frame data.** The views stay in cells: a formula LeAnTeX draws is a `Screen.formulas` entry (cell
  rectangle, placement, clip, extents, ops from the baseline origin, masks, ink), placed by `PxFrame.screen`
  (`formulaOps`) as `ImageDraw`'s bitmaps were: inline on the row's text baseline (`PxGeom.monoBase`, from
  `c/ideil_gui_monotext.c`) within a quarter row above and below, a block centred in its rows; the origin on a whole
  device pixel. The ops go first among those over the tiles, where the bitmaps were drawn. The alternative, an
  `ImageSrc` that names a layout, would have made `PxFrame` look formulas up in the state.
- **`ChromeOp.bitmap`.** A stored mask drawn tinted in op order (a background rule of `\colorbox` must be under the
  surd it holds; `Screen.images` are drawn before every op). White pixels with the coverage as alpha, tinted with the
  op's colour: a theme change recolours paths without filling again.
- **Ink.** Items without a colour are `Color.default` in the cached ops and take the editor's foreground at placement,
  so a theme change, and every step of a colour drag, recolours formulas in the same frame.
- **Glyph sizes.** FE11 rounded glyph sizes to whole device pixels. At 1x a 14.52 px em became 15 px (3 % large) and
  the comparison showed it; the TeX faces (glyph faces 3 to 31) are now rasterised at quarter device pixels (the atlas
  key of those faces counts quarter pixels; the UI, editor and icon faces are unchanged).
- **Fonts.** KaTeX's own `woff2` files from the bundled `vendor/katex/fonts` (CoreText reads them), unmodified, as the
  OFL's reserved font names require; no bundle change was needed.

## 3. Layout in `prepareFrame`

`prepareTexGroup` lays out, synchronously, the formulas of the lines from the first row on screen to the row after the
text area, line by line (a line's display blocks set the rows below it); a Markdown preview's formulas once after each
render (`MarkdownView.texWarm`; the preview's own per-frame layout is unchanged). The cache (`State.texCache`, by
`TexMath.key` = the TeX itself) holds the display list and the ops at one size; past 4,096 entries it starts over. FE12's
extra lexed row is kept. Pending state, placeholders and late re-layout are gone for formulas LeAnTeX draws;
`MathImg` and its protocol remain for the web view's formulas (removed by TX8).

## 4. Measured

- Pixel comparison with KaTeX in WebKit (`tests/gui/math_parity.sh`, `docs/qa/round8/tx4-math-parity.txt`): per
  formula the share of ink pixels without a match within one device pixel, after aligning the formula and each 32-pixel
  tile within a CSS pixel (each nested part is put on device pixels on its own by both renderers). Paths alone: worst
  0.00 % (1x), 0.20 % (2x), tolerance 1.5 %. With their glyphs: worst 4.84 % (1x, tolerance 5 %), 2.08 % (2x,
  tolerance 3 %); the rest is glyph rasterisation (WebKit places glyphs at fractions of a device pixel, the atlas on
  whole pixels). A planted fault (paths not drawn) fails every fixture (38 % to 48 %).
- Keystroke frame, hidden instance, 1440 × 900 pt, 480 formulas on screen, 11 typed keys, timing lock held, load
  average 9 to 13 (FE1's trace: step start to the end of the frame's work): LeAnTeX median 3.5 ms, p90 9.1 ms, max 18
  ms; the KaTeX engine on the same file median 16.9 ms. The stub frame (update, prepareFrame, render, composition) with
  852 formulas: 3.3 to 3.6 ms.
- A new formula laid out and made into ops: 63 to 70 µs (stub suite, loaded); layout alone 11 to 51 µs a formula
  (`/tmp/tx4-bench`, load 9 to 17): over the plan's 0.05 ms for the larger ones on this loaded machine. First formula
  after launch: 0.5 to 1.0 ms (budget 30 ms).
- Path fill: 0.2 to 1 ms per path once.

## 5. Defaults taken, pending the owner's review

1. `IDEIL_MATH_ENGINE=auto` is the default: LeAnTeX for every formula it lays out whose glyphs all have KaTeX's
   metrics; KaTeX's web view for a formula with another script's characters, and for a formula LeAnTeX rejects (KaTeX
   rejects it with the same message: the web view's answer is shown, as before).
2. A colour name a browser does not know is the ink for every item (a browser leaves text in the surrounding colour and
   draws no background: an unknown `\colorbox` colour now draws an ink background).
3. Lines broken at the top level by `\\` are stacked at least 1.2 em apart (KaTeX's line height), their boxes not
   overlapping.
4. TeX glyph faces at quarter device pixels (changes FE11's default for those faces only).
5. The tolerances of the pixel comparison (above).
6. `IDEIL_KATEX=off` turns only the web view off; with the default engine formulas are still drawn (the approximation
   flow, `m1_math_mouse`, sets `IDEIL_MATH_ENGINE=katex`).

## 6. Not done here

- Hovers and the infoview (TX6), removing the web view (TX8).
- The fill's speed (about a millisecond a large path in Lean): enough as it is filled once; an optimisation is open.
