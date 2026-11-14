# WP7-TX6: formulas in hovers and the infoview, and the panes' layout cache

Spec: `docs/PLAN-7.md` §3.5 "TX6 - Hovers and the infoview (stage 4b)" and the task brief. Status:
`docs/status/WP7-TX6.md`. Code: `Ideil/UI/HoverItems.lean`, `Ideil/UI/HoverFlow.lean` (the hover's flow,
formulas and cache), `Ideil/UI/PxHover.lean` (drawing), `Ideil/UI/Infoview.lean` (`messageLines`, `LayKey`,
`Lay`, `buildAll`), `Ideil/UI/State/Engine.lean` (`infoState`), `Ideil/UI/State/Frame.lean` (`prepareInfoLay`,
`prepareHoverFlow`), `Ideil/UI/State/Math.lean` (`mathLook?`, `mathSig`, `mathOverRow`),
`Ideil/UI/RunMarkdown.lean` (`layoutAt`), `Ideil/Core/LineDiff.lean` (`sameOrEq`, `samePtr`). Tests:
`LeanTests/PaneMath.lean`, the golden `tests/gui/golden/pane_math.png`.

## 1. Line layout: real line heights in the hover, cells in the infoview

The plan's "line height = max of text and formula" fits the pixel hover, which is a flow of items in points:
there a line's items are collected, then placed so that every formula's baseline is the text's and the line is
as high as its tallest formula needs (`LineAcc.place`); a display formula is a centred block. The infoview is
a grid of cells (its rows' keys, presses, the span hover, copy and point scrolling all count cells), so variable
row heights there would have meant replacing the pane's whole row model. **Chosen:** the infoview does what the
editor and the Markdown preview already do: an inline formula over its cells, fitted into its row and a quarter
row above and below (scaled down when taller), a display formula a block of whole rows of its laid-out height.

## 2. The cache's keys

A layout is kept beside what it was made for and used only while that is the same, so a stale layout is
never drawn (the property test compares a kept layout with a fresh one over 576 generated pairs of states,
widths and themes). The question was how to make "the same" cheap enough to ask on every frame and every
wheel event without reading the content:

- a content version counter in each pane's state: every writer of goals, messages and collapsed parts would
  have to bump it; one forgotten writer draws stale rows;
- a hash of the content: linear in the content on every check, which is what the cache is to avoid;
- **chosen:** compare the parts by pointer first, then by value (`Ideil.Core.sameOrEq`, `withPtrEq` with a
  `DecidableEq` fallback). A frame that changes nothing hands the same objects, so the check costs a few
  pointer comparisons; a real change differs early. The infoview's message arrays are rebuilt on every
  `infoState` call (sorting the diagnostics), so the kept layout also keeps the arrays it took and `infoState`
  reuses them while the diagnostics are the same object and the line the same.
- Themes and UI font metrics have no decidable equality (styles chosen by functions); they are compared as
  objects (`Ideil.Core.samePtr`: a pointer comparison at run time, `false` in the logic, so the logical model
  always lays out afresh and the compiled one reuses only what was made from the very object). A theme change
  makes a new theme, so it lays out again.
- The formulas' drawing enters as `State.mathSig` (engine, editor font, cell size, backing scale, `mathGen`).

## 3. What a scrolled frame still read: the message line and the error lens

With the cache in place the infoview frame still grew with the `#eval` result's length (1.4 ms for 600 numbers,
10.3 ms for 6,000): the message line wrapped the whole diagnostic (30 KB) on every frame and the error lens split
it. Both now read only the start they can show (`Ideil.Core.Text.prefixOf`; `cols × (maxMessageRows + 2)`
codepoints for the message line, which keeps every shown row's wrap identical). After: 1.1 ms for both lengths.

## 4. Measured

Feel runner (`docs/qa/round8/feel-baseline/run.sh pane-infoview pane-markdown`, hidden instances, 1 pixel a
point, 240 notches at 120 Hz), the same probe before (main without this package) and after, load 6 to 10:

| Surface | before: frames that moved, rate | after | VS Code (editor, `docs/qa/round8/parity/VSCODE.md`) |
|---|---|---|---|
| infoview, 6,000-element `#eval` | 10 of 245, 4.2 a second | 238 of 904, **118.7 a second** | 120 |
| Markdown preview, 900 items | 90 of 302, 44.5 a second | 239 of 475, **119.2 a second** | 120 |

Stub timing under the timing lock (load 9.8; medians of 15, `IDEIL_TX6_TIMING=1`): opening a hover with ten
formulas 2.1-2.2 ms against 1.6 ms without (prepareFrame and the composed frame, formulas laid out for the first
time); an infoview update with fifty formulas 5.7-6.1 ms against 1.0 ms without (fifty first layouts). A scrolled
infoview frame: 1.1 ms on 600 and on 6,000 numbers.

## 5. The math golden's determinism

TH15 saw `m2_golden_doc` differ by 3,455 pixels in one run. Twenty runs of the two math goldens' scripts from
one folder name: all twenty shots of each identical to the first (0 pixels) and 0 px against the goldens. The
same twenty runs from twenty different folder names differed by 2,875 to 3,485 pixels at 2x, all inside one
box: the status bar's file path, which shows the scratch folder's absolute name (`/tmp/ideil-golden.<checkout>.3/
…`, so it differs between checkouts; the golden itself shows `IDEIL-wt-fe13b`). The golden comparison masks the
status card (`@card:status`), so the golden flow is at 0 px in every checkout; a raw comparison of two shots
taken in different checkouts sees the path. The math is deterministic; nothing was changed for it. Three more
golden runs after this package's changes: every golden at 0 px, the new `pane_math` too.

## 6. Defaults taken, pending the owner's review

1. Formulas are rendered in the infoview's messages (Markdown's `$`/`$$` rules, `MathScan`), not only in
   docstrings: VS Code's infoview shows messages as text; the research (`TEX-RENDERER.md` §6.2) names
   "docstrings and messages that carry `$…$`". The All Messages summary rows keep their text.
2. The hover's formulas at the prose's size × 1.21 (KaTeX's `font-size: 1.21em` on 13 point text); a display
   formula centred in the hover's width, no extra margin (the block gap of 8 points around it).
3. In the infoview an inline formula keeps its row (scaled to fit a row and a quarter above and below, as in the
   editor), a display formula takes rows of its own (section 1).
4. A formula LeAnTeX does not draw shows its source in a hover or the infoview until KaTeX's bitmap arrives,
   and when KaTeX rejects it too (the editor shows its approximation while pending; the brief asks for nothing
   approximated in the GUI).
5. A theme change renders the Markdown preview again (its rows' styles come from the theme).
