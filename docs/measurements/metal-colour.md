# The Metal layer's colour: an OpenGL surface and the Metal layer, captured

What the window shows for known colours on raylib's OpenGL surface and on the Metal layer, tagged sRGB
and untagged, and why the GUI's Metal layer is untagged. The design is in
[`docs/design/native-view.md`](../design/native-view.md) ("The Metal backend").

## Set-up

A probe program draws the same swatches through `c/ideil_r.h` twice: once over the raylib backend
in a raylib window (`InitWindow` with `FLAG_WINDOW_HIGHDPI`), once over the Metal backend in the
native window. Each swatch is one `ideil_r_rect` of 50 × 50 points on a clear of `0x202020`; the two
blends are a rectangle drawn over another. The window is shown (not focused) under the GUI lock and
captured with `screencapture -x -o -l <window number>`; the value read is the swatch's centre pixel
of the capture. M2 Ultra with one display, an external 5K display (S27C900P, 5120 × 2880 pixels,
two pixels a point), 2 December 2026. The untagged column was captured twice on that display, once
when the layer was made untagged and once in an independent check of it: both gave the twelve values
of the GL column. The capture is in the display's colour space, as the window server composes it.

## Figures

| Drawn (`0xRRGGBB`) | GL surface | Metal, layer tagged sRGB | Metal, layer untagged |
|---|---|---|---|
| `000000` | `000000` | `000000` | `000000` |
| `808080` | `808080` | `808080` | `808080` |
| `ffffff` | `ffffff` | `ffffff` | `ffffff` |
| `800000` | `800000` | `751708` | `800000` |
| `008000` | `008000` | `377d17` | `008000` |
| `000080` | `000080` | `01037d` | `000080` |
| `c04040` | `c04040` | `b24b43` | `c04040` |
| `40c040` | `40c040` | `67bd4b` | `40c040` |
| `4040c0` | `4040c0` | `4041bc` | `4040c0` |
| `ff0000` at 50 % over `0000ff` | `80007f` | `75197d` | `80007f` |
| `000000` at 50 % over `ffffff` | `7f7f7f` | `7f7f7f` | `7f7f7f` |
| the clear `202020` | `202020` | `202020` | `202020` |

## What the figures say

- **raylib's GL surface is not colour-matched.** Every value reaches the display as it was drawn:
  the theme's sRGB colours are shown as the display's own primaries, so saturated colours look more
  saturated on this wide-gamut display than the theme's author chose (`800000` stays `800000` in the
  display's space).
- **The Metal layer tagged sRGB is colour-matched.** The window server converts its sRGB values to
  the display's space, as a web page or VS Code's window is: greys, black and white are the same
  (sRGB and the display share the white point and the transfer curve), and the colours move by up
  to 55 per channel (`800000`: red −11, green +23, blue +8; `40c040`: red +39, green −3, blue +11).
- **Blending is the same.** The 50 % blends are computed on the encoded values in both (the
  pixel format is `BGRA8Unorm`, not `_sRGB`), so the Metal result is the GL result (`80007f`)
  converted like any other colour (`75197d`); a grey blend is identical (`7f7f7f`).
- **Identity is not possible with the sRGB tag.** To capture as the GL surface does, the shader
  would have to write each colour as the sRGB value that the conversion maps to the display's
  value. For saturated colours that value is outside sRGB (a display primary such as `800000` has
  negative green and blue in sRGB), and an 8-bit unsigned target cannot hold it; for the others it
  would undo the colour matching that the tag is for. So the shader writes the drawn value, and the
  difference above is the colour matching itself.
- **Identity is possible without the tag**: the untagged layer (no colour space: the values are the
  display's) captures exactly as the GL surface on all twelve swatches.

## The choice

The Metal backend makes its layer untagged (`c/ideil_r_metal.m` sets its `colorspace` to none; a new
`CAMetalLayer`'s colour space is sRGB, so a layer that sets nothing is tagged sRGB and shows the
middle column; `tests/gui/uncover_check.sh` fails on a layer of the backend that has a colour space): the theme's
values reach the display as they are, as on the GL surface, and the themes keep the look they were
made with. The sRGB tag would show the theme's colours as their sRGB values on any display (as a web
page's), at the cost of the shifts in the table. The shots of the test suites are not affected
either way: they read the target's or the window texture's bytes, which are the drawn values in
both cases (`metal-goldens.md`).
