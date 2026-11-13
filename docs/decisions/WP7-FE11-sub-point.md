# WP7-FE11: the sub-point primitive

Spec: `docs/PLAN-7.md` §3.1 FE11 ("a fractional origin per tile and fractional glyph and rule operations in the
`ChromeOp` family, drawn by the raylib backend at device-pixel positions, ignored or rounded by the stub and the
terminal"), with the theme designer's addition (`ChromeOp.translate`, its architecture §4.4) and the two users it is
designed for: pixel scrolling (FE12, FE13; `docs/research/round7/VSCODE-PARITY.md` 2c) and LeAnTeX's display list
(`/Users/eric/Github/LeAnTeX/docs/display-list.md`, drawn by TX4). Status: `docs/status/WP7-FE11.md`. Tests:
`LeanTests/SubPoint.lean`; the golden `tests/gui/golden/half_tile.png`.

## 1. What was added

In `Ideil/Term/Screen.lean`, four constructors of `ChromeOp`, with coordinates in **signed hundredths of a point**:

| Op | Fields | Drawn (raylib) |
|---|---|---|
| `rule x y w h color alpha` | top-left, size | each edge on the nearest device pixel; at least one device pixel thick when not empty |
| `glyph x y ch face size color mirror alpha` | baseline origin, the em | the CoreText atlas's glyph, its origin on the nearest device pixel; `mirror` reflects it in the vertical through the origin |
| `tile col row cols rows x y` | canvas cells, top-left | a block of the canvas at that origin, on the nearest device pixel, in op order (the clip in force cuts it) |
| `shift dx dy op` | an offset, any op | the op moved; for a whole-point drawing op the C store moves the next op, any other op is moved in its own fields |

Faces: 0 the UI font, 1 the editor font, 2 the Codicons, 3 to 31 a font file given with `Backend.glyphFace` (the C
side passes it to CoreText; a face without a file draws in the UI font).

`ChromeOp.translateSub dx dy` (hundredths) and `ChromeOp.translate dx dy` (whole points) cover every constructor:
an op whose `bounds` end at or before the window's left or top edge is dropped; one partly outside is kept for the
clip to cut; a whole-point op moved by whole points to where its `Nat` fields can hold it keeps its constructor
(so a translated scene compares equal to the scene built in place), otherwise it is wrapped in `shift`; `shift`
offsets add up and unwrap again; a `clip` is never dropped, so its `unclip` still pairs with it: it moves to the
whole points that hold the moved rectangle, cut at the window's top and left edges, empty when nothing is left;
`unclip` and the `tiles` marker stay. `ChromeOp.bounds` overstates an op's extent where it is not known exactly (a
text run as 2 em a character, a glyph 4 em from its origin) and never understates it; a `tile` has no bounds (its
size is the backend's cells), so it is never dropped.

## 2. Choices between real alternatives

1. **Unit: hundredths of a point, not 1/64 point.** `TEX-RENDERER.md` §6.1 proposed 1/64 point (FreeType's 26.6).
   IDEiL already measures UI text in hundredths of a point (`UiMetrics`' advances, the cell size × 100), so a text
   position computed from advances needs no conversion, and both units hold a half point exactly (a device pixel
   at 2x). LeAnTeX's scaled points (1/655360 em) convert with one rounding: at 14.52 points to the em the error is
   at most 0.005 point, a hundredth of a device pixel at 2x.
2. **Signed coordinates.** The `Nat` fields of the whole-point ops cannot hold a position left of or above the
   window, which a scrolled item and a translated scene need, and LeAnTeX's display list puts everything above the
   baseline at negative `y`. The new ops take `Int`; the old ones keep `Nat` (no existing producer changes) and
   reach negative positions through `shift`.
3. **A tile as an op, not a sub-point field of `Screen.tiles`.** The tiles are a flat `Array Nat`, six numbers a
   tile, built by `PxFrame.screen` (FE9b's file while this package ran). A seventh and eighth number, or a parallel
   array, would change that contract under every reader and give the tile no clip; pixel scrolling needs both a
   sub-row origin and a clip (the editor tile moved up under the tab strip). An op has both for free: it is drawn in
   order under the clip stack, and `translate` covers it. FE12 replaces the editor's entry in `Screen.tiles` with
   `clip`, `tile`, `unclip` placed before the `.tiles` marker (after the cards), so the images (formula bitmaps)
   and the ops over the tiles are still drawn over it.
4. **`shift` instead of a signed twin of every whole-point op.** The task asks `translate` to keep an op partly
   outside the window. Twins of `rect`, `stroke`, `line`, `text`, `icon`, `shadow` and `image` with `Int` fields
   would double the family and every match on it; one wrapper moves any of them, including constructors added
   later, and also gives a whole-point op a sub-point position (a list's text at a fractional offset, should FE13
   want one). The C store reads it as "the next op is moved"; a rule, glyph, tile or clip under a `shift` is moved
   in its own fields by `Render.drawChrome`, so the store's clip stack never sees a moved scissor.
5. **Device-pixel snapping.** Text and rules are placed on whole device pixels, as the UI text already is
   (`c/ideil_gui_uitext.c`) and as browsers draw borders; positions finer than a device pixel would blur glyphs
   from the atlas and make a 0.04 em rule one or two pixels thick depending on where it falls. A glyph's size is
   rounded to whole device pixels (the atlas is keyed by it): at 14.52 points to the em and 2x, 29 pixels for 29.04.
6. **No new C file.** The rule, glyph and canvas-block drawing (about thirty lines) went into
   `c/ideil_gui_tiles.c`, which composes the canvas already, so `lakefile.lean`'s object tables (TR9's while this
   package ran) are unchanged. `c/ideil_gui_ct.m` changes one constant (three places: the number of font files,
   3 → 32) and its comment; `c/ideil_gui_uitext.c` keys its atlas by up to 32 fonts.

## 3. What TX4 maps a LeAnTeX item to

For a formula at `E` hundredths of a point to the em (the surrounding text's size × 1.21) with its baseline origin
at (`X`, `Y`) hundredths of a point, a length `v` in scaled points of the em is `s(v) = round(v × E / 655360)`:

- `glyph face char x y size exact shadow color source` → `.glyph (X + s x) (Y + s y) char (3 + i) (s size) c
  (mirror := the item is in a `mirrored` range)`, where `i` is the face's index in TX4's table of KaTeX's twenty
  font files, each given once with `Backend.glyphFace (3 + i) path`. `exact = false`: a face whose font lacks the
  character falls back through CoreText's cascade (the same op). `shadow`: an ordinary glyph, drawn first (the list
  is in paint order). `color`: TX4 parses the CSS colour into `Color.rgb`; `none` or a name it does not know is the
  surrounding text's colour.
- `rule x y width height color source` → `.rule (X + s x) (Y + s y) (s width) (s height) c`. Backgrounds come first
  and dashed rules arrive as several rules in the list, so the ops in list order draw them.
- `lines`: each line's items are relative to its own baseline; TX4 adds the line's offset to `Y`.
- A formula moved (scrolled, or embedded in a preview) is moved with `translate` / `translateSub`.

**Not expressible: `path` items** (the surd of `\sqrt`, stacked delimiters, stretchy accents and arrows, braces,
`\cancel` strokes): there is no path op. TX4 rasterises them to alpha bitmaps and draws them through the existing
in-memory image store (`ImageDraw` with a `mem` key, in points), as `TEX-RENDERER.md` §6.1 proposes, or a later
package adds a path op. A path's `clip` maps to a `clip` / `unclip` around its bitmap. `regions`, `parts` and
`lines` are layout data for hit testing and line breaking, not drawing.

## 4. Defaults taken, pending the owner's review

None is visible in the product today: no shipped surface emits the new ops yet (FE12, FE13, TX4 and TH15 will).

1. **Rules at least one device pixel thick**, edges on whole device pixels (browsers' borders); the alternative,
   anti-aliased fractional edges, was not taken (a 0.5-point fraction bar would be a grey two-pixel band).
2. **Glyph sizes rounded to whole device pixels** (§2, 5).

## 5. How it is checked, and what is not

- `LeanTests/SubPoint.lean` (stub): every op's backend call with its signed hundredths, `shift` as `ui shift` before
  a whole-point op and in the fields of the others, a frame's chrome planned and sent in order; `translate` over one
  sample of every constructor, their number read from the environment when the test is compiled (a constructor
  without a sample fails the test: planted once, it failed); a LeAnTeX fraction's items as ops; the terminal's
  cell updates unchanged by chrome.
- The golden `half_tile` (`tests/gui/golden_half_tile_mouse.txt`, 2x): every canvas tile half a point off
  (`IDEIL_GUI_TILE_SHIFT=50,50`) and `IdeilGui.Render.subPointSample` (`IDEIL_GUI_SUBPT_SAMPLE=1`; both are test
  hooks of `Ideil.Rt.TestHooks`, read by the test build only, and the product binary holds neither name: rules, glyphs of
  faces 0 to 2, one mirrored, a shifted text and rounded rectangle, a canvas block under a clip, at half points).
  In the raw 2x shot the editor tile equals the unshifted shot's moved by exactly one device pixel right and down
  (3,646,346 of 3,646,928 pixels; the rest are the overlays drawn over the tiles, which do not move); a 0.3-point
  rule at y 700.5 covers exactly device row 1401 and a 1.25-point one rows 1409 to 1411. The reference differs from
  `v3_1_project` by 1.9 % of its pixels (20.7 % in the worst 64-point tile), so the comparison catches a tile drawn
  on the whole point. The nine existing goldens stay at 0 px.
- Not verified: a glyph of a font-file face (3 to 31) on screen. The path is built and linked, and TX4 brings the
  KaTeX fonts; the stub test pins the calls, and faces 0 to 2 go through the same atlas call on screen.
