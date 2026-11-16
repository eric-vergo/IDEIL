# WP4-C3: image viewer

Round 4, package C3 (`docs/PLAN-4.md` "Image (C3)", design `docs/plan4/c-languages-markdown-image-split.md` C3).

## What landed

- `Ideil/UI/Image.lean` (pure): `ImageInfo {w h format bytes}`, `ImageView {scalePct offX offY}`,
  `Image.isImagePath` (`.png .jpg .jpeg .gif .bmp`, case-insensitive), `Image.probe?` (PNG IHDR,
  GIF logical screen, BMP BITMAPINFOHEADER and the OS/2 core header, JPEG marker walk to the first
  SOFn skipping APPn/fill bytes/RSTn; truncated, unknown or 0 × 0 → `none`), `Image.probeBytes`
  (128 KiB), `bytesText`, `steps`, `zoomIn`/`zoomOut`, `ImageInfo.dimText`/`sizeText`.
- `DocKind.image (info)` (+ `DocKind.image?`, `isImage`), `EditorDoc.img` (appended).
- `Ideil/UI/RunImage.lean`: `State.openImageDoc path info? bytes`, `State.imageDoc` (also used by
  `initialState`), `imageKey`, `imageMouse`, `imagePointer?`, `RunImage.handle` (zoom commands on
  an image tab, `imageFit`, `imageActual`), toolbar geometry (`buttons`, `buttonAt`, `imageRect`).
- `App.lean`: `probeImage` (`Ideil.Rt.IO.stat`, `Fd.openRead`, `readSome` up to 128 KiB) routed
  before `Document.load` in the `.openFile` arm and in `initialState`; `.svg` opens as text with
  `SVG preview is not supported`; `.pdf` is still refused as non-UTF-8.
- `View.drawImage` (dispatch line in `drawEditor`), `View.images` (set in `render` beside `decos`);
  cursor hidden on image tabs.
- `Screen.images : Array ImageDraw`, `Backend.imageClear/drawImage`, `Op.imageClear/image`
  (resent on change, cleared on every full repaint like the decorations, lone clear when the
  canvas is lost and the images became empty), stub log lines `image clear` /
  `image <path> <x> <y> <w> <h> s<scale>`, `Raylib.rlImageClear/rlImage`.
- `c/ideil_gui_image.c` (58 lines, 51 code), `c/ideil_gui.c` 94, `c/ideil_gui.h` 39; lakefile target
  `ideil_gui_image_o` in `moreLinkObjs`; PURITY rows.
- `IdeilGui/Loop.lean`: one `shapeAt` line (hand over the toolbar buttons, arrow over the rest of
  the image area), one `zoomEvents` condition (no font zoom while the active tab is an image, so
  Cmd-=/−/0 reach `RunImage.handle`).
- Tree: `hiddenSuffixes` no longer hides `.png .jpg .jpeg .gif` (`.icns` stays hidden).
- Fixtures `tests/fixtures/img/{a.png,a.gif,a.bmp,a.jpg,b.jpg,a.svg}` from
  `scripts/gen-img-fixtures.py` (stdlib only; all decode with macOS ImageIO, `sips`).
- Tests: `LeanTests/ImageViewer.lean` (run by `ideil-gui-test`: probes, sizes, steps, the tab, keys,
  mouse, commands, TUI box, `View.images`, stub lines, pointer shapes, the script's cells),
  `tests/scenarios/81_image_tab.txt`, `tests/gui/image_mouse.txt` (one line in `gui-smoke.sh`).

## Decisions and deviations

- **Zoom steps from fit**: `zoomIn` from fit goes to 100 %, `zoomOut` from fit to 75 % (the Lean
  side does not know the fitted scale, which depends on the cell size in pixels). Reset (Cmd-0,
  `zoomReset`) is fit.
- **1:1 is one image pixel per physical (canvas) pixel** (`scale/100 * k` in window points). The
  design note's extra `/ dpi` would have divided twice (`k` already converts canvas pixels to points).
- **Fit upscales** small images (the 2 × 3 fixture fills the area), bilinear filtered, wrap clamped
  (without the clamp the bilinear edge blends with the opposite edge).
- **No image under an overlay**: `View.images` is empty while a quick pick, prompt, popup,
  context menu or the key reference is open, since the texture is drawn over the cell canvas and
  would cover them.
- **Unreadable header**: no tab, message `Not opened: x.png is not a readable image` (from the
  tree and from the command line). A header that probes but that raylib cannot decode shows the
  toolbar and status line with an empty picture area (C draws nothing for a failed load and
  remembers the failure, so it does not retry every frame).
- **Tests live in `ideil-gui-test`** (`LeanTests/ImageViewer.lean`, its own `lean_lib C3Tests` so the
  `GuiFeatures` roots line, which P1 may also touch, is not edited).
- **Existing tests changed**: `LeanTests/Gui.lean` "full frame" now expects `image clear` after
  `deco clear` (a full repaint clears images like decorations); `LeanTests/Unit.lean` QA4-01 uses
  `.icns` instead of `.jpg`/`.png` as the hidden suffix example (images are shown now).
- **The mouse script** opens `ok.lean` and `a.png` as the two command-line files (gui-drive.sh only
  copies files it is given, and every given file becomes a tab), so the tree click switches to the
  existing a.png tab; opening from the tree through `.openFile` is covered by the real-input check.
  When P1's `GUI_DRIVE_WORK` lands the script can open a.png from a work dir instead.
- **TUI zoom** changes only the indicator (the terminal has no picture); keys still work there.
- **JPEG does not decode in the GUI**: Homebrew's raylib 6.2 `libraylib.a` is built without
  `SUPPORT_FILEFORMAT_JPG` (real-input check, `docs/status/WP4-C3.md`): a `.jpg` tab shows its
  toolbar and `b.jpg 2×3 JPEG 4 KB` status line over an empty area. PNG, GIF and BMP draw. A fix
  would be a raylib build with JPG on, or decoding JPEG elsewhere (out of scope).
- Not built: panning (`offX/offY` reserved), Ctrl-wheel, an "(cannot decode)" toolbar note.
