# QA pass QA-TX of round 7: TeX (LeAnTeX math in the editor, the Markdown preview, hovers and the infoview)

Build: `4f24d848` (main), worktree `/Users/eric/Github/IDEIL-wt-qa` (detached, `lake build --wfail` of the default
targets, `ideil-gui`, `ideil-gui-test`, `ideil-test`, `ideil-engine-test`). LeAnTeX at the pinned `370b7f8` in all three
package folders. Date: 2026-11-13. Display: hidden background instances at `IDEIL_GUI_SCALE=2` (the harness default)
and once at 1x; no real input, no GUI lock taken, no window on screen. Load average during the pass 7 to 18.

Method: scripted flows through `scripts/gui-drive.sh` (`probe` / `expect` / `shot`), the scripts and fixtures in
`QA-TX/scripts/` and `QA-TX/*.lean|md`; pixel checks with `QA-TX/scripts/pxdiff.py` and `frames.py` (on top of
`tests/gui/png_probe.py`); the terminal UI through the pty harness (`tests/pty/harness_py.py` scenarios); counts with a
throw-away Lean script (`QA-TX/scripts/Count.lean`, run with `lake env lean --run` in the worktree) that sends every
formula through IDEiL's own `TexMath.layout` (KaTeX's defaults, no macros: what the editor, the preview, the hover
and the infoview use) after `MathScan.scanLines` found it the way the editor does. Projects: APFS copies
`/tmp/rok5-qatx`, `/tmp/noper5-qatx`, `/tmp/pnt7-qatx` (removed at the end). Evidence: `QA-TX/` (downscaled crops,
counts as TSV, TUI dumps).

Verdict: **pass with defects**. Seven findings: 4 x P2, 3 x P3 (QA10-QATX-01 … 07). No crash, no hang, no data loss.
Two of the P2s are regressions of the LeAnTeX path (01) or gaps that TX8 would make unavoidable (04); two P2s are older
layout defects of wide formulas shown by both engines (02, 03).

## Answers for TX8

### 1. What LeAnTeX does not draw (`IDEIL_MATH_ENGINE=lean`)

| Source | Formulas | Drawn, KaTeX metrics for every glyph | Drawn, some glyph outside KaTeX's metrics | Rejected |
|---|---:|---:|---:|---:|
| LeAnTeX corpus `blueprint-rokicki` | 287 | 287 | 0 | 0 |
| LeAnTeX corpus `blueprint-noperthedron` | 387 | 387 | 0 | 0 |
| LeAnTeX corpus `mathlib` (1,120-formula sample, Mathlib `56a0058`) | 1,120 | 1,089 | 27 | 4 |
| Rokicki project, 18 `.lean` (as the editor scans them) | 453 | 453 | 0 | 0 |
| Noperthedron project, 165 `.lean` | 588 | 556 | 0 | 32 |
| PrimeNumberTheoremAnd, 235 `.lean` (docstring math, attribute docstrings included) | 6,899 | 6,792 | 0 | 107 |
| Markdown: Rokicki 3 files, Noperthedron 21, PNT 7, IDEiL's fixtures 8 | 11 | 11 | 0 | 0 |
| Mathlib in full at the PNT pin (2,214 files that hold a `$`) | 2,315 | 2,270 | 38 | 7 |

Every rejected formula is rejected by KaTeX too, with the same message (the web view runs KaTeX with
`throwOnError: true` and no macros, the same settings; the parity report has 0 mismatches), so each one already shows
as its source today and TX8 changes nothing for them. Rejected, grouped:

