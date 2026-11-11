# Decision: app-icon variants A, B, C (WP6-A1)

**Ask.** Eric: remove the text, make the turnstile's lines slightly thicker, slightly widen the
range of colours in the background. He picks one of three variants; the shipped
`mac/IDEIL.icns` is unchanged until he does.

**What was measured.** The shipped ⊢ is the Apple Symbols glyph at 640 pt on the 1024 canvas.
Both strokes are **33 px** (4.0 % of the 824 px tile), square-ended, the glyph spans
359 × 361 px, and its top sits at y = 150, pushed up to make room for the name. Its background
is a vertical two-stop gradient from (24,36,74) to (16,110,128). At 16 px the strokes are
0.52 px wide and render as a grey smear, and the name is an unreadable amber blur.

**What changed in `scripts/mac-icon.py`.** The turnstile is now two vector bars with a T joint,
drawn 8× supersampled and box-filtered. Each icon size is rendered from the vectors rather than
downscaled from 1024. It is optically centred: shifted right by 0.28 × (box centre − area
centroid), about 22 px, because the ⊢'s mass sits on the left, and lifted 6 px. At ≤ 64 px the
bars' leading edges snap to the pixel grid. At ≤ 32 px the bar ends snap too, and strokes
thinner than one pixel are widened to exactly 1 px (all variants at 16 px). Parameters per
variant: stroke, extent, cap (square or soft corner radius), gradient stops, gradient angle,
optical shift and lift. `--variant current` (the default, so `bundle-app.sh` is unaffected) runs
the original drawing code. It matches the original script's output to within 1 colour level from
gradient quantisation. Both differ from the committed `.icns` by up to 236 levels on glyph edges,
which predates this change (font or rasteriser drift since 081dde5).
`--variant a|b|c` writes that variant's `.icns`, `--png` also saves the 1024 px PNG, and
`--sheet DIR` writes the comparison sheet.

| | stroke | extent | caps | background |
|---|---|---|---|---|
| current | 33 | ~360 | square | (24,36,74) → (16,110,128), vertical, + name |
| **A** | 38 (+15 %) | 380 | square | (20,30,68) → (14,122,138), vertical |
| **B** | 41 (+24 %) | 390 | square | (14,22,58) → (10,138,148), vertical |
| **C** | 45 (+36 %) | 400 | soft, r = 0.18 × stroke | (10,16,48) → (20,72,110) at 55 % → (8,156,154), axis tilted 18° (light end bottom right) |

The extent grows a little with the stroke so the proportions (stroke ≈ 10–11 % of extent) stay
close to the glyph's 9 %. The ⊢ fills about 47–49 % of the tile, which the removed text frees up.

**Evidence.** `docs/qa/round7/logo/contact-sheet.png` has light and dark desktops. Rows are
current, A, B and C. Columns are 1024 (at 256), 128, 32 and 16 px, plus 32 ×4 and 16 ×8
nearest-neighbour zooms. The 1024 px PNGs are `icon-{current,a,b,c}-1024.png` next to it. At 16 px
all three variants show a crisp one-pixel ⊢, where the current icon shows a smear. At 32 px the
stroke differences are visible.

**Recommendation: B.** It is the clearest response to all three asks while still reading as the
same icon. The stroke gain (+24 %) is visible at 128 and 1024 px without looking heavy. The
deeper navy top and brighter teal bottom give the tile noticeably more depth and keep the
same two-colour vertical identity. A is so close to the current look that, once the text is
gone, the colour change is hard to see. C is the most modern-looking (diagonal, three stops,
softened ends) but changes three things at once, which is more than "slightly". It is the pick
if Eric wants the icon to feel newer. Any variant can be fine-tuned by editing one line of
`VARIANTS`.

## Round two (WP6-A1c): flipped background, gold turnstile

**Ask.** Eric, on the first sheet: "Can you render the logos so the gradient is flipped, and the
turnstile color goes from white to the gold color "IDEIL" was? I think that would look great
against the gradient?! I think C (45) flipped is likely the way to go". "Goes from white to the
gold" has two readings, so both are rendered.

