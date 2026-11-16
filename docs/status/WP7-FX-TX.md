# WP7-FX-TX status: fixes for the TeX QA pass

Branch `wt-fx-tx` in `/Users/eric/Github/IDEIL-wt-fx-tx`, from main `6588a273` (TX4, TX6 merged). Model: Opus.
Spec: the task brief (the seven findings of QA-TX, `/tmp/ideil-qa/QA-TX-result.json`, and stored references for
`tests/gui/math_parity.sh`), `docs/PLAN-7.md` sections 1, 2, 3.5, 4.2, 5, 6. Scratch `/tmp/fx-tx-*`.
Decision file: `docs/decisions/WP7-FX-TX-math-edges.md`. LeAnTeX: `c2a35fa` (pushed to its private origin;
the pin moved in `lakefile.lean` and the root, `manual/` and `proofs/` manifests).

## Steps

- [x] 0. Worktree, symlinks, build directories cloned (`proofs/.lake` too); baseline build green; the QA
      fixtures in `tests/fixtures/math/qa/` (`Dense.lean` cut to its first 130 lines).
- [x] 1. QA10-QATX-01: the op store grows (4,096 → up to 262,144 ops), counts what it cannot hold, the replay
      moved to `c/ideil_gui_pxplay.c`; `PxFrame.screen` lets formulas, never chrome, give way at the store's
      end (`Screen.formulasCut`); probe `store`; the stub suite's guard (`IdeilGui.storeDropped`); smoke flow
      `math_store`.
- [x] 2. QA10-QATX-03 (cut formula flush left, clipped before `»`), 05 (rejected formulas marked without the
      web view), 06 (the partly shown rows lexed and their formulas laid out).
- [x] 3. QA10-QATX-02 (panes: formulas broken between LeAnTeX's parts, drawn once) and 07 (rejected formulas
      marked in the preview and the infoview); `Infoview.MathAns`.
- [x] 4. QA10-QATX-04: LeAnTeX `DisplayOptions.fallbackAdvance`; the shell measures each character once
      (`Backend.glyphAdvance`) and lays the formulas out again before the frame.
