# WP3-U1: GUI decorations, lifted tabs, TUI box borders

## Decision

- **Cells stay the single source of text; lines are hints.** `Screen.decos : Array Deco` (defaulted
  `#[]`) carries GUI-only drawing hints in cell units (`Ideil/Term/Screen.lean`: `Edge`, `Corners`,
  `Deco.hline/vline/box/boxFill`, exactly the PLAN-3 contract). `Screen.diff` and `Ansi` never look
  at it, so the terminal output is byte-for-byte what it was, apart from the border glyph.
- **Terminal borders are `│`** (was `|`): the infoview's left column (`View.borderGlyph`), the
  sidebar's right column (`FileTree.draw (glyph := '│')`), and `┴` where the panel header row meets
  the sidebar border (`View.drawPanel`; the panel starts right of the sidebar, so the cell is the
  border column one row below the sidebar). Prompt/help/quick-pick `+--+` boxes stay ASCII
  (scenarios pin them; U9 adds rounded decos around them). Status-bar `|` separators are unrelated.
- **GUI**: the border cells are blank (`' '`, in the sidebar's background for the tree border) and
  `View.decorations s l` draws the lines in points: sidebar `vline … right`, infoview
  `vline … left`, the tab bar's bottom `hline` split in two around the active tab, a `box` with
  `th.radiusPx` and `.top` corners around the active label (the "lifted" tab, its background is
  `tabActive` = the editor's `#1E1E1E`, inactive tabs `#2D2D2D`), an accent `hline … top`
  (`tabUnderline`, `#3794FF`) on it, the panel's top edge (`panelEdge`) and the find bar's top
  edge (`findEdge`). No decorations under the help box or a modal overlay (prompt, popup, quick
  pick), which are drawn in cells over the panes; the hover box and the completion popup stay
  inside the text area, which no line crosses.
- **Theme**: new slots `borderLine tabActiveBg tabInactiveBg tabUnderline panelEdge findEdge
  radiusPx sidebarBg` (all defaulted, so `Theme.dark`/`dark16` are unchanged in the terminal:
  `sidebarBg = default`). `Theme.gui` (Dark+: current line `#282828`, tabs, border `#474747`,
  panel header and popups `#252526`, sidebar `#252526`) is set by `IdeilGui.run`.
- **Render**: `Op.decoClear` + `Op.deco d`; `plan` emits them (clear, then every deco) only when
  `scr.decos != prev.decos`, or on a repaint (`prev = none`) when there are any. `frame` also sends
  a lone `decoClear` when a lost canvas meets a frame whose decorations just became empty. The
  stub logs `deco clear`, `deco hline <row> <col> <len> <edge> <color>[ thick]`,
  `deco vline <col> <row> <len> …`, `deco box <x> <y> <w> <h> <color> r<radius> <all|top>`,
  `deco fill <x> <y> <w> <h> <color> r<radius>`.
- **C** (`c/ideil_gui_win.c`, 33 → 72 lines, no new file needed): a static 4096-entry store,
  `ideil_gui_deco_clear`, `ideil_gui_deco(kind a b c d e color flags)` (both through `MAIN`), and
  `ideil_gui_replay_decos(k)` called from `ideil_gui_end` inside its `MAIN` block, after the canvas
  blit and before the cursor. Lines: `DrawLineEx` 1 pt (2 when thick) on the cell edge, inset by
  half the thickness so the whole line stays inside the cell. Boxes: `DrawRectangleRoundedLinesEx`,
  roundness `min 1 (2r / min(w, h))` in points, 6 segments; `.top` draws the box `2r + 2` points
  taller inside `BeginScissorMode` of the box rect, so only the top corners are rounded and the
  bottom edge is open (the tab joins the editor). `boxFill`: `DrawRectangleRounded`. The packing
  of `Deco` into 8 words (`IdeilGui.Raylib.packDeco`) and the colour resolution are Lean.

## Evidence limits

The canvas PNG that `IDEIL_GUI_SHOT` writes (and `scripts/gui-smoke.sh` checks) is the render
texture, i.e. the cells only: **decorations are not in it** (they are drawn on the window after the
blit, like the cursor). `gui-smoke.sh` now also tries `screencapture -R` of the window alone
(bounds from System Events; needs Accessibility and Screen Recording permission) next to the
whole-screen capture; both are best effort. The decoration geometry is pinned on the stub
(`LeanTests/GuiFeatures.lean`, section 13) and the terminal glyphs by unit checks and
`tests/scenarios/50_box_borders.txt`.

## Alternatives not taken

- Drawing decorations into the canvas: the canvas is diffed per cell, so a line crossing cells
  would be overwritten by the next run on any of them and would need re-drawing by cell
  invalidation; replaying a small list over the blit every frame is simpler and costs a few
  dozen draw calls.
- Box-drawing glyphs in the GUI too: the font's `│` leaves gaps between rows at most line
  heights and cannot do rounded corners.
