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
