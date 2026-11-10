# WP5-V5: the editor's popups on the pixel layer (VIS-033)

Package V5 of `docs/PLAN-5.md` (round 5 polish after the V4 review). Module `Ideil/UI/PxHover.lean`.

## What VS Code 1.145.2 draws (workbench CSS / JS of the installed app)

- Hover (`.monaco-editor .monaco-hover`): `editorHoverWidget.background` / `.border`, `cornerRadius.large`
  8, `shadow-lg`; `.hover-contents` padded 4 / 8, `max-width: var(--vscode-hover-maxWidth, 500px)`;
  prose `line-height: 1.5em` at the workbench's 13 px, `code` in the monospace font on
  `textCodeBlock.background` r3 with `padding: 0 .4em`, code blocks (`.code`) with the editor's font
  info; `p, .code, ul { margin: 8px 0 }`, `hr { margin: 4px -8px -4px }`; the status row
  (`.hover-row.status-bar`) 22 high at 12 px on `editorHoverWidget.statusBarBackground`
  (`lighten(background, .2)`), links in `textLink.foreground`.
- Suggest widget: `width: 430px`, `getLayoutInfo().itemHeight` = `suggestLineHeight || lineHeight`
  (the editor's 18), the font `suggestFontSize || fontSize` and the editor's family; `.suggest-icon`
  16 with 2 + 4 around it, the focused row `editorSuggestWidget.selectedBackground` with the
  `focusOutline`, highlights in `highlightForeground` / `focusHighlightForeground`, bold; `box-shadow:
  0 2px 8px widget.shadow`; kind codicons from `CompletionItemKinds.toIcon` in `symbolIcon.*Foreground`
  (method / function / constructor #B180D7, variable / field #75BEFF, class / event #EE9D28, the
  rest the foreground). Lean's labels are plain strings (`string-label`): VS Code shows their type
  (`detail`) only in the details panel (`suggest-details`), not in the row.

## Decisions

- The reducer keeps its cell boxes (`hoverRect`, `completionRect`: keys, wheel, presses, the hand
  pointer, the flip rule); the pixel boxes are placed from the same anchor cell's point with the
  same rule in points (below the line when it fits or has the more room, else above; inside the
  editor card). A point in a pixel box stands for a cell of the reducer's box (`PxHover.cellAt?`:
  the suggest row's row, the hover's link row); a point outside the pixel box whose cell is under the
  reducer's box stands for no cell (a press there closes the popup and does not land in the text).
- **Rows 18, not 22**: the brief asked for 22 point suggest rows; VS Code's are the editor's line
  height (18 with Menlo 12) in the editor font, which is what Eric compares against.
- The suggest widget shows the details panel (the focused item's type in the editor font) at its
  right when there is room (VS Code's expanded docs); without room the type is right-aligned and dim
  (85 %) in the focused row.
- Hover height: at most its room, and at most half the editor (≥ 250 points); taller contents scroll
  by the wheel as before (the reducer's row scroll mapped to points) with a slider while the pointer
  is over the box.
- The editor font in chrome: `ChromeOp.text` with weight + 1000 (`PxHover.mono`) draws CoreText's font
  1 (the editor font) on the fixed advance of its `M`, the line box centred in a line of round(1.5 em)
  (`c/ideil_gui_uitext.c`). With `IDEIL_UI_TEXT=stb` such text falls back to the UI font in bold
  (the stb path has no font 1 in chrome; layout is then approximate).
- Completion kinds: the engine now reports Lean's `event` (theorems) and `constant` items as their
  own kinds (`Engine.CompletionKind.theorem / constant`; before they were `other`), so the list shows
  VS Code's lightning / constant icons.
- Not present in IDEIL, so not drawn: signature help, the diagnostic hover's "View Problem" /
  "Quick Fix" actions (Lean's hover has no diagnostics; IDEIL shows them in the error lens and the
  Problems panel), an inline rename box (rename is the quick pick input, already pixels), the code
  action menu is the context menu (`PxMenu`, pixels since V3).