- [x] 5. `math_parity.sh` against stored KaTeX shots (`--regen`), fixture `Unicode.lean`.
- [x] 6. Goldens: four re-baselined (the partly shown row's syntax colours), eight at 0 px.
- [x] 7. Records, gate, main merged (`b1d5ceaf`).

## Evidence

- `IDEIL_MATH_EDGES_ONLY=1 ideil-gui-test`: 141 passed, 0 failed (`MathEdges` with `TexBackend` and `PaneMath`);
  `IDEIL_TX6_ONLY=1`: 145 passed, 0 failed. Each `MathEdges` check names the finding it reproduces; without the
  fixes they fail as the QA pass saw (the store: 4,370 and 4,443 entries over the old 4,096; the cut formula
  centred over `and a long`; plain comment text for `$\eps > 0$`; `$\binom…$` source in the partly shown row;
  slices of the sum on every row; `ε` for `$\eps$`; overlapping glyph boxes with KaTeX's stand-in advances).
- Whole `ideil-gui-test`: 4,827 passed, 2 failed before the merge: the hit digests `math` (this package: the
  partly shown row now conceals its formulas; row updated) and `key-reference` (not this package: it fails
  the same with the 06 fix reverted; the key reference lists commands merged after the digests were last
  written).
- `ideil-test` 1,078 / 0; `ideil-fuzz --seed 7 --count 2000`: FUZZ PASS (47 targets).
- LeAnTeX `lake test`: parity 12,272 / 12,272, layout 11,242 as KaTeX does, display list 22 of 22 checks, no
  regression against the baselines.
- Smoke flows (hidden, under the GUI lock): `math_store`, `m1_math`, `m2_math`, `m2_markdown`, `m2_verso`,
  `m2_error`, `markdown`, `v6_infoview`: all pass. The `math_store` run: 552 formulas, `store` = `ops 4237 pool
  1917 dropped 0 cut 0`, the palette's and the status bar's ink present.
- Goldens (`gui-regress.sh --flow golden`): all 12 PASS after re-baselining v3_3 to v3_6 (261 px each, the
  partly shown row's keyword and literal coloured).
- `tests/gui/math_parity.sh` against the stored references: PASS. PathsOnly worst 0.00 % (1x) / 0.20 % (2x),
  Paths 1.23 / 2.08 %, PathsB 4.84 / 0.13 % (TX4's numbers), Unicode 5.86 / 14.27 % (tolerance 8 / 18 %); with
  the measuring switched off (KaTeX's stand-in advances) Unicode is 55.1 / 55.5 %.
- Keystroke frame (stub, `TexBackend`'s timing unit, 852 formulas at 2560 × 1400 pt, timing lock held):
  before (base commit) 3,112-3,173 µs at load 5.5-5.7; after 3,200-3,428 µs at load 10.9-12.6 (7 runs). A new
  formula laid out and made into ops: 64.4-66.8 µs before, 61.9-69.9 µs after. To re-measure on a quiet
  machine in the end batch.
- Screens (scratch, not committed): the preview at 760 × 700 pt with the sum broken after `+` and the matrix
  drawn once (`/tmp/fx-tx-preview-narrow-after.png`); `Uni.lean` with LeAnTeX (`/tmp/fx-tx-uni-after.png`).

## For TX8: what still names the web view

`MathView.mathRequests` and `MathImg`'s pending protocol; `katexDir` and `Backend.mathAvailable` (look for
`page.html`); `State.mathBitmaps` / `mathRender` (the `auto` routing of `texDrawn?` and `texError?` and
`mathLook?` still prefer the web view when it is there); the bundle check of `scripts/bundle-app.sh`
(`katex/page.html`, `katex.min.js`, `katex.min.css`); `IDEIL_KATEX`; the smoke flow `m1_math`
(`IDEIL_MATH_ENGINE=katex`); `LeanTests/TexBackend.lean` ("katex: every formula on screen is asked of KaTeX",
the bitmap recolour checks); `LeanTests/MathRendered.lean` (the KaTeX bitmap checks); the 1x `mathTooTall` rule;
`tests/gui/math_parity.sh --regen` (it shoots the references with the web view: after TX8 the stored shots
stay as they are); `State.mathImgs`, `mathPrev`, `MathImg.cellsFor` in `mathOverRow`'s bitmap branch. The KaTeX
fonts and their OFL licence stay (LeAnTeX draws with them).

## Resume notes

- The QA fixtures are committed under `tests/fixtures/math/qa/`; the stored references under
  `tests/fixtures/math/katex-ref/` (`SOURCE.txt`: KaTeX 0.19.1, commit `4f557fda`).
- The worktree's three `leantex` package folders are at `c2a35fa` (fetched from the local LeAnTeX checkout).

## Docs to write

- Guide, math preview chapter: in the Markdown preview and the infoview an inline formula wider than the pane
  breaks between its parts (after a relation or a binary operator at its top level, as a browser breaks
  KaTeX's output) and is drawn once; a display formula wider than the pane is drawn once, flush left, cut at
  the pane. A formula KaTeX rejects shows its source, delimiters included, in the error colour, underlined,
  in the editor (also without the web view), the preview and the infoview.
- Guide, math preview chapter: in the editor a formula cut by the right edge starts at its own cells and
  stops before the `»` overflow mark; the partly shown row under the last whole row shows its formulas.
- Guide, math preview chapter: characters KaTeX's fonts lack (`‖`, `•`, CJK in `\text`, emoji) are drawn from
  the font the system picks, at that font's advance; with `auto` and no web view LeAnTeX draws such
  formulas (with the web view they still go to KaTeX until TX8).
- Architecture, GUI rendering / pixel chrome: the op store (`c/ideil_gui_px.c`) starts at 4,096 ops and 64 KiB
  of pool and doubles as a frame needs up to `PxFrame.opMax` (262,144) and `poolMax` (16 MiB); its replay is
  `c/ideil_gui_pxplay.c`; an op without room is counted (`ideil_gui_px_stats`, `Backend.chromeStats`,
  `IdeilGui.noteStore`, `storeLast`, `storeDropped`); `PxFrame.screen` leaves out whole formulas past the
  store's room (`formulaRun`, `Screen.formulasCut`), never chrome. `Draw.opStore` / `textPool` are the first
  sizes now, `Draw.storeUse` and `ChromeOp.storeEntries` count a frame's entries. Invariant: a composed frame
  fits `opMax`; the stub suite checks that no frame of its run dropped an op.
- Architecture, TeX back end (`TexMath`): `Advances`, `layout … adv`, `Laid.missing`, `Sized.missing`,
  `Sized.breaks`, `Sized.piece`; `FormulaDraw.wants`; `State.texAdv`, `texWants`, `texMeasured`; the shell's
  measuring step in `Loop.present` (`Backend.glyphAdvance`, `c/ideil_gui_pxplay.c`'s
  `ideil_gui_glyph_advance`, 1/100000 em at 16 points); LeAnTeX's `DisplayOptions.fallbackAdvance`.
- Architecture, panes (Infoview / Markdown): `Infoview.MathAns` (`drawn` with `breaks`, `failed`,
  `pending`) replaces the `Option (key × cells × rows)` of `MathLook`; `Line.breaks`, `mathCells`,
  `mathBreaksAt`, `mathFailStyle`; `wrapItems`'s `joined` and `breakBefore`; `wrapLineCellsSpans` keeps a
  formula's cells together and puts each piece's first-cell offset in `SpanRef.col`; `State.mathOverRow`
  draws pieces (`breakCells`); `Markdown.MathInl` has `src` and `ans` (was `ready`); `Markdown.sourceOf`.
- Architecture, scripted GUI: the probe key `store` (`ops N pool B dropped D cut C`).
- Testing chapter / QA-GUI: `tests/gui/math_parity.sh` compares with stored KaTeX shots
  (`tests/fixtures/math/katex-ref/`, `--regen` while the web view exists, `SOURCE.txt`), fixture
  `Unicode.lean`; the smoke flow `math_store` (`tests/gui/math_store_mouse.txt`); the stub selector
  `IDEIL_MATH_EDGES_ONLY=1`.
- FEATURES rows: "a formula wider than its pane is drawn once, broken between its parts" (`MathEdges: panes:
  …`); "a rejected formula is marked in the preview and the infoview" (`MathEdges: panes: … rejects …`);
  "glyphs KaTeX's fonts lack at their font's advance" (`MathEdges: advances: …`, `math_parity.sh` Unicode);
  "the chrome never gives way to formulas" (`MathEdges: store: …`, smoke `math_store`).
- Existing manual text that may now be wrong: anything describing the op store as "4,096 ops, a frame must stay
  below" (`Draw.opStore` now is the first size) and the replay living in `c/ideil_gui_px.c` (now
  `c/ideil_gui_pxplay.c`); the math-parity description as "KaTeX in WebKit shot beside" (now stored shots); the
  Markdown preview's math description "else the Unicode approximation" for rejected formulas. The Non-Lean
  Surface chapter is regenerated (`purity-doc.py chapter`).
- Screenshots: the four golden images v3_3 to v3_6 changed (the editor's partly shown bottom row is coloured);
  manual screenshots of the editor with a partly shown row or of a wide formula in the preview are stale if
  any show them.
