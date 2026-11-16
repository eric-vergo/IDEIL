# WP5-V1: pixel chrome foundation (API, fonts, layout model, how to move chrome to pixels)

2026-11-09, round 5 package V1 (`docs/PLAN-5.md` §V1). Status: `docs/status/WP5-V1.md`.

## What V1 delivers

The GUI was a monospace cell grid with four cell-unit "deco" primitives. V1 adds drawing in
**window points** next to the grid, a proportional UI font with measurement, Codicons, a pixel
layout, pixel hit-testing, and moves **one** chrome element onto it end to end: the status bar
(22 pt, SF Pro 12, Codicons for ⑂ ⊗ ⚠). Everything else is still cells, for V3. The editor font is
VS Code's macOS default (Menlo 12, line height 18).

## API

### Screen (pure, `Ideil/Term/Screen.lean`)

```lean
inductive ChromeOp where
  | rect   (x y w h : Nat) (color : Color) (radius : Nat := 0) (alpha : Nat := 255)
  | stroke (x y w h : Nat) (color : Color) (thick : Nat := 1) (radius : Nat := 0) (alpha : Nat := 255)
  | line   (x0 y0 x1 y1 : Nat) (color : Color) (thick : Nat := 1) (alpha : Nat := 255)
  | text   (x y : Nat) (text : String) (size : Nat) (color : Color) (weight : Nat := 400) (alpha : Nat := 255)
  | icon   (cp x y size : Nat) (color : Color) (alpha : Nat := 255)
  | clip   (x y w h : Nat)      -- intersected with the clip in force
  | unclip
Screen.chrome : Array ChromeOp   -- beside decos / images / webs
```

Points, top-left origin. `text`'s (x, y) is the top-left of the line box (ascender to
descender; `UiMetrics.lineBox size`); `size` is the em (CSS `font-size`). `icon` is `size` points
square. `IdeilGui.Render.plan` sends the chrome like the decorations: `chromeClear` + every op, only
when the array differs from the previous frame's (or on a full repaint); the backend replays the
stored ops every frame after the cells, decorations and images, before the cursor.

### Backend (`IdeilGui/Backend.lean`, all with no-op defaults)

```lean
pixelChrome     : Bool                                   -- raylib: true (IDEIL_PX_CHROME=off: false); stub: false
chromeClear     : IO Unit
drawUiText      : (x y : Nat) → (text : String) → (size : Nat) → (color : UInt32) → (weight : Nat) → IO Unit
measureUiText   : (text : String) → (size weight : Nat) → IO Nat          -- hundredths of a point
uiAdvances      : (chars : String) → (size weight : Nat) → IO (Array Nat) -- line box, then one advance per char
drawRectPx      : (x y w h : Nat) → (color : UInt32) → IO Unit
drawRoundRectPx : (x y w h radius : Nat) → (color : UInt32) → IO Unit
strokeRectPx    : (x y w h radius thick : Nat) → (color : UInt32) → IO Unit
drawLinePx      : (x0 y0 x1 y1 thick : Nat) → (color : UInt32) → IO Unit
drawIcon        : (codepoint x y size : Nat) → (color : UInt32) → IO Unit
clipPx          : (x y w h : Nat) → IO Unit
unclipPx        : IO Unit
iconsAvailable  : IO Bool
windowPt        : IO (Nat × Nat)
setStatusBand   : (pt : Nat) → IO Unit
pointerPt       : IO (Option (Nat × Nat))
resolveColor    : Color → (alpha : Nat) → (fg : Bool) → UInt32         -- 0xRRGGBBAA
```

Colours reach the backend resolved (`0xRRGGBBAA`, alpha blends in raylib). The stub logs
`ui clear`, `ui text <x> <y> <size> <weight> <rrggbbaa> "…"`, `ui rect …`, `ui round … r<radius>`,
`ui stroke … r<radius> t<thick>`, `ui line <x0> <y0> <x1> <y1> t<thick> <color>`,
`ui icon <hex cp> <x> <y> <size> <color>`, `ui clip …`, `ui unclip`, `ui band <pt>`
(`LeanTests/PixelChromeBase.lean` §1). Measurement in the stub (and the terminal) is the fixed rule
`UiMetrics.defaultAdvance` (0.55 em, wide characters 1 em, line box 1.2 em), so tests are
deterministic. The TUI backend is untouched (cells).

The PLAN's interface contract named `measureUiText … : IO Nat` "in window points": it returns
hundredths of a point, because glyph advances are fractional (SF 12 at 2×: 0.5 pt steps) and sums
of rounded widths drift.

### Pure measurement (`Ideil/UI/UiText.lean`)

Layout and hit-testing run in the reducer (pure), so text widths come from a table, not from IO:
`State.uiMetrics : UiMetrics` holds, per (size, weight) of `UiMetrics.faceKeys` (11/12/13 ×
regular/bold), the line box and the advance of each of `UiMetrics.chars` (ASCII, Latin-1, ~50
chrome symbols), fetched once by the GUI shell (`IdeilGui.uiMetricsOf`, again when the DPI scale
changes). The C side draws text with exactly those advances (`ideil_gui_ui_text`, no kerning; the
fallback glyphs too), so `UiMetrics.width` is the drawn width. API: `advance`, `width` (×100),
`widthPt`, `lineBox`, `ellipsize (size weight s w)` (cut to `w` points with `…`), `faceOf`.

