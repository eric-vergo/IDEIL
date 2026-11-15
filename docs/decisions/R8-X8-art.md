# R8-X8: IDEiL's pictures drawn by PILean at build time

The owner chose (decision 134, choice UI) to move IDEiL's own artwork to Lean: the Welcome mark, the app icon and
the disk-image background become Lean values drawn by PILean when the app is built, PILean pinned like LeAnTeX, the
committed binaries gone, a check comparing hashes; and to keep the Codicons for the UI while adding a set of
file-type icons of IDEiL's own, drawn the same way. The container writers were not chosen: `iconutil` still packs
the `.icns`, `tiffutil` still joins the disk-image pair.

## What is where

- `IdeilArt/` (a Lean library and the program `ideil-art`, never linked into the app): `Brand` (the tuned colours
  and gradients), `Icon` (the icon at any size, hinted at 64 px and below as the Pillow script hinted), `Dmg` (the
  Blueprint disk-image art, PILean's single-stroke lettering in place of the script's own), `FileIcons` (the
  35 file icons), `Sheets` (comparison and contact sheets), `Main` (the command line).
- PILean gained what the pictures needed: `Mask.blur` and `Draw.dropShadow` (a separable Gaussian with integer
  weights summing to `2^16`, computed with basic floating-point operations only, so deterministic), `Path.roundedRect`,
  `Image.alphaComposite`, and a `pHYs` pixel density in its PNG writer (the disk-image pair must say 72 and 144 dpi
  for `tiffutil` to pair them).

## Choices

1. **How a build from source gets `logo.png`.** Two default Lake targets, `ideil-art-logo` and `ideil-art-icons`,
   draw `.lake/build/art/logo.png` and `.lake/build/art/file-icons.bin`, redrawn when `ideil-art` changes. The GUI
   finds them from `.lake/build/bin` (`logoPath`, `fileIconsPath`), the manual reads the logo from the root's build
   folder (`docs-build.sh` builds the target first), the GUI runners build both targets with the GUI. Alternatives:
   commit the generated logo (rejected: the owner asked for no committed binaries) or a `needs` on the GUI
   executables (rejected: it would move the art section above the GUI executables in a lakefile another batch edits).
2. **The check.** `art-sync` hashes the bytes the build writes (PNG files and the icon store) against
   `tests/art/hashes.txt`. PILean's output is a function of its input, so a hash is the strongest and simplest
   comparison; pixel comparison was needed before only because two Pillow or zlib versions could encode differently.
3. **Small icon sizes.** Every size is drawn from the geometry directly instead of resizing the 1024 px tile with
   Lanczos, as the Pillow script did. The difference figures are largest at 16 px (mean 7.7 levels): the old 16 px
   picture carries Lanczos ringing (a light halo on the tile's edge) that the direct drawing does not.
4. **Run-time path of the file icons.** Bitmaps drawn at build time at the sizes the chrome needs (16 points at
   100 % and 200 %: 16 and 32 px, light and dark themes, 140 bitmaps, 361 KB) in one file the shell stores in the
   existing mask store, drawn by the existing `ChromeOp.bitmap`. Outline replay through the formula masks
   (`MaskSpec`, filled by `Ideil.Core.PathFill`) was the alternative: it would draw at any scale and tint by theme,
   but the icons would no longer be drawn by PILean, and multi-tone icons would need one mask per tone. The
   image op (`ChromeOp.image`) was not usable: its texture cache holds eight files. The mask store is shared with
   the formulas and evicts the least recently used; the shell puts evicted icons back before a frame (one
   comparison of the eviction count a frame). Frame cost (the side bar's ops for a 5,000-file tree, 400 scroll
   positions, three rounds, load about 6 on 24 cores): glyphs 1,165 / 1,190 / 1,182 µs, drawn 1,180 / 1,177 /
   1,191 µs a frame, no measurable change. The C side draws one textured quad either way (not measured in the
   running app).
5. **The icon style.** Files are one bold mark each (shape first), straight parts two units thick on whole units of
   a 16-unit grid so 16 and 32 px are crisp; folders are an outline over a translucent fill like the Codicons'
   folders, special folders with a small mark; one hue per icon at OKLCH lightness 0.76 on dark themes and about
   0.52 on light ones, at least 4:1 against the side bar. The Lean icon is IDEiL's own turnstile; no mark copies a
   project's logo (Lean, Python, Git, JavaScript, Markdown, TeX).

## Defaults taken, pending the owner's review

1. The drawn file icons are on by default (`fileIcons = drawn`); VS Code shows its default icon theme by default.
2. Light or dark icons follow the editor background's brightness, as the other light/dark tests of the chrome do.
3. Quick open shows no file icons, as before (VS Code shows them there).
4. A `.lean` file inside a folder named `blueprint` shows the Verso document icon.
