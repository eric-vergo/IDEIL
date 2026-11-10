# WP5-V7: the image tab as VS Code's image preview (VIS-082)

Model: VS Code 1.145.2's image preview (built into the workbench: `.image-preview-editor
.image-viewer img` in `workbench.desktop.main.css`, `mediaPreviewStatusBar` in the JS).

- Transparency grid: `background-size: 16px 16px; conic-gradient(rgb(230,230,230) 25%, transparent
  25% 50%, rgb(230,230,230) 50% 75%, transparent 75%)` behind the `<img>` (dark: `rgb(20,20,20)`):
  8 point squares at the top right and bottom left of each 16 point cell, from the picture's top left,
  over the editor background. Drawn in `c/ideil_gui_image.c` under the texture (only its visible
  part: a big zoom stays cheap); light or dark by the clear colour (the theme's editor background).
- Pixelated: VS Code adds `.pixelated` (`image-rendering: pixelated`) from a zoom of 3 (`brs=3`),
  never in "fit"; IDEIL switches the texture to `TEXTURE_FILTER_POINT` from 300 % (bilinear below).
- Status bar: the three entries (priority 102, 101, 100 on the right): the zoom (`Whole Image` for
  fit, else `150%`), the dimensions (`64x48`), the file size (`ByteSize.formatSize`: `191B`,
  `1.50KB`). In the GUI's pixel chrome only (`Chrome.statusRightParts`; the terminal keeps none).
  The image area's own scale text and info row went (they repeated the status items); its toolbar
  of Fit / 1:1 / Zoom In / Zoom Out stays (V6: IDEIL's controls, VS Code's are in the status item's
  menu and the context menu).
