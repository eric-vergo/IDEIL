# WP7-FX16b: small visible defects

Status and measurements: `docs/status/WP7-FX16b.md`. VS Code observations are read from the pinned copy
(1.145.3, `/tmp/ideil-vscode`, its `workbench.desktop.main.js` and `.css`), not launched.

## The cursor line's outline (VS Code: under the text)

The GUI's cells are drawn into an opaque canvas (each run's background, then its glyphs, in C), and the
outline is a chrome op over that canvas, so it cannot be put under a glyph's ink.

| option | for | against |
|---|---|---|
| the stroke under the canvas tiles | literally under | invisible for the presets that set the border (Dark Modern, Dark+, Light+); the op order would depend on a colour, which the theme designer's provenance gate (TH14) rejects |
| the canvas draws the outline between a cell's background and its glyphs (a run flag and a colour in `c/ideil_gui_runq.c`) | exactly VS Code | a new cell attribute through the renderer, the backends and the designer's provenance and pointing |
| **four 1-point edges that keep off the text: top, bottom and right on the line's outer points, the left one in the gutter's last point; each in the border colour, or with the border unset in the colour of the cells under it** (chosen) | no glyph is ever covered; the frame's shape does not depend on colours; a click on the outline still names `editor.currentLineBorder` | the left edge sits one point left of where VS Code draws its border |

## Defaults taken, pending the owner's review

1. **The OUTLINE section does not follow the cursor** (VS Code's Outline view: Follow Cursor is off by
   default, `_followCursor = false`; with it on, a cursor move into a symbol not shown reveals it in the
   middle). Before, the section followed the cursor until the wheel moved it and then never again. The
   alternative is VS Code's Follow Cursor as a toggle (a command or a section menu entry), on or off by
   default; not built.
2. **A press in a scroll bar's track jumps there** (VS Code's `editor.scrollbar.scrollByPage` off: the thumb
   centred on the press, which then holds the thumb for a drag), on every scroll bar (VS Code's lists use the
   same scroll bar). Paging is not offered as a setting.
3. **Spaces other than U+0020 in names**: the spaces VS Code's invisible-character highlight boxes (U+00A0,
   U+2000–U+200A, U+202F, U+205F, U+3000) show as `␣` in every text the GUI's pixel chrome draws (tabs,
   the Explorer, breadcrumbs, dialogs, search results, menus, hovers) and in window titles. Cells (the editor,
   the terminal UI) keep one blank cell per space, as TR14 decided; the math preview's no-break-space
   placeholders are cells, so they are unaffected. VS Code itself shows names unmarked; the marker follows
   what it marks in text.
4. **A C1 control in editor text shows as U+FFFD**, as names and the terminal UI already did (SECURITY
   S-14). VS Code shows only U+0085 so and the others as the font draws them; IDEiL keeps one rule for every
   cell.
5. **The find widget in a narrow editor** follows VS Code's widths exactly (419; editor less 43; the match
   count hidden at 447 or less; 257 at 378 or less; 170 without ↑ ↓, the option toggles and the replace
   buttons at 328 or less), and is never wider than its editor less 14 points (VS Code lets the collapsed
   widget run past a very narrow editor's left, cut by the editor).

## Timing checks

The 50k-line first frame now checks what FX7 built: it lexes at most the frame's budget and the rows it shows
(1,021 lines), and takes under 50 ms of CPU (0–20 ms measured; lexing all 50,000 lines took 118–126 ms).
TH18's embed row is measured as 160 back-to-back pairs (the frame with and without the preview), the median of
their differences; its remaining cost (about 0.4 ms at 2560 × 1440) was not removed. A timing unit picked by
name or run in a run of every unit is judged by the timing stage's rule (lock, retry, not comparable above the
load limit).
