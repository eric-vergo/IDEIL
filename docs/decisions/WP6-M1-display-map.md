# WP6-M1: the display map for inline math (spike decision)

Package M1 of round 6 (`docs/PLAN-6.md` "M1 — Math model"), spike on `c8d5833`, 2026-11-10. Question: how
rendered math (TUI: a Unicode approximation; GUI: M1's placeholder, M2's KaTeX bitmap) is laid into IDEiL's
editor, which today is a pure cell grid with rows 1:1 with buffer lines and the buffer-column ↔ cell mapping
recomputed inline at every site. Answers to the eight spike questions, then the vertical decision.

## 1. Where the map lives

- **Spans**: `EditorDoc.math : MathCache` (beside `hl`), filled only by `State.prepareFrame` (the one place that
  lexes). `MathCache` keeps the scanner's start state per line (`starts`, like `Scan.Cache`), a snapshot of the
  lines it describes (`snap`) and `valid`; on a change the first changed line is found by the same pointer-cheap
  diff `HighlightCache.invalidateFrom` uses, `valid` drops to it, and `ensure` rescans `[valid, last visible
  line]` (no convergence trick: an edit rescans from the edit to the bottom of the screen, a jump far down scans
  once to there). The Lean comment regions come from the lexer states `hl` has just made valid, so no second
  lexer cache exists. The Verso detection (`#doc … =>` line) is cached with the spans.
- **Map**: `LineMap` is per frame and per visible line, built from the cached spans, the reveal rule (caret,
  selection, diagnostics, current find match) and `scrollCol` (`State.lineMap s line`). Not cached: building it is
  a walk over the line's spans and characters, the same work the old inline `listWidth` calls did.
- **Setting off, or a line without spans** → the identity map: one text segment `[scrollCol, len)`, and every
  function on it reduces to the exact old formulas (`listWidth`, `listColAtWidth`, `listColNearest`), so frames
  are byte-identical. With the setting off `prepareFrame` does not scan at all (no cost).

## 2. Horizontal conceal

`drawEditorRow`'s char loop iterates the map's segments instead of `lineText.toList.drop scrollCol`: a text
segment draws as today (every layer keyed by the buffer column); a conceal segment draws `cells` cells holding
the approximation (TUI and GUI placeholder alike, M2 lays its bitmap over those cells). **`scrollCol` stays a
buffer column**; the map is applied after the scroll, and a span cut by `scrollCol` (its start < `scrollCol`) is
shown revealed.

## 3. The mapping sites

One function for "cell of a buffer position": `RunNav.cellOf` and the cursor block of `View.renderCells` are
merged (the cursor uses `cellOf`, which now goes through `LineMap.toDisplay`); its other callers (hover, find
widget, completion popups) follow. Then:

| site | change |
|---|---|
| cursor `View.renderCells` :1214-1220 / `RunNav.cellOf` :345 | one `cellOf` via `toDisplay` + `ViewRows.rowOf` |
| mouse `RunNav.bufPosAt` :334 | `toBuffer (frac := 0)` |
| click / drag `Reduce.placeCursor` :465 | `toBuffer frac` (a press on a concealed span: span start on its left half, end on its right half; either reveals it) |
| `State.ensureVisible` :1368 | width from `scrollCol` to the caret via the map (identity: the old loop, unchanged) |
| `State.popupRect` :1536 | `cellOf` of the anchor |
| `RunMenu` :141 (context menu at the caret) | `cellOf` |
| selection columns `View` :343-352 | unchanged: they are buffer columns and the char loop is keyed by buffer column |
| diagnostics / token / find / bracket spans | unchanged in text segments. **A diagnostic touching a concealed span reveals it** (chosen over "underline the image": the error text stays readable and squiggles stay exact) |
| indent guides | leading blanks are never inside a span: unchanged |
| error lens | placed after the last drawn cell (`x` of the loop): follows the map automatically |

## 4. Vertical: display math blocks — **decision: true virtual rows (a)**

Cost of (a), every place a screen row and a buffer line are converted (`grep -n scrollLine Ideil/UI/*.lean`):

