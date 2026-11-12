# WP6-M2: the math renderer (KaTeX bitmaps in the GUI)

> Superseded in part: the math preview is on by default (`docs/decisions/WP6-F1-math-default.md`), not off as below.

Package M2 of round 6 (`docs/PLAN-6.md` "M2 — Math renderer"), on top of M1's model
(`docs/decisions/WP6-M1-display-map.md`). 2026-11-11.

## Spike: an offscreen WKWebView's snapshots

Question: `ideil_gui_webview_snapshot` returns false for a hidden view; is there a reliable off-screen path?
A standalone Objective-C program (KaTeX page, 20 formulas, `takeSnapshotWithConfiguration` per formula
rectangle) tried five set-ups on this Mac (M2 Ultra, macOS 26.6.2):

| set-up | snapshots | per formula (warm) |
|---|---|---|
| 0: a `WKWebView` in **no window** | work | 0.5–3.7 ms (the first one 10–67 ms) |
| 1: in a borderless window never ordered in | work | 0.4–0.8 ms |
| 2: in a borderless window ordered in at (−30000, −30000) | work | 0.4–0.8 ms |
| 3: in an alpha-0 window on screen | work | 0.8–1.6 ms |
| 4: off-screen and alpha 0 | work | 0.4–0.8 ms |

All five work: the existing snapshot fails only because `c/ideil_gui_webview2.m` checks `v.hidden` itself.
`drawsBackground = NO` gives a transparent bitmap (no dark pixels around the ink); `snapshotWidth` sets the
output scale (pixels = `snapshotWidth` × the main screen's backing scale, so `width × k / screenScale`
gives `k` pixels per point, re-painted, not resampled).

**Decision: set-up 0, a view in no window.** No window object exists that the app's window lists
(`ideil_webview_main`, the Window menu, `mac-drive.sh`'s window search, Cmd-`) could meet, nothing can
take the key window or a click, and the cost difference disappears once snapshots of a batch run at
once. Non-persistent data store; the page's Content-Security-Policy allows only its own script, style
sheet and fonts (`default-src 'none'`), so no remote load is possible (offline by construction: KaTeX's
`trust` is off, `\href` / `\includegraphics` do not load).

Two findings from the real app, fixed:
- **Fonts load on first use** (`font-display: block`): measured before they arrive, a rectangle is too
  narrow and the bitmap loses its right edge. `ideilRender` is `async`: it typesets the batch, forces a
  layout (the font loads start), `await document.fonts.ready`, then measures; the C side calls it with
  `callAsyncJavaScript`. (`requestAnimationFrame` never fires in a windowless view: not used.)
- **KaTeX 0.19 renamed its classes** (`.base` → `.katex-base`, `.strut` → `.katex-strut`): the page
  measures `.katex-html`, `.katex-base`, `.katex-tag` (and the old names).

## Design

- **Pipeline.** `State.mathRequests` (pure, before each frame, `IdeilGui.Loop.mathAsk`): the formulas on
  screen (both groups, every display span and the one-line inline spans, revealed ones too so a caret
  leaving one shows its bitmap at once; the Markdown preview's `md.math`) whose key is unknown → marked
  `pending`, handed to `Backend.mathRender` (queued, never waited for). `c/ideil_gui_math.m` takes up to 16
  per batch: one async script call typesets them and returns rectangles + baselines, then all their
  snapshots at once; each bitmap is drawn into a CGBitmapContext, cropped to its ink (1 px margin),
  un-premultiplied and stored in `c/ideil_gui_imgmem.c` (≤ 2048 entries, LRU past 64 MB, uploaded as a
  texture on its first draw). The result lines wake the idle wait; `Loop.readInput` polls them into
  `State.mathResults` (`ready w h` points / `failed err` / forgotten when `lost`) and marks the frame dirty.
- **Key** (`MathImg.key`): `String.hash` of (TeX, display, size pt, ink colour, backing scale) — stable
  across runs; a theme change or a zoom asks for new keys, old textures age out of the LRU. A key the C
  store still holds is answered at once without rendering; a draw of a key it evicted reports `lost`
  (Lean asks again).
- **Layout through M1's hooks.** `LineMap.build`'s `cells` = `ceil(w / cellW)` once drawn
  (`State.mathCells`), M1's approximation width until then; block rows = `ceil(h / cellH)`
  (`State.mathBlockRows`, used by `mathExtraRows`, `viewRows`, `ensureVisible`, `mathBlockAt?`). A bitmap's
  arrival re-lays the line (width) or the rows below (height): the only jump.
- **Drawing.** Concealed cells are blank (the line's background, so the current-line colour shows through
  the transparent bitmap); `ImageDraw` gained `src : ImageSrc` (`file path | mem key`), `place` (1 inline,
  2 block) and `clip` (the text area). The C side draws at the bitmap's own pixel size (crisp; snapped to
  device pixels): inline centred in its cells **with its baseline on the editor row's text baseline**
  (`ideil_gui_mono_base`, the CoreText line box the cells use), kept within a quarter row above and
  below (taller formulas are scaled down to fit); a block at the line's indent + 2, centred vertically in
  its rows. Images replay after the file images and before the pixel chrome, so hovers, menus, dialogs
  and the find widget cover them.
- **Size and colour.** The editor font's size in points (Menlo 12 → KaTeX's own `1.21em`: 14.5 px, whose
  x-height matches Menlo's within 0.3 pt) and the editor foreground (as M1's approximation: it stands
  out of the comment colour); light and dark themes checked by eye (`docs/qa/round7/m2/`).