### C (`c/ideil_gui_ui.c`, `_px.c`, `_icons.c`; each < 100 lines, PURITY rows)

- `ideil_gui_ui.c`: the UI font: SF Pro (`/System/Library/Fonts/SFNS.ttf`, what VS Code's
  `-apple-system` resolves to), bold = Helvetica Neue Bold (face 1 of `HelveticaNeue.ttc`; stb_truetype
  reads only the variable SF's default instance, regular — the PLAN's fallback), loaded at points ×
  DPI (1:1 texels on Retina), 8 sizes cached; a glyph SF lacks comes from the editor's fallback chain
  at the same height. TrueType helpers: `.ttc` face selection (the face's table directory is moved to
  offset 0, its absolute table offsets stay valid) and the em ratio `(ascender − descender) /
  unitsPerEm` (stb sizes fonts by that height, CSS by the em).
- `ideil_gui_px.c`: the op store (4096 ops, 64 KiB text pool) and its replay with an 8-deep
  intersected clip stack (`BeginScissorMode`, which raylib scales for HiDPI).
- `ideil_gui_icons.c`: Codicons (`vendor/codicons/codicon.ttf`, CC BY 4.0, `docs/THIRD-PARTY.md`)
  loaded per pixel size with the whole U+EA60–ECFF block, 4 sizes cached. Lean finds the file
  (`IdeilGui.Raylib.codiconPath`: `IDEIL_CODICONS`, the bundle's `Contents/Resources`, the source
  tree); `bundle-app.sh` ships it with `Credits.html` (About IDEIL). Names → code points:
  `Ideil/UI/Codicon.lean` (generated by `scripts/gen-codicons.py`: `Codicon.cp "name"`, constants
  `gitBranch error warning check close gear chevronRight chevronDown files search sourceControl …`).

## Fonts

