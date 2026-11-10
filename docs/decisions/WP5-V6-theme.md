# WP5-V6: the theme editor's colour picker in pixels (VIS-068, VIS-077)

- `PxPicker` draws the picker (`ColorPicker.draw`'s cell box) as a widget over its cells: every part
  over the cells it stands for, so `Picker.press`, the wheel and the grid drag are unchanged. No
  VS Code original (its colour picker is the editor's colour decorator popup); styled after it: hue
  strip, swatches, inputs, buttons.
- The slot list (`PxThemeEd`) is now drawn under an overlay too (V5 dropped it whenever an overlay
  was open, so the cell page showed under the quick pick).
- The live sample stays the editor's cells (it is a preview of the editor and the infoview, drawn by
  the editor's own code); its mini infoview keeps the cell styles.
- No breadcrumbs row on the theme editor (VIS-061).
