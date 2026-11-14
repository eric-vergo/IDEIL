# WP7-FX-TX: the math preview at its edges

Spec: the task brief (the seven findings QA10-QATX-01 to 07 of the TeX QA pass, and stored references for
`tests/gui/math_parity.sh`). Status: `docs/status/WP7-FX-TX.md`. Tests: `LeanTests/MathEdges.lean`
(`IDEIL_MATH_EDGES_ONLY=1`), the smoke flow `math_store`, `tests/gui/math_parity.sh`, LeAnTeX's
`LeAnTeXTest/DisplayChecks.lean`.

## 1. The op store: grow it, and let content give way at its end

QA10-QATX-01: the chrome's op store held 4,096 ops; formulas are queued first among the ops over the tiles,
so a formula-dense window filled it and the chrome, the overlays and the caret queued after them were dropped
silently. Measured on the pass's fixtures (stub composition): `Dense.lean` at 2560 × 1440 points zoomed out
three times with the palette open, 570 formulas and 4,370 store entries; `Deep.lean` at 1100 × 640 points,
4,443 entries. The hidden GUI run of the same window: 4,237 entries.

Alternatives: a larger fixed store (moves the cliff), a separate store for formula ops (a second store and a
second replay path in C, and the order of formulas against the cards and embeds to keep), or a store that grows.
**Chosen: a store that grows** (doubling from 4,096 ops and 64 KiB of pool, as before, up to 262,144 ops and
16 MiB), so nothing is dropped in any frame seen so far; an op that finds no room is counted (`store` probe,
`ideil_gui_px_stats`), never dropped silently. At the store's end the frame gives way in content, not chrome:
`PxFrame.screen` leaves out whole formulas past the room the rest of the frame needs and counts them
(`Screen.formulasCut`). The stub suite fails when any frame of its run would have dropped an op
(`IdeilGui.storeDropped`). The 100-line rule moved the store's replay to `c/ideil_gui_pxplay.c`.

Cost: the stub keystroke frame with 852 formulas (`TexBackend`'s timing unit, timing lock held) was
3,112-3,173 µs before (load 5.5-5.7) and is reported in the status file after; the C side adds a
comparison per op and a `realloc` on the rare frame that outgrows the store.

## 2. Wide formulas in the panes: break between LeAnTeX's parts

QA10-QATX-02: the Markdown preview and the infoview wrapped a formula's no-break spaces like a long word and
drew the whole formula on each row. LeAnTeX's display list gives the formula's parts (KaTeX's `katex-base`
spans, the places a browser breaks an inline formula: after relations and binary operators at its top level).
**Chosen: break there.** The pane's look gives the cells after which a formula may break
(`Infoview.MathAns.drawn … breaks`, `Line.breaks`); the wrap parts a formula's cells only there
(`wrapItems`'s `joined` and `breakBefore`); each row draws its piece (`TexMath.Sized.piece`, the span's `col`
the piece's first cell) flush left. A formula that cannot break where the row ends goes to the next row whole;
one wider than a whole row (or a display block) stays on its row, flush left, cut at the row's end and the
pane. A KaTeX bitmap is not broken (it has no parts): its first piece shows it, cut the same way.

## 3. Characters KaTeX's fonts lack: the advance of the font that draws them

QA10-QATX-04: LeAnTeX laid such a character out at KaTeX's stand-in (the metrics of `M`, or no width for a few
symbols) while the GUI drew it from the font CoreText's cascade picks, so glyphs overlapped. The display list
said so (`exact = false`) but could not carry the right width: everything after the glyph and everything
holding it (a root, a fraction) depends on it, so a back end cannot reflow the list afterwards. **Chosen: the
layout takes the advance from the back end** (LeAnTeX `c2a35fa`, `DisplayOptions.fallbackAdvance`, as a
browser lays the glyph out with its fallback font; nothing changes without it, and LeAnTeX's parity run is
unchanged). IDEiL measures each such character once in the font that draws it (`Backend.glyphAdvance`, the
glyph atlas's own advance, `c/ideil_gui_pxplay.c`): the frame names the characters it wants
(`FormulaDraw.wants`, the editor's, the panes' and the hover's formulas alike), the shell measures them and
lays the formulas out again before it draws, so no frame shows the stand-in.

Pixel comparison with KaTeX in WebKit (`tests/gui/math_parity.sh`, fixture `Unicode.lean`): worst band 5.9 %
(1x) and 14.3 % (2x) unmatched ink, against 55 % with the stand-in advances (the same run with the measuring
switched off). What remains is the glyphs' shapes: WebKit tries KaTeX's CSS font list (`KaTeX_Main, Times New
Roman, serif`) before the system's fallback, IDEiL the cascade from the KaTeX face, so the double bar and the
bullet come from different fonts. Matching that list needs to know per glyph whether KaTeX's style sheet gives
it the list or a single family (LeAnTeX's display list does not say), and a second face per glyph; left as a
follow-up. The fixture's tolerance (8 % at 1x, 18 % at 2x) says so in the script.

## 4. Stored references for the pixel comparison

`tests/gui/math_parity.sh` compares LeAnTeX's shots with KaTeX shots stored in
`tests/fixtures/math/katex-ref/` (whole 900 × 560 point windows at 1x and 2x, 44-127 KB each), made by
`--regen` while the web view exists; `SOURCE.txt` records KaTeX 0.19.1 and the commit. Against the stored
shots the old fixtures give TX4's numbers to the hundredth (worst 0.20 % paths alone, 4.84 % at 1x and 2.08 %
at 2x with glyphs).

## Defaults taken, pending the owner's review

1. With the engine `auto` and the web view there, a formula with characters KaTeX's fonts lack still goes to
   KaTeX; without the web view LeAnTeX draws it (with the measured advances). TX8 removes the web view, so
   LeAnTeX then draws all of them.
2. A rejected formula in the Markdown preview and the infoview shows its source, delimiters included, in the
   error colour, underlined (as the editor marks it; KaTeX itself, when it does not throw on errors, shows
   the source in red).
3. An inline formula in the preview and the infoview breaks between its parts as a browser breaks KaTeX's
   output; a display formula wider than the pane is drawn once, flush left, cut at the pane.
4. In the editor a formula cut by the right edge starts at its own first cell and is clipped before the `»`
   overflow mark.
