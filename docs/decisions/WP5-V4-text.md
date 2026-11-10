# WP5-V4: UI, editor and icon text through CoreText

Package V4 of `docs/PLAN-5.md` (visual polish). Status: `docs/status/WP5-V4.md`; rows `VIS-007`,
`VIS-008`, `VIS-009` of `docs/qa/round6/VISUAL.md`.

## The difference

V1 drew the UI text with stb_truetype from `/System/Library/Fonts/SFNS.ttf` and the editor text
from `Menlo.ttc` (raylib's loader). Side by side with VS Code 1.145.2 at 2x (the tab label
`SBS.png`, the breadcrumb `Screenshot 2026-11-09 at 6.03.53 PM.png`, magnified 5x) IDEIL's text
was visibly lighter and slightly wider-set:

- **Weight.** Chromium rasterises with CoreText and font smoothing: macOS still dilates the stems
  of smoothed text (the light-on-dark text looks a little heavier). stb has no hinting and no
  dilation, so its stems were about half a device pixel thinner.
- **Optical size.** `SFNS.ttf` is a variable font; stb reads only its default instance. VS Code's
  `-apple-system` at 13 px is *SF Pro Text* (CoreText picks the optical size from the point size),
  with the size's tracking. Measured: the 38-character breadcrumb is 513 device pixels of ink in
  VS Code, 520 with CoreText at 13 pt (2 % of difference, the 'trak' table and kerning), and was
  wider with stb at the default instance.
- **Bold.** stb could not read SF's bold instance; V1 used Helvetica Neue Bold for section headers
  and matched characters. The editor drew bold by drawing the glyph twice one pixel apart.

## The decision

All text and the Codicons are rasterised by CoreText (`c/ideil_gui_ct.m`) into a shared glyph
atlas (`c/ideil_gui_uitext.c`) and drawn from it:

- Font 0, the UI font: `[NSFont systemFontOfSize:weight:]` at the em size in points, the bitmap at
  2x (the DPI scale), weights 400 / 600 (semibold, VS Code's `fontWeight.semiBold`) / 700. Glyphs
  the system font lacks come from CoreText's cascade (`CTFontCreateForString`): no stb fallback
  chain, no `?`.
- Font 1, the editor font (`c/ideil_gui_monotext.c`): the configured editor font file (Menlo by
  default) with its bold face for bold tokens (no more double drawing), the cascade for the
  symbols Menlo lacks (`⊢ ∀ ℕ ⟨⟩` …), a glyph wider than its cells rasterised at the size that fits
  (as V1 scaled it), centred otherwise. The cell metrics (advance of `M`, line height 18) are
  unchanged, so the grid, the cursor and every cell rule are unchanged.
- Font 2, the Codicons (`vendor/codicons/codicon.ttf`) through `CTFontManagerCreateFontDescriptorsFromURL`.
- Smoothing: each glyph is drawn black on white with `CGContextSetShouldSmoothFonts(true)` in an RGB
  bitmap and the coverage is 255 − green (the way Skia keeps CoreText's dilation for text on any
  background); the atlas holds white with that alpha; text is tinted when drawn. Each glyph's
  origin is on a whole device pixel (no subpixel positioning; at 2x the error is at most a quarter
  point per glyph and does not accumulate: the pen advances by the exact advance in points).
- Advances: one-character `CTLine` widths (they include the size's tracking); no kerning, so
  `UiMetrics` (Lean's width table, from the same advances) stays exact: measurement and drawing
  agree, ellipsis and layout never drift.
- `IDEIL_UI_TEXT=stb` restores V1's stb path for comparison and as a fallback.

## Cost

Glyphs are rasterised once per (code point, size, weight, font) and cached (8192 entries, four
1024 × 1024 atlas pages; when full, everything is dropped and refilled). The first frame
rasterises about 150 glyphs (≈ 3 ms); a keystroke frame rasterises nothing. Timings in the status
file.