**New parameters in `scripts/mac-icon.py`** (optional `VARIANTS` keys; absent keys keep round-one
behaviour, and `current`, A, B, C and `contact-sheet.png` re-render byte-identical):

| key | meaning |
|---|---|
| `flip` | reverse the background stops (position p → 1 − p); the axis angle stays, so for C the light teal end moves to the top left |
| `ink` | solid turnstile colour (default near-white (240,244,248)) |
| `ink_stops` | turnstile gradient instead of a solid ink, along the background's axis, spanning the turnstile's own bounding box |
| `note` | extra text on the sheet label |

Named variants: `{a,b,c}-flip-gold` (solid amber (255,196,92), the old "IDEIL" colour) and
`{a,b,c}-flip-whitegold` (gold (255,196,92) → white (240,244,248)), plus `c-flip-gold-tuned`.
For the white→gold reading I chose the gradient that runs opposite in lightness to the background:
gold at the axis start (top / top left, over the light teal), white at the end (bottom / bottom
right, over the navy). `--sheet2 DIR` writes `contact-sheet-2.png` and the two C PNGs.

**Evidence.** `docs/qa/round7/logo/contact-sheet-2.png` uses the same layout as sheet one: light
and dark desktops, columns 1024 (at 256), 128, 32 and 16 px, plus 32 ×4 and 16 ×8 zooms. Rows are
C (round one, for reference), C flip gold, C flip white→gold, B flip gold, B flip white→gold,
A flip gold, and C flip gold tuned. The 1024 px PNGs are `icon-c-flip-gold-1024.png` and
`icon-c-flip-whitegold-1024.png`.

**Contrast** (WCAG ratio between ink and the tile directly beneath it, measured on the 1024
render):

| variant | top of stem (over teal) | bottom of stem (over navy) | right end of bar |
|---|---|---|---|
| C (round one, white) | 12.7 | 7.3 | 8.6 |
| C flip gold | 4.0 | 7.8 | 7.1 |
| C flip white→gold | 4.0 | 10.2 | 8.8 |
| B flip gold | 3.9 | 7.9 | 5.6 |
| B flip white→gold | 3.9 | 11.2 | 6.6 |
| A flip gold | 4.4 | 7.6 | 5.8 |
| C flip gold tuned (light stop (6,128,132)) | 4.6 | 7.8 | 7.1 |

Nothing washes out. The weakest spot is the top of the stem, where gold sits on the lightest
teal, at about 4:1. That is above the 3:1 guideline for graphics, and the gold still reads clearly
there at every size. With C's 18° tilt the horizontal bar and most of the stem sit over the
mid-to-dark part of the tile, so C keeps better contrast along the bar than B or A, which have a
vertical axis. At 16 px every gold row shows a crisp one-pixel ⊢. At 32 px the bar has the same
faint half-pixel shadow row under it that round one had (grid snapping), and it is no worse in gold.
The white→gold turnstile reads mostly as pale gold or cream at 128 px and below. Its gradient only
shows at large sizes, and at 16 px it is indistinguishable from solid gold. The opposite
orientation (white over the teal, gold over the navy) would lift the weakest spot to about
5.7:1, but it puts the plainer colour where the eye lands first. I kept the requested
orientation.

**Suggested adjustment (an extra row, not a replacement).** `c-flip-gold-tuned` deepens C's light
stop from (8,156,154) to (6,128,132), which lifts the top-of-stem contrast from 4.0 to 4.6. The
tile keeps its teal-to-navy look but loses a little glow at the top-left corner. It is optional,
since the faithful version is already legible.

**Recommendation: C flipped + solid gold** (`c-flip-gold`). It is what Eric leaned towards. Amber
on the navy and teal tile is warm and distinctive and stays crisp at 16 px. The single flat colour
reads better at small sizes than the white→gold gradient, which mostly looks like a paler gold
unless the icon is large. If he likes the gradient idea at 1024, `c-flip-whitegold` is the
alternative. If the top of the tile feels too bright behind the gold, use the tuned light stop.
`mac/IDEIL.icns` is still unchanged. To ship, run `python3 scripts/mac-icon.py --variant c-flip-gold`.
