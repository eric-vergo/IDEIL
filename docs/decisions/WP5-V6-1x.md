# WP5-V6: 1x rendering (VIS-078)

- `IDEIL_GUI_SCALE=1` (a test hook): no `FLAG_WINDOW_HIGHDPI` (GLFW gives a point-sized framebuffer)
  and every place that took the monitor's content scale (`c/ideil_gui.c` init, `_win.c` set_cell,
  `_ui.c` the UI text, `_input.c` the reported DPI) takes `ideil_gui_dpi()` (`c/ideil_gui.h`) instead,
  which is 1 under the hook. V5 had found that a non-HiDPI window broke the shell: the cells were
  sized at the monitor's 2x while the canvas was 1x; with one scale everywhere it works.
- Checked at 1x (`tests/gui/v6_1x.txt`, gui-smoke): the shot is 1440 × 900 pixels; card borders,
  separators and the tab strip's lines are 1 pixel; the UI text (CoreText at 1x) and the codicons
  are crisp; the editor's Menlo cells are legible. Nothing needed fixing.
