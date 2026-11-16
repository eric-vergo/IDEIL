# Decision: the chosen logo, applied (WP6-A1b)

**Pick.** Eric, on contact sheet 2: "It should be a solid color" … "Yeah the deeper teal is great".
That is the variant `c-flip-gold-tuned` (`docs/decisions/WP6-A1-logo.md`, round two). It uses C's
geometry: 45 px strokes and ends rounded by 0.18 × stroke. The background is C's 18° diagonal
gradient, flipped, so it runs from light teal at the top left to navy at the bottom right. The light
stop is deepened from (8,156,154) to (6,128,132). The turnstile is solid gold (255,196,92).

**Icon script.** `scripts/mac-icon.py` gives the shipped icon its final name, `ideil`. It is a copy of
`c-flip-gold-tuned` without the sheet note, and the two render to identical pixels (checked at
1024 px). `ideil` is the default for `--variant` and for the output (`mac/IDEiL.icns`). The
exploration variants a/b/c and their flips stay, so both contact sheets can still be regenerated.
The round-five drawing (`current`: the Apple Symbols glyph plus the old wordmark) is removed. It
was the only code that drew the old name, so the script can leave the brand allow list. It is
still in git history before this package, and the first row of `docs/qa/round7/logo/contact-sheet.png`
shows it. `--logo PNG [--size N]` writes the icon alone at N px (256 by default) for the
Welcome page.

**Rename.** `mac/IDEIL.icns` → `mac/IDEiL.icns` with two `git mv` steps (APFS is case-insensitive).
`CFBundleIconFile` is now `IDEiL.icns`. The brand gate no longer allows `IDEIL.icns` / `.iconset`,
and its self-test now expects that form to be flagged.

**Welcome mark: left of the title, not above it.** The brief said "above the title". The plan
(`PLAN-6` A1b) says "left of the title". I followed the plan, for this reason: the page's rows stand
for cell rows, and `PxWelcome.cellAt?` maps a point to the cell under the row. The GUI scripts
(`tests/gui/welcome_mouse.txt`) and `LeanTests/WelcomeTab.lean` (`ScriptCells`) press fixed cells,
such as New File at (40, 7). A 64-point mark above the title would push every row down by about
80 points, so those cells would land on other rows. That would mean re-pinning the scripts and the
W1 tests, which are outside this package. Left of the title, no row moves (checked by
`R6A1bLogo: A1b welcome: the rows keep their boxes`).

**Size and sharpness.** The mark is 64 points square. `mac/logo.png` is the full icon at 256 px,
including the transparent margin of 100/1024 (6 points) that holds the shadow. It is placed 6
points left of the rows' edge, so the tile itself lines up with "Start" and the links below it. The
title and subtitle move right by 68 points: the tile's 52 points plus a 16-point gap. At 2× the
mark covers 128 pixels and at 1× it covers 64. These are mip levels 1 and 2 of the 256 px picture,
and the new chrome op mipmaps once and samples trilinearly, so both scales get an exact box filter.
The captures in `docs/qa/round7/a1b/welcome-{2x,1x}-crop.png` show it sharp at both. On a page
narrower than 240 points, and with no logo file, the title stands alone where it was before.

**Why a new chrome op.** `Screen.images` (the image tab's texture) has two problems for a logo.
It is drawn before the chrome, so the Welcome page's own background rectangle would cover it, and
it puts a transparency checkerboard under the picture. The new op is
`ChromeOp.image path x y w h`, carried through `Backend.drawImagePx`, the stub's
`ui image x y w h path`, and `rlPxImage`. In C it is op kind 9 in `c/ideil_gui_px.c`, with
`ideil_gui_image_px` in `c/ideil_gui_image.c`, which uses the same 8-entry texture cache. It is
drawn in op order, so it lands over the page background. M2 (math rendering) may use it too.

**Lookup.** `IdeilGui.Raylib.logoPath` uses the same "bundle or else source tree" pattern as
`codiconPath`. `IDEIL_LOGO=<png>|off` takes priority. Otherwise it looks for
`<exe>/../Resources/logo.png` (`IDEiL.app`), then `<exe>/../../../mac/logo.png` (a
`.lake/build/bin` build). The path reaches the UI core as `UiMetrics.logo` (the core does no file
IO). `bundle-app.sh` copies `logo.png` into `Contents/Resources/`, and `--test` checks that
`IDEiL.icns` and `logo.png` exist and that `CFBundleIconFile` names the icon.

**About panel.** It is AppKit's standard panel (`orderFrontStandardAboutPanel:`), which shows the
bundle icon. No code change was needed (see the shot). `Credits.html` has no image and is unchanged.

**Not done.** There is no `README.md` in the repository, and the `manual/` static asset is D1's
(the plan's "docs logo for D1"). `mac/logo.png` is the asset D1 can copy.