- **Macro of the project's own TeX prelude** (136 of 146): `\eps` 40, `\C` 33, `\Li` 23, `\PPP` 18, `\tr` 10, `\li` 6,
  `\colim` 2, `\id`, `\hull`, `\Q`, `\NOP` 1 each. Noperthedron defines them in `Contents/TeXPrelude.lean`, PNT in
  `blueprint/src/*.sty`; the site builds use them, the editor does not. Examples: `Chapters/Cayley.lean:148`
  `\tr \mathrm{Cay}(r) = …`; `Chapters/Data.lean:24` `\PPP`; `PrimeNumberTheoremAnd/Consequences.lean:782` `\eps`;
  `MediumPNT.lean:1127` `g : \C \to \C`; `IEANTN/FKS2.lean:18` `E_\pi(x) = |\pi(x) - \Li(x)|/(x/\log x)`.
- **`$` inside a formula** (the scanner pairs delimiters across a closing `$` after a space or across a line break, or
  reads code in a comment): 7. Examples: `IEANTN/CH2/CH2.lean:2222` and `:3997`, `IEANTN/FKS2.lean:81`,
  `IEANTN/FioriKadiriSwidinsky/FioriKadiriSwidinsky.lean:518`, `IEANTN/Kadiri.lean:3225`; Mathlib
  `Algebra/BigOperators/Finprod.lean:136`.
- **Unbalanced braces in the source**: 2, Mathlib `Order/Filter/AtTopBot/Group.lean:144`,
  `AlgebraicTopology/DoldKan/Decomposition.lean:54`.

What TX8 does change: the 38 Mathlib formulas (27 in the corpus sample) with a glyph outside KaTeX's metrics, which the
default engine sends to KaTeX today. LeAnTeX draws them, but with the wrong advance (QA10-QATX-04): `‖` (23), `•` (16),
`₀` (2) in Mathlib; also CJK in `\text`, emoji. Examples: `Mathlib/Algebra/Polynomial/Module/AEval.lean:34`
`f • m = f(a) • m`; `Analysis/Analytic/RadiusLiminf.lean:15` `\liminf … \sqrt[n]{‖p n‖}`; `RadiusLiminf.lean:65`;
`Analysis/Asymptotics/TVS.lean:28` `\inf \{‖c‖ \mid y ∈ c • U\}`; `Analysis/Calculus/ContDiffHolder/Pointwise.lean:18`
`O(‖x - a‖ ^ α)`. These are hover texts for Mathlib declarations.

### 2. What still depends on the KaTeX web view

- Formulas whose glyphs lack KaTeX metrics, in all four places: the editor (`State.mathShown?` → `mathImgKey?`), the
  Markdown preview (`mathPreviewTab`), the hover (`HoverFlow.shapeOf?` → `.image`) and the infoview (`mathLook?` →
  `mathImgKeyOf?`); all asked through `MathView.mathRequests`, split groups included.
- The red, squiggled source of a rejected formula in the editor: `View/Editor.lean:262` requires `mathBitmaps`
  (`mathRender`, true only when `katexDir` finds `page.html`). Shown in QA10-QATX-05.
- `katexDir` / `Backend.mathAvailable` look for `page.html`; `mathFontsDir` needs `vendor/katex/fonts` (LeAnTeX draws
  with KaTeX's woff2 files: they and their OFL licence must stay, in the source tree and in
  `Contents/Resources/katex/fonts`). `scripts/bundle-app.sh` checks `katex/page.html`, `katex.min.js` and
  `katex.min.css` in the bundle (line 501). `IDEIL_KATEX=off` means "web view off".
