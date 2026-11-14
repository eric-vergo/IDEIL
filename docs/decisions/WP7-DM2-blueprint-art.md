# WP7-DM2: the Blueprint disk-image art, drawn without a font

The owner chose the Blueprint design for the mounted disk-image window. `scripts/dmg-art.py` reproduces it from
parameters: the drafting sheet of the reference mock-up (`docs/qa/round8/dm/README.md` says where it is kept), drawn at
one and two pixels per point (640 x 400 points), with the version and the architecture as arguments so the build
draws the art for what it ships. `mac/dmg-background.png` and `@2x` are the default render for the version in
`Ideil/Core/Version.lean` and arm64. Placing the art in the image is a separate step (the build script).

## Lettering

The reference set its text in Menlo and SF from `/System/Library/Fonts`. Three ways were weighed:

| | result the same on every build machine | licence of the shipped art | font file in the repository |
|---|---|---|---|
| system fonts (the reference) | no: depends on the macOS release's font files | Apple's fonts are licensed for use on Apple systems; using them in distributed art is unclear | no |
| a freely licensed font (DejaVu Sans Mono, Bitstream Vera licence) | yes, if the file is committed | permitted | yes (the brief rules this out) |
| **single-stroke letters drawn by the script** | yes (same Pillow) | nothing to license | no |

Chosen: the script's own single-stroke drafting letters (`GLYPHS`): straight strokes and arcs with round ends, in
the manner of engineering lettering, which suits a drawing. Upper and lower case, digits and the punctuation the art
uses are drawn; a character without a glyph is an error (never a silent gap), and `--check` asserts that every
fixed string, the current version and the default architecture are covered.

How it is made to read like the reference: Menlo's proportions (cap height 0.73 em, advance 0.602 em), so every
string keeps the reference's size and position; text is drawn four times larger into a coverage mask and
box-filtered down; a light hinting puts the glyph body on whole pixels, every glyph and the baseline on a pixel
edge and odd-width strokes on pixel centres, so stems are as sharp as a hinted font's; strokes are at least one
pixel wide (1.3 for bold), which keeps the 7.5-point notes legible at one pixel per point. The title `IDEiL` is set
proportionally (the rest is monospaced, as in the reference).

For comparison only, `--font`, `--font-bold` and `--font-title` set the same text in TrueType fonts. The comparison
render uses DejaVu Sans Mono, DejaVu Sans Mono Bold and DejaVu Sans as found on this machine in Matplotlib's data
folder (`/Library/Frameworks/Python.framework/Versions/3.12/lib/python3.12/site-packages/matplotlib/mpl-data/fonts/ttf/`,
licence `LICENSE_DEJAVU` there: Bitstream Vera licence, DejaVu changes public domain); nothing was downloaded and
no font is committed. Both renders, as window mock-ups: `docs/qa/round8/dm/stroke-window-{light,dark}.png` and
`dejavu-window-{light,dark}.png`.

## Colours

All from `scripts/mac-icon.py` (loaded by path with bytecode writing off): the paper is the icon's tile gradient
(`IDEIL_BACKGROUND`, 18 degrees) mixed toward its middle stop as in the reference; the drafting ink is the light
teal stop mixed 70 % toward white; the title block is the navy stop. The reference's gold was the old flat amber
(255, 196, 92); the icon's turnstile is now a gradient, so the arrow runs from its deep gold (217, 149, 43) at the
app to its light gold (255, 217, 138) at Applications, `DRAG TO INSTALL` is the gradient's middle (236, 183, 90,
close to the old amber), and the title `IDEiL` is filled with the turnstile gradient at its own angle (198 degrees:
light at the bottom, deep at the top), as the turnstile is. The label plates are (31, 129, 140), the luminance at
which black and white text tie: white 4.59 to 1, black 4.58 to 1 (Finder may draw either).

## Drift check

`python3 -B scripts/dmg-art.py --check`, stage `dmg-art-sync` of `scripts/qa.sh` beside `icon-sync`: a fresh default
render must equal the committed PNGs byte for byte (when only the PNG encoding differs, the message says so: a new
zlib or Pillow, fixed by regenerating), the plates must give both label colours 4.5 to 1, every needed glyph must
exist, and `tiffutil -cathidpicheck` must make the pair one TIFF with two images. The icon check compares pixels; this
one compares bytes as its brief asks, because the build embeds the files it renders.

## Defaults taken, pending the owner's review

1. The committed art uses the script's stroke letters, not a font (the DejaVu render is for comparison).
2. Gold follows the new icon: the arrow is the turnstile's gradient (deep at the app, light at Applications), the
   arrow's words the middle gold, the title the turnstile gradient.
3. The digit zero has a slash (as Menlo's has), so the version reads apart from the letter O.
4. The drift check fails also when only the PNG encoding differs.