- **Errors.** KaTeX's message (`throwOnError`, caught) → `failed err`: the span is shown as source
  (revealed), the error squiggle (underline in the error diagnostic colour) on it while the caret is
  outside; a failed display block's row shows `KaTeX: <message>`; the hover shows it. `failed ""` (no
  page) keeps M1's placeholder without a squiggle.
- **Hover.** A resting mouse over a concealed formula, a failed one or a display block opens a hover with
  its source (and KaTeX's message), from the reducer (no engine request).
- **Markdown preview.** `Markdown.render` takes a `MathLook`: the formulas `MathScan` finds (outside code)
  are replaced by private-use marks before parsing (so `*`, `_` and escapes inside TeX are not Markdown),
  then drawn as no-break spaces under a `math` span (the bitmap over them) or the approximation; a
  paragraph that is one display formula is a block of its rows (`mathBlock`). The preview re-renders when
  bitmaps arrive (`mathGen`) or the setting toggles. Same renderer, same keys.
- **TUI.** Unchanged (no renderer: M1's approximation). Setting off: nothing scanned or requested, frames
  identical (every existing stub, pty and golden check unchanged).
- **Performance.** Rendering never blocks a frame (queue + poll). A first finding: each image's
  `BeginScissorMode` flushed raylib's batch (88 flushes for 44 formulas, ~10 ms); the scissor is now set
  only for a bitmap that crosses its clip rectangle.

## Overseer decisions on M1's open questions

1. **`IDEIL_MATH_PREVIEW` is a per-run override**: `State.mathOverride`; `uiConfig` writes the stored
   value while it is set; the toggle command clears it (that is the user's choice and is saved).
2. **Moving down / up onto a formula.** Tried both with real bitmaps: M1's landing (the formula's start or
   end) makes the caret jump sideways once the source appears; **chosen: land at the goal column of the
   revealed source** (`Reduce.vertMove`: when the target column falls on a concealed span, the column is
   taken from the map with that span revealed). A line holding only a one-line display formula (empty on
   screen, the block below) therefore takes the caret into the source at the column it came from.
3. **Page Up / Down** count rows (`Reduce.pageLines`: as many lines as fill a page with their blocks;
   cheap, the block heights are known). **The scrollbar thumb** stays in lines: it needs the block rows of
   the whole document, i.e. a math scan of every line (the cache scans only to the bottom of the screen);
   left for QA-1.
4. **The setting stays off by default**; `IDEIL_MATH_PREVIEW=on` turns it on for a run (QA), and
   `IDEIL_KATEX=off` keeps M1's placeholder (the M1 GUI script runs that way).

## Deviations from the pinned contract

- `MathResult` has `lost : Bool` (an evicted bitmap) besides `key ok w h err`.
- `ImageDraw` has `place` and `clip` besides `src`; `ImageDraw.path` is a function (the `file` case).
- The plan's `IDEIL_MATH=off` hook is not added: `IDEIL_MATH_PREVIEW=off` (M1) and `IDEIL_KATEX=off`
  (renderer off) cover it.
- `IDEIL_GUI_TRACE=1` (named in the plan's tests, not in the tree) is added: one `frame <µs> reqs <n>`
  stderr line per drawn frame. `IDEIL_MATH_TRACE=1`: request / answer lines with latencies.
- Also changed, because typing TeX needs it: with the math preview on, a backslash typed inside a
  formula, or after an odd number of unescaped `$` in a comment / docstring (Lean, by the lexer, lexed on
  the fly when the frame's spans are stale) or Markdown, does not start a Unicode abbreviation (`\sum`
  stays TeX). `$` in code, and the preview off, behave as before. `scripts/mac-drive.sh type` now sends
  US-layout key codes for `\ ' ! @ # $ % ^ & * ( ) _ + { } | : " < > ? ~` (its Unicode key events
  arrived in GLFW as key code 0, an `a`); the same allow-listed codes, nothing else changed.
- Named targets `math:<i>` (the drawn formulas, `PxTargets`) and the probes `math`, `hovertext` for the
  scripted GUI.

## KaTeX

v0.19.1 (2026-10-23), from the official release asset, sha256 of `katex.tar.gz`
`751e29ffb0c5bc184f08692a0aa905ff86a59ced07f635a27e72a7b7bc53036c` (GitHub's digest). Vendored:
`katex.min.js`, `katex.min.css`, 20 woff2 fonts, `LICENSE` (MIT); about 600 KB in the bundle
(`Contents/Resources/katex/`). Hashes of the JS, CSS and licence in `docs/THIRD-PARTY.md`; the fonts:

  - `fonts/KaTeX_AMS-Regular.woff2` `0cdd387c9590a1a9f9794560022dbb59654a7d86f187aa0c81495ad42d3a7308`
  - `fonts/KaTeX_Caligraphic-Bold.woff2` `de7701e42cf1f4cf0b766c03fb27977207eee2f4fd5d76fa82188406da43ea4c`
  - `fonts/KaTeX_Caligraphic-Regular.woff2` `5d53e70ad607c2352162dec9e0923fb54ecdafaccbf604cd8dcf7d00facb989b`
  - `fonts/KaTeX_Fraktur-Bold.woff2` `74444efd593c005e3f4573b44524704c0af0a937fe911cca9e94068d0d140d3f`
  - `fonts/KaTeX_Fraktur-Regular.woff2` `51814d270d06ff0255dba0799994fa4d8c84d11f09951d47595f4abb1f3602dc`
  - `fonts/KaTeX_Main-Bold.woff2` `0f60d1b897938ec918c8ce073092411baf9438f6739465693ff18b0f9d20b021`
  - `fonts/KaTeX_Main-BoldItalic.woff2` `99cd42a3c072d918f2f44984a807cf7aa16e13545fd0875fc07c6c65f99e715b`
  - `fonts/KaTeX_Main-Italic.woff2` `97479ca6cce906abc961ecac96faa5f9ca2e61b8e7670d475826bcdee9a7c267`
  - `fonts/KaTeX_Main-Regular.woff2` `c2342cd8b869e01752a9321dc17213fc40d4d04c79688c1d43f2cf316abd7866`
  - `fonts/KaTeX_Math-BoldItalic.woff2` `dc47344dbb6cb5b655c8460d561f4df5f501b90c804ad3c6cec65fe322351ab1`
  - `fonts/KaTeX_Math-Italic.woff2` `7af58c5ec8f132a2ddde9027c6d7814decce4d3b822a11192a42a20e2e973264`
  - `fonts/KaTeX_SansSerif-Bold.woff2` `e99ae51144bf1232efcc1bfe5add36262c6866b0faab24fa75740e1b98577a62`
  - `fonts/KaTeX_SansSerif-Italic.woff2` `00b26ac825e2095056396e0553b8ac26d3f8ad158c3826e28b4c45b385c4714a`
  - `fonts/KaTeX_SansSerif-Regular.woff2` `68e8c73ef42afd3ccec58bf0fba302cce448938e7fc020a5e31f8a952eee1342`
  - `fonts/KaTeX_Script-Regular.woff2` `036d4e95149b69ff9bcc0cd55771efeb25ffa3947293e69acd78d5ac328c684b`
  - `fonts/KaTeX_Size1-Regular.woff2` `6b47c40166b6dbe21a5dfca7718413f2147fd2399be1ba605d8ad39cedf25dfe`
  - `fonts/KaTeX_Size2-Regular.woff2` `d04c54219f9eaec6d4d4fd42dfb28785975a4794d6b2fc71e566b9cd6db842dd`
  - `fonts/KaTeX_Size3-Regular.woff2` `73d591271b1604960cb10bb90fee021670af7297017e0e98480b332d11f51995`
  - `fonts/KaTeX_Size4-Regular.woff2` `a4af7d414440a1c1790825cfb700cf9cf43b0f2c4b04f0ebc523011ad9853ec0`
  - `fonts/KaTeX_Typewriter-Regular.woff2` `71d517d67827787cfabdf186914cc3358eda539e37931941f2b2fd4a21f68c0b`