| site | change |
|---|---|
| `View.drawEditor` :639 / `drawEditorRow` :299 | `ViewRows.rowAt r` → `(line, sub)`; `sub > 0` draws the block row |
| `View.renderCells` :1218 | `rowOf` (via `cellOf`) |
| `RunNav.cellOf` :347-350, `bufPosAt` :337 | `rowOf` / `rowAt`; a press on a block row goes to that span (reveal) |
| `Reduce.placeCursor` :468 | `rowAt` |
| `RunMenu` :141-146 | via `cellOf` |
| `RunMouse.gutterCell?` :92 | `rowAt`; a block row's gutter cell is not a line |
| `PxGutter.groupOps` :29 | `rowAt`; no marks on block rows |
| `State.ensureVisible` :1373-1378 | scroll until the caret's row fits (`ViewRows` counted from the candidate top) |
| `State.popupRect` :1536-1537 | `rowOf` |
| left in **lines** on purpose | scrollbar thumb (`Scrollbar` :93/98/133), page up/down and wheel (`Reduce` :320/381/641: move by lines; `ensureVisible` then fits), `prepareFrame` :1664 (scans `h` lines: a superset of what is shown), `Find.visible` :1597, `hscrollBy` :508, diff tabs (`View` :536, `PxDiff` :38: math off), Markdown preview tabs (M2) |

That is **11 sites in 8 files** to change and 9 left in lines with a reason. The simplification that keeps it
small: **`scrollLine` stays a buffer line and the top row is always a line's first row** (no scrolling into the
middle of a block); a block row belongs to the line above it. Risk: page up/down move by `editorRows` lines, so
with blocks on screen a page is a little more than a screen (`ensureVisible` keeps the caret in view); the
scrollbar's thumb counts lines, not rows (off by the blocks, which are few). Both are acceptable for a preview
behind a setting and are listed for QA-1.

Rows depend only on the spans and the setting, **not on the caret**: a display block stays below its line while
its source is revealed (a live preview while editing it), so moving the caret never makes the text jump
vertically. Per line `extraRows` = the number of display spans ending on it (one row each in M1 and in the GUI
placeholder; M2 may report `ceil(imageH / cellH)`).

Phasing as the plan asks: first commit lands `ViewRows` and `LineMap` with `extraRows = 0` / identity maps
everywhere (zero behaviour change, every suite unchanged), then the conceal and the rows behind `mathPreview`.

Multi-line display spans (`$$` on its own line … `$$`, Verso's `` $$` ``…`` ` `` across lines): the source lines
stay visible (hiding whole lines is folding, which IDEiL does not have); the block appears below the closing
line. Single-line display spans are concealed to zero cells on their line (the block below shows them).

## 5. Caret movement

`Ideil/Core` stays map-free. `EditorDoc.goalDisp : Option Nat` (UI level, display cells from column 0 of the
line with `scrollCol` ignored) is set by up/down from the caret's display column when it is `none`, and used by
up/down through the target line's map (`toBuffer`); every other cursor change clears it (it is valid only while
the caret is where the last vertical move put it). With the setting off or on lines without spans the result is
the old buffer-column goal (`Buffer.moveUp/moveDown`), so nothing changes. Left/right into a concealed span: the
caret is then inside, so the span is revealed; no special case.

## 6. Reveal rule

A span is revealed when the caret is in `[start, stop]` (on any line of a multi-line span), when the selection
intersects it, when a diagnostic touches it, when the current find match touches it, or when `scrollCol` cuts
it. No multi-cursor exists. Per span, not per line. Hover over a concealed span showing the source: **deferred to
M2** (with KaTeX's error text in the same hover).

## 7. Placeholder width

In cells: the display width of `TexUnicode.approx tex` (at least 1) for inline spans, 0 for single-line display
spans. M2 replaces it with `ceil(imageW / cellW)` once the bitmap is known; a width change re-lays the line (no
buffer change). `MathSpan` carries the TeX so the key can be computed by M2.

## 8. TUI

The same map; the approximation is drawn as text in the span's cells (editor foreground, not the comment colour,
so it stands out); display blocks are one row with the approximation, indented to the line's text. Setting off →
identity map → every pty scenario byte-identical.

## Interface additions beyond the pinned contract

- `MathSpan.stopLine : Nat` (= `line` for single-line spans): a `$$` block may span lines.
- `DocLang = lean | markdown | verso | none` and `DocLang.detect` (the pinned `scanLines` takes a `DocLang`, which
  did not exist).
- `LineMap.origin` (`scrollCol`) and the line's characters, so `toDisplay` / `toBuffer` need no other input.

No sign-off needed: (a) is implemented in this package.