- Tests that use KaTeX as the reference or the engine: `tests/gui/math_parity.sh` (its reference shots are KaTeX in
  WebKit), the smoke flow `m1_math` (`IDEIL_MATH_ENGINE=katex`), `LeanTests/TexBackend.lean` ("katex: every formula on
  screen is asked of KaTeX"), the 1x `mathTooTall` rule for bitmaps.
- Not dependent: web tabs (blueprint sites, the manual) carry their own KaTeX; the terminal UI.

### 3. Recommendation

**TX8 can go ahead once the named gaps are closed**: QA10-QATX-01 (the 4,096-op store: with all formulas as ops a
formula-dense screen loses the status bar, the palette and hovers), QA10-QATX-04 (glyphs outside KaTeX's metrics drawn
at the wrong advance: 1.6 % of Mathlib's docstring formulas), QA10-QATX-05 (the rejected-formula marking), and a
reference for `math_parity.sh` that does not need the web view (stored KaTeX shots), plus the bundle check and the fonts
kept. 02, 03, 06 and 07 are the same with either engine and do not block TX8.

## Checks

| # | Check | Verdict | Evidence |
|---|---|---|---|
| 1 | `tests/gui/math_parity.sh` | pass, identical to TX4's numbers (worst 0.20 % paths alone, 4.84 % at 1x and 2.08 % at 2x with glyphs) | `QA-TX/math_parity.txt` |
| 2 | Unit and stub suites: `ideil-gui-test` whole, `IDEIL_TX6_ONLY=1`, `ideil-test` | pass: 4,696 / 0, 145 / 0, 1,078 / 0 | logs in the hand-back |
| 3 | Smoke flows `m1_math`, `m2_math`, `m2_markdown`, `m2_verso`, `m2_error`, `markdown` (`gui-smoke.sh --flow`) | pass (6 of 6) | |
| 4 | Lean docstring, module doc, line and block comments, inline and display, `\(…\)`, `\[…\]` | pass | `Doc.lean` runs |
| 5 | Docstring inside `@[blueprint (statement := /-- … -/)]`, one line and multi-line (TX9 repro) | pass: both drawn, comment colour, the attribute's rest unchanged | `math_attr_repro` run |
| 6 | Markdown file and its preview, both themes | partial: QA10-QATX-02, 07 | `preview-*.png` |
| 7 | Hover with inline, tall and display formulas; link row kept | pass; with wide formulas the hover places them on their own lines (good) | `hover-*.png` |
| 8 | Infoview message with inline and display formulas | partial: QA10-QATX-02 | `infoview-*.png` |
| 9 | Long formulas at narrow widths | fail: QA10-QATX-02, 03 | `long-formula-*.png` |
| 10 | Half-finished input, unbalanced braces, 120 open braces typed, copy of a line with formulas (source copied), undo | pass | `scripts/type.txt` |
| 11 | Deep nesting (braces 1,000, `\frac` 1,000, `\sqrt` 60, subscripts 40, 400-term sum) | no crash or hang (4 s); fail on the chrome: QA10-QATX-01 | `deep-chrome-missing-lean.png` |
| 12 | Thousands of formulas (6,000 in one file; 2,400 dense) | pass up to 516 formulas on screen; fail at 552: QA10-QATX-01 | `dense-palette-*.png` |
| 13 | Zoom in / out, 1x and 2x | pass | |
| 14 | Theme change with formulas on screen: editor, preview, infoview, hover recolour in the same frame (LeAnTeX) | pass: first light frame already dark ink (`frames.py`: frame 0 ink 191 on 33, frame 1 ink 32 on 251); 0 px between the first light frame and 2 s later | `hover-recolour-frames.txt`, `hover-frame0*.png` |
| 15 | Same with the default engine (KaTeX bitmaps for some formulas) | as designed: 585 to 2,073 px of bitmaps catch up after the first frame | |
| 16 | Point scrolling through a formula-dense file | partial: QA10-QATX-06 | `partial-row-source*.png` |
| 17 | Split editor, both groups drawn; theme change | pass | |
| 18 | Hot exit with a typed formula, restart, restore | pass: restored and drawn | |
| 19 | Real projects (PNT `Wiener.lean`, `IwaniecKowalskiCh1.lean`) scrolled by pages | pass | |
| 20 | Idle with 250 formulas on screen | pass: 0.1 to 0.2 % CPU, RSS 254 MB, flat over 16 s | |
| 21 | Terminal UI: unchanged, Unicode approximation, no pictures, long formulas cut with `»` | pass | `qatx_tui_*.txt` |
| 22 | Keystroke frame with 480 formulas in a hidden instance (p90 8.3 ms) | not run: load above 8 | |

## Measurements

| What | Value | Build, load, how |
|---|---|---|
| Stub keystroke frame, 852 formulas, 2560 × 1400 pt | 3,157 to 3,371 µs (5 runs) | `4f24d848`, `IDEIL_TX6_ONLY=1 ideil-gui-test`, timing lock held, load 7.0 to 7.4 (5-minute 11.2): to re-measure on a quiet machine |
| A new formula laid out and made into ops | 65.0 to 69.7 µs (5 runs; budget 50 µs, missed as TX4 recorded) | same runs |
| Idle CPU / RSS, 250 formulas on screen | 0.1 to 0.2 % / 253.9 to 254.3 MB (8 samples) | hidden instance, `idle 25000`, load 8.7 |
| Open a deep-nesting file to settled | 4 s wall for the whole script | hidden instance, load 12 to 17 |

## Owner's hand checks

1. With real eyes at 1x and 2x on a real display: open `QA-TX/Uni.lean` (or any Mathlib file with `‖`) with
   `IDEIL_MATH_ENGINE=lean` and with the default, and judge the `‖`, `•` and CJK spacing.
2. Trackpad momentum scroll through a formula-dense file (`QA-TX/Dense.lean`) at full screen on a large display:
   watch the bottom row switch from TeX source to formulas, and whether the status bar disappears when zoomed out.
3. A colour drag in the theme designer with formulas on screen: the formulas follow every step.

## Independent re-check

Done by a second agent that neither found these defects nor built the code. Build `4f24d848` in
`/Users/eric/Github/IDEIL-wt-qa` (no tracked file modified; `lake build --no-build ideil-gui ideil`: all targets up to
date). Every run: `scripts/gui-drive.sh` with `GUI_DRIVE_NOBUILD=1` (a hidden background instance at
`IDEIL_GUI_SCALE=2`, a fresh scratch HOME from `home-isolate.sh`), wrapped in `scripts/gui-lock.sh run` and released
after each flow, with its own `GUI_DRIVE_OUT` and `GUI_DRIVE_WORK` under `/tmp/qatx-recheck/` (removed afterwards).
No real input, no window on screen, no timing measurement. Load average 10.9 to 21 (1-minute) during the runs. No file
in the owner's IDEiL settings or cache folders changed (mtime check). Evidence: `QA-TX/recheck/` (downscaled crops).

| Id | Verdict | Severity (mine) | Tries | What I saw |
|---|---|---|---|---|
| QA10-QATX-01 | CONFIRMED | P2 | 5 of 5, controls 2 of 2 right | `dense3.txt` exactly as given: with lean (twice) and the default engine (once), at 552 formulas `probe overlay` says `pick commands` but no palette is drawn, and the status bar and breadcrumbs are blank (drawn at 516). With KaTeX all of it is drawn. `Deep.lean` at 1100 x 640 pt, lean and default: no tab bar, title text, sidebar or activity-bar content, or status bar. `probe chrome` still lists every label (`Explorer`, the tab, `Ln 1, Col 1`, `engine: off`, …), so the frame has them and the C store drops them. With KaTeX everything is drawn. Not re-checked: hovers (my pointer rest opened no hover with either engine). Rarity: the two densest real windows of PNT (`IwaniecKowalskiCh1.lean` near line 150, `IEANTN/Kadiri.lean` near line 1290) at 2560 x 1440 pt zoomed out three times show 37 and 49 formulas, with the palette and status bar drawn |
| QA10-QATX-02 | CONFIRMED | P2 | 4 of 4 | `Notes2.md` preview at 1440 x 900 pt (lean): the 20-term sum on two rows, each a different slice (a_1, a_2 cut off), with `end.` over a_13. At 760 x 700 pt the sum takes four rows and the pmatrix is drawn three times over itself. Same with katex, and with the default engine without chrome. `Panes3.lean` infoview (embedded, 1000 x 760 pt, caret on the `#eval` line, pinned, lean): the inline sum on three rows of slices with `end and` over a_14/a_15, and the display matrix drawn twice |
| QA10-QATX-03 | CONFIRMED | P2 | 3 of 3 | `Long.lean` at 1100 x 640 pt with lean, default and katex: the cut formula starts left of its cells, over `and a long`, and `»` is drawn over the last visible glyph. Also seen in the editor of `Notes2.md` (line 9), `Panes2.lean` line 3, `Panes3.lean` line 2 and `Deep.lean` line 12 |
| QA10-QATX-04 | CONFIRMED | P3 now, P2 once TX8 makes LeAnTeX the only engine | 4 of 4 | With lean: `Uni.lean` (`‖p n‖`, `f • m = f(a) • m`, `日本 + x`, the emoji drawn grey over `here`) and `Mix.lean` (`‖x‖`, `x • y`) have overlapping glyphs. `Panes2.lean`'s hover and infoview (`‖x‖ ≤ 1`) show the same. The default engine draws all of them correctly. `x₀ + x₁` looks the same in both engines. Today only `IDEIL_MATH_ENGINE=lean` (an environment variable, not a setting) shows it |
| QA10-QATX-05 | CONFIRMED | P3 | 2 of 2, control 1 of 1 right | With `IDEIL_MATH_ENGINE=lean IDEIL_KATEX=off`, `Bad.lean`'s three rejected formulas and `Panes2.lean`'s `$\eps > 0$` show as plain comment text, with no colour and no squiggle. With `IDEIL_KATEX` unset they are red and squiggled. The hover gives `KaTeX: Undefined control sequence: \eps …` in both. Also seen: with the default engine and `IDEIL_KATEX=off` they show the Unicode approximation (`ε > 0`, `a/b`, `a $b`) with no sign of failure |
| QA10-QATX-06 | CONFIRMED | P3 | 10 of 24 positions | Depends on the window height as much as on scrolling. 1440 x 900 pt with the harness default (chrome off): 2 of 4 wheel-notch positions show the last, partly visible row as source (`L45: $\…`). Chrome on: 0 of 8 at 1440 x 900 pt and 0 of 6 at 2560 x 1440 pt, but 7 of 8 at 1440 x 880 and 1440 x 893 pt. At 1440 x 893 pt it shows with no scrolling at all (`L40: $\binom{n}{40} + 1$ ; $\sqrt{x_41 + y^2}$ …`) |
| QA10-QATX-07 | CONFIRMED | P3 | 3 of 3 | The `Notes2.md` preview shows `… and a bad ε.` as plain text with lean, katex and the default engine. The editor shows `$\eps$` red and squiggled, and the hover shows the source. No decision covers it: the M2 renderer decision gives the approximation as the preview's fallback for a formula not yet drawn and does not name failures. TX6's decision (§6.4) shows a rejected formula's source in a hover or the infoview: "the brief asks for nothing approximated in the GUI" |

Fix notes (where a short read points; 06 is a suspicion, not proved):

- **01**: `c/ideil_gui_px.c:20-22` (`NOPS 4096`, `NPOOL 65536`). `ideil_gui_px_op`, `_text` and `_image` (lines 28-51) drop an op silently once the store or the pool is full. `Ideil/UI/PxFrame.lean:391` puts `scr.formulas.flatMap formulaOps` first in `over`, so the chrome, borders, overlays (palette, hovers) and caret queued after it are the ops lost. `Draw.opStore` and `Draw.textPool` (`Ideil/UI/Draw/Frame.lean:28-33`) say a frame must stay below them, but nothing enforces that for formulas. Fix: a separate or growable store for formula ops (or a store sized per frame), plus a count of dropped ops exposed to a probe. Test: a stub test composing `Draw.frame` for `Dense.lean` (2560 x 1440 pt, zoomed out three times) and `Deep.lean` (1100 x 640 pt) that checks every chrome and overlay op reaches the store. Also a GUI flow that checks the palette box and the status bar by pixels after the zoom-out with the default engine.
- **02**: `Ideil/UI/Infoview.lean:713` `wrapLineCellsSpans` hard-wraps a formula's no-break spaces like a long word (the span ends up on several rows). `Ideil/UI/State/Math.lean:270` `mathOverRow` then draws the whole formula, centred, in every piece. Fix: keep a math span on one row, cut at the width; draw it once, flush left, clipped to the pane; treat `mathBlock` the same way. Test (`LeanTests/PaneMath.lean`): a Markdown paragraph and an infoview message holding an inline formula and a display matrix wider than the pane. Check that one row carries each span, that `mathOverRow` pushes one draw per span, and that no other word's cell falls inside its rectangle.
- **03**: `Ideil/UI/View/Editor.lean:275-286`. `n := min cells (right - x)`, but `place` (line 285) still comes from the blank neighbours, so a formula wider than `n` cells is centred or right-aligned into them. The clip (line 286) is the whole text area, so ink reaches the `»` cell set at line 430. Fix: when `n < cells`, use `place := 9` (flush left) and end the clip at the `»` cell. Test: a stub render of `Long.lean`'s line at 1100 x 640 pt. The formula's origin (`PxFrame.formulaOrigin`) is its first cell, its clip ends before `»`, and the cells of `and a long ` match a frame with the preview off.
- **04**: `Ideil/UI/TexMath.lean:134-141`. `layout` only records in `exact` that a glyph lacks KaTeX's metrics, and `Laid.at` (line 199) places glyphs at the display list's positions, while the fallback face draws them with its own advance. `State/Math.lean:139` uses `exact` only to route to KaTeX under `auto`. Fix: measure the fallback advance and re-flow the display list, or give LeAnTeX a metrics callback; until then TX8 must keep the KaTeX route for inexact formulas. Test (`LeanTests/TexBackend.lean`): `‖x‖ ≤ 1`, `f • m` and `\text{日本} + x` have no two consecutive glyph boxes overlapping. Add a `math_parity.sh` fixture row for them.
- **05**: `Ideil/UI/View/Editor.lean:262` `if !s.mathBitmaps || !s.mathActive then #[]`. `mathBitmaps` needs `katexDir` to find `page.html` (`IdeilGui/Raylib.lean:429-434`). Fix: `if !(s.mathBitmaps || s.mathLeanOn) || !s.mathActive then #[]`. Also let `texError?` (`State/Math.lean:144`) answer under `auto` when there is no web view. Test: a stub render of `Bad.lean` with `mathRender := false`, once with engine `lean` and once with `auto`. The spans are in the error colour with the underline while the caret is outside them.
- **06** (suspected): `Ideil/UI/State/Frame.lean:122-123` lexes and scans math for the row after the text area only when `scrollSub > 0`. `View.afterText?` (`Ideil/UI/View.lean:308`) draws `textRowsAfter` rows, which is also non-zero when the editor pane is taller than its whole rows (`PxTile.tail`). `prepareTexGroup` (Frame.lean:209) lays out `text.h + 1` rows, so the formulas exist, but `lineMapAt` finds no spans for that line and draws its source. Fix: `let h := (layout s).text.h + s.textRowsAfter`. Test: a stub frame of `Dense.lean` at 1440 x 893 pt with chrome on, once unscrolled and once with `scrollSub > 0`. The row `afterText?` returns has no `$` in its cells and its formulas are in the frame.
- **07**: `Ideil/UI/Markdown.lean:449-457` `LB.math`: `| none => … TexUnicode.approx m.tex` covers both a formula not drawn yet and a failed one. `mathLook?` (`State/Math.lean:235`) answers only for drawn formulas. Fix: let the look report a failure and show the source, delimiters included, in the error colour with an underline. Keep the approximation only while a bitmap is pending. Test: `Markdown.render` with a look that fails `\eps` gives `$\eps$` in the error style, not `ε`.
