# The golden images on Metal

How the golden images of the chrome (`tests/gui/golden.sh`) compare between the raylib executable
`ideil-gui` and the Metal executable `ideil-gui-metal`. The design is in
[`docs/design/native-view.md`](../design/native-view.md) ("The Metal backend").

## Set-up

`bash tests/gui/golden.sh <out>` and `IDEIL_GUI_EXE=metal bash tests/gui/golden.sh <out>` on the same
tree, M2 Ultra, 2 December 2026: the fourteen shots, each at 2 pixels a point (the 2x target of
`IDEIL_GUI_SCALE=2`, read back from the target). Two comparisons:

1. the suite's own: each shot against `tests/gui/golden/<name>.png` at point resolution, per channel
   ±8, at most 0.5 % of the unmasked pixels (`tests/gui/golden_cmp.py`);
2. exact: each Metal shot against the raylib shot of the same run, byte for byte at 2 pixels a point,
   every pixel whose value differs in any channel counted, no mask.

## Figures

| Shot | Suite's comparison, raylib | Suite's comparison, Metal | Exact, Metal against raylib |
|---|---|---|---|
| `reference_0_empty` … `reference_8_status_shown` (9 shots) | 0 px | 0 px | 0 px each |
| `math_golden_doc`, `math_golden_preview` | 0 px | 0 px | 0 px each |
| `half_tile` | 0 px | 0 px | 0 px |
| `theme_designer` | 0 px | 0 px | 0 px |
| `pane_math` | 0 px | 0 px | 6,462 px, all inside the status bar's check card |

The tolerance the suite applies on Metal is its usual one (±8 per channel, 0.5 %); no shot needs
it: 13 of 14 shots are the same bytes as raylib's.

## Every differing pixel explained

The 6,462 pixels of `pane_math` lie in one rectangle, x 1466 to 2191, y 1760 to 1783 (device
pixels): the status bar's check card, `check: con-leche ✓ 24 (284 ms)` on raylib and `(326 ms)` on
Metal. The card shows how long the check took, which differs from run to run on either executable;
the suite masks it (`@card:status`). The glyphs, their positions and every other pixel of the shot
are the same.

No pixel differs from rounding of the rounded boxes' edges, from colour conversion or from texture
filtering:

- the rounded boxes (`ideil_r_sdf`) are drawn by the same signed distance and coverage, written in
  the Metal Shading Language from the GLSL of the raylib backend (`ideil_r_raylib_sdf.c` of that
  build) and compiled with safe maths
  (`MTLMathModeSafe`), from the same four vertices and the same packed shape;
- blending is the same: src × a + dst × (1 − a) on all four channels, on the encoded values
  (`RGBA8Unorm` targets, not `_sRGB`), so no sRGB rounding enters;
- the 2x target is drawn onto the window with bilinear sampling on both, but the shots read the
  target itself, before that step; the glyph atlas and the masks are sampled by points at texel
  centres on both.

What the goldens do not cover: the window's own frame (the shots read the 2x target), the
trilinear sampling of an image tab, and the layer's colour on the display (`metal-colour.md`).