| Use | Font | Size | Why |
|---|---|---|---|
| Editor | Menlo Regular (`Menlo.ttc` face 0) | 12 pt em, line height 18 (`round(size × 1.5)`) | VS Code macOS defaults `editor.fontFamily` Menlo, `fontSize` 12, `lineHeight` 18 |
| Editor fallbacks | Apple Symbols, Arial Unicode, then on demand SFNS, Arial Unicode, AppleGothic, STIX Two Math, Courier New | same | the round-4 chain unchanged (Menlo takes SF Mono's place as the primary, as a user font always did; SF Mono when Menlo is missing) |
| UI | SF Pro (`SFNS.ttf`) | 11 / 12 / 13 pt | VS Code's `-apple-system`; status bar 12 |
| UI bold | Helvetica Neue Bold | same | stb reads only SF's default (regular) instance |
| Icons | Codicons 0.0.46-24 | 14 pt in the V1 status bar (VS Code: 16) | VS Code's icon font |

Sizes are ems (as CSS): `ideil_gui_load_font` multiplies the em by the primary font's ratio
(Menlo 1.164, SF 1.178). The editor cell is whole canvas pixels: Menlo 12 at 2× advances 14 px
(7 pt; VS Code: 7.22 pt fractional), 36 px high. Zoom (Cmd-= / Cmd-- / Cmd-0) steps 1 pt between 6
and 40, reset 12, line height following. `IDEIL_GUI_FONT` still overrides (a `.ttc` now works, face 0).

## Layout model

```
+-------------------------------------------------+  window W × H points
| cell grid: cols × (rows − 1) cells from (0, 0)  |r|  right strip (< 1 cell)
|   …                                             |i|
|   message row (rows − 2)                        |g|
+-------------------------------------------------+-+
| slack (< 1 cell high; hits the message row)         |
+-----------------------------------------------------+
| status band, 22 pt, full width (the status row)     |
+-----------------------------------------------------+
```

- `PxGeom {winW winH cellW cellH dpi statusH}` (cell in hundredths of a point) is measured by the GUI
  shell every frame (`IdeilGui.pxSync`) into `State.pxGeom` (`none` in the terminal and in stub tests
  that do not opt in). `PxGeom.cols/gridRows/rows/windowFor`.
- `PxLayout.of g : PxLayout {geom window grid status slack right}`: the four rectangles tile the
  window (checked at 1280×800, 1920×1200, 100 % and 200 %). `layout s` attaches it
  (`Layout.px : Option PxLayout`, `Layout.withPx`); `PxLayout.ofCells (r : Rect) : PxRect`,
  `cellAt`, `Layout.pxOf (r : Rect)` (the status row → the band), `Layout.hitPt x y : Option Region`.
- The reducer keeps its cell `Layout` unchanged: the status bar is still the last row
  (`Layout.status`), shown by the band. So every cell rule (message row, overlays, menus anchored at
  the status row) is untouched, and the raylib backend's `size` counts the band as that row
  (`(H − 22)/ch + 1` rows; `ideil_gui_set_cell` sizes the window as `(rows − 1)` cells + 22 pt).
- Mouse: `Mouse.pt : Option (Nat × Nat)` (points) on every real GUI event (`Mouse.decodePt`, which
  also puts a press in the band on the status row and one in the slack on the message row). Scripted
  `mouse`/`move` steps and the TUI have no point and keep the cell rules.
- Web views: they still get their rects from cells (`WebSync.webPoints`); with the grid at the window's
  origin that is `PxLayout.ofCells` (test §9), and their panes never reach the band.

## The status bar (worked example)

`Ideil/UI/PxChrome.lean`:
1. Content: `View.statusText s` as before (all the fitting rules), cut into pieces at `|` and runs of
   ≥ 2 spaces (`pieces`).
2. Placement: `segments … .cells` puts each piece where its first cell was (`col × cellW`), its hit
   target its old cell span; `.packed` (for V3) lays pieces out from measured widths with 5 pt
   padding. V1 ships `.cells`, so every scripted click, the `LeanTests` that replay the mouse scripts
   and real clicks reach the same items, and the text is the UI font's.
3. Drawing (`statusOps`): the band's rect (`chrome.status` bg), the slack's rect (editor bg), per
   piece its text runs (12 pt, vertically centred) and Codicons for ⑂ ⊗ ⚠ (`iconOf`; text when the
   font is missing), clipped to the piece's room when it does not fit.
4. Hits: `statusCol? s x y` → the cell column under the point (within an item) → the unchanged
   `RunChrome.statusHit`; `RunChrome.statusHitM s m` picks points or cells; `shapeAt` takes the
   pointer's point for the hand.
5. Wiring: `IdeilGui.present` sets `Screen.chrome := PxChrome.ops st` when `pxGeom` is set; the cell
   status row is still written (hidden under the band) so cell-level tests and the canvas shot keep it.

## How to move a chrome element to pixels (recipe for V3)

1. **Region.** Give it a `PxRect` in `PxLayout` (add a field; keep the tiling test in
   `LeanTests/PixelChromeBase.lean` §2 green). If it sits at a window edge, shrink the grid (as the band
   does at the bottom). If it sits *inside* the grid (tab strip, breadcrumbs, section headers), the
   grid needs an origin offset or row bands first — see "Next steps" below.
2. **Cells.** Decide what the reducer's `Layout` keeps for it. Cheapest: keep its cell rect as a
   logical row/column (as the status row), drawn by pixels; the cell content stays for tests.
3. **Ops.** Write `fooOps (s : State) : Array ChromeOp` in `PxChrome` (or a sibling module that
   imports `View`), measure with `s.uiMetrics` (`widthPt`, `ellipsize`, `lineBox`), icons from
   `Codicon`; append it to `PxChrome.ops`.
4. **Hits.** A pure `fooHitPt (s) (x y)` over the same placement function the drawing uses (never a
   second copy of the geometry); call it from the reducer's mouse branch when `m.pt` is set, keep the
   cell rule for `m.pt = none`. Pointer shapes: `shapeAt … pt?`.
5. **Tests.** Stub log lines (`pixelChrome := true` on `Stub.backend`, `pixRef`/`dpiRef` set), the
   geometry at the three window sizes, hits in points = hits in cells (or new expectations),
   a mouse-only GUI script if behaviour changed; `gui-regress.sh` probes if a colour or ink region
   moved (explain in the status file).
6. **Colours.** From the theme slot (V2 adds the VS Code ones); alpha only on `ChromeOp`s.

## Next steps (V2 / V3)

- **V2:** the band colours come from `chrome.status` already; the C hard-coded colours
  (`c/ideil_gui.c` BG and cursor, `ideil_gui_win.c` clear) are untouched by V1. `resolveColor` keeps
  alpha, so `#RRGGBBAA` slots can be drawn unblended in chrome ops.
- **V3, grid origin:** chrome at the top/left (title bar 35, activity bar 48, tab strip 35) needs the
  cell grid to start at an offset: add `ox oy` to `PxGeom`, translate the canvas draws in C
  (`rlTranslatef` after `BeginTextureMode`, and in the replays), subtract it in `Mouse.decodePt`
  and `WebSync.webPoints` (use `PxLayout.ofCells`). Chrome *between* cell regions (tab strip above
  the editor only, breadcrumbs, sidebar section headers) needs per-row y offsets (row bands) or
  per-region lattices; a row band (all columns get the gap) is the smaller step.
- **V3, status bar:** switch `PxChrome.placement` to `.packed` (left/right groups, hover background
  `statusItemHoverBg`), and update the five mouse scripts that click it (`lang_mouse`, `targets_mouse`,
  `menus_mouse`, `sorry_tracker_mouse`, `blueprint_build_mouse`) and their pinned `LeanTests`: in
  points the item positions depend on the real font, so pin them through the geometry file or a
  script step that names the item.
- Hover states need the pointer in the state (`Mouse.pt` of the motion events; `dedupMotion` is by
  cell today: dedup by point inside pixel chrome).
