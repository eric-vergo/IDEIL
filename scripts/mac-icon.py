#!/usr/bin/env python3
"""Draw the IDEiL app icon (mac/IDEiL.icns) and its welcome-page mark (mac/logo.png).

The icon is a 1024 px canvas holding the standard 824 px macOS rounded square
(radius 185) with a soft drop shadow, a gradient fill, and a turnstile (⊢).

The shipped icon is the variant "ideil" (the default; round 6 A1b, Eric's pick):
C's geometry (45 px strokes, slightly rounded ends) on C's diagonal navy/teal
gradient flipped (light teal top left, navy bottom right) with the light stop
deepened to (6,128,132), and the turnstile in solid gold (255,196,92). It is the
exploration variant c-flip-gold-tuned under its final name.

Exploration variants (WP6-A1, kept for the record; docs/decisions/WP6-A1-logo.md):
  a, b, c  no text; the turnstile is drawn as two vector bars (see VARIANTS),
           optically centred, with progressively thicker strokes and a wider
           colour range in the background (WP6-A1, docs/decisions/WP6-A1-logo.md).
  <v>-flip-gold, <v>-flip-whitegold  (v = a, b, c; round two, WP6-A1c)
           variant v with its background gradient reversed (light end where the
           dark end was) and the turnstile in the old wordmark's amber (255,196,92),
           solid, or as a white -> amber gradient along the background's axis with
           the white end over the dark end of the background.
  c-flip-gold-tuned
           c-flip-gold with the light (teal) stop deepened from (8,156,154) to
           (6,128,132): a suggested adjustment that lifts the weakest gold-on-teal
           contrast (top of the stem) from about 4.0:1 to about 4.6:1. Chosen: "ideil".
The round-five icon (Apple Symbols glyph plus the old wordmark) is no longer drawn
here; it is in git history before round 6 A1b, and the first row of the committed
docs/qa/round7/logo/contact-sheet.png shows it.

For the vector variants every icon size is rendered directly from the vector
description (supersampled, then box-filtered down), and at small sizes the bar
edges are snapped to the pixel grid so 16 and 32 px stay crisp.

Usage:
  python3 scripts/mac-icon.py [out.icns] [--variant ideil|a|b|c|...] [--png out.png]
  python3 scripts/mac-icon.py --logo mac/logo.png [--size 256]   # the welcome-page mark
  python3 scripts/mac-icon.py --sheet DIR     # contact sheet + 1024 px PNG of each variant
  python3 scripts/mac-icon.py --sheet2 DIR    # round-two sheet (flipped / gold) + C PNGs
Needs Pillow; writing .icns also needs macOS `iconutil`.
"""
import argparse, math, os, subprocess, tempfile
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FONT = "/System/Library/Fonts/Menlo.ttc"            # sheet labels
S = 1024                       # canvas; macOS icons fill an 824 px rounded square inside it
TILE, RADIUS = 824, 185
PAD = (S - TILE) // 2          # 100
SS = 8                         # supersampling factor for the vector turnstile
INK = (240, 244, 248)          # near-white turnstile colour (the round-five icon's)
GOLD = (255, 196, 92)          # the amber of the old wordmark in the round-five icon

# Measured on the round-five icon (Apple Symbols ⊢ at 640 pt): both strokes are 33 px,
# square-ended, the glyph spans 359 x 361 px and its top sits at y = 150.
CURRENT_STROKE = 33

# Vector variants. All lengths are in 1024-canvas pixels.
#   stroke   bar thickness (round-five glyph: 33)
#   extent   width and height of the turnstile's bounding box (round-five glyph: ~360)
#   cap      "butt" = square ends (as the glyph); "soft" = ends rounded by soft*stroke
#   stops    gradient stops [(position 0..1, (r,g,b))], position along the gradient axis
#   angle    gradient direction in degrees from vertical (0 = top to bottom;
#            positive tilts it so the light end moves toward the bottom right)
#   shift    optical horizontal shift as a fraction of (box centre - area centroid);
#            the ⊢'s mass sits on the left, so the box is nudged right a little
#   lift     optical vertical lift in px (a shape centred exactly looks low)
# Optional keys (round two; absent = round-one behaviour):
#   flip     True reverses the background stops (position p -> 1 - p), so the light
#            end sits where the dark end was; the axis angle is unchanged
#   ink      solid turnstile colour (default INK, near-white)
#   ink_stops  turnstile gradient [(position, (r,g,b))] instead of a solid ink; the
#            ramp runs along the same axis as the background (angle) but spans only
#            the turnstile's bounding box, so the whole colour range shows on the ⊢
#   note     free text appended to the contact-sheet label
VARIANTS = {
    "a": dict(stroke=38, extent=380, cap="butt", soft=0.0, angle=0, shift=0.28, lift=6,
              stops=[(0.0, (20, 30, 68)), (1.0, (14, 122, 138))]),
    "b": dict(stroke=41, extent=390, cap="butt", soft=0.0, angle=0, shift=0.28, lift=6,
              stops=[(0.0, (14, 22, 58)), (1.0, (10, 138, 148))]),
    "c": dict(stroke=45, extent=400, cap="soft", soft=0.18, angle=18, shift=0.28, lift=6,
              stops=[(0.0, (10, 16, 48)), (0.55, (20, 72, 110)), (1.0, (8, 156, 154))]),
}

# Round two (WP6-A1c). With the background flipped, position 0 of the axis (top /
# top left) is light and position 1 (bottom / bottom right) is dark. The white ->
# gold turnstile runs the other way in lightness: gold at position 0 (over the light
# teal), white at position 1 (over the navy).
WHITEGOLD = [(0.0, GOLD), (1.0, INK)]
for _b in ("a", "b", "c"):
    VARIANTS[f"{_b}-flip-gold"] = dict(VARIANTS[_b], flip=True, ink=GOLD)
    VARIANTS[f"{_b}-flip-whitegold"] = dict(VARIANTS[_b], flip=True, ink_stops=WHITEGOLD)
# Suggested adjustment (not a replacement): deeper light stop under the top of the stem.
VARIANTS["c-flip-gold-tuned"] = dict(VARIANTS["c-flip-gold"], note="suggested: deeper light stop",
                                     stops=[(0.0, (10, 16, 48)), (0.55, (20, 72, 110)), (1.0, (6, 128, 132))])
# Round 6 A1b: Eric's pick ("It should be a solid color", "the deeper teal is great"), the shipped icon.
VARIANTS["ideil"] = {k: v for k, v in VARIANTS["c-flip-gold-tuned"].items() if k != "note"}
DEFAULT = "ideil"


def flipped(stops):
    """Reverse a stop list: the colour at position p moves to 1 - p (light and dark ends swap)."""
    return [(1 - p, c) for p, c in reversed(stops)]


def gradient_image(n, stops, angle, box):
    """Return an n x n RGB image of a linear gradient through `stops`.

    The axis is tilted `angle` degrees from vertical (0 = top to bottom, positive
    moves the position-1 end toward the bottom right). The ramp is normalised so
    positions 0 and 1 touch the extreme corners of `box` (x0, y0, x1, y1 in n-px
    units) and is clamped outside it. Colours between neighbouring stops are
    interpolated linearly through a 256-entry lookup table per channel."""
    a = math.radians(angle)
    ux, uy = math.sin(a), math.cos(a)                      # axis direction (down = +y)
    x0, y0, x1, y1 = box
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    half = (x1 - x0) / 2 * abs(ux) + (y1 - y0) / 2 * abs(uy)   # projection of the box corners
    ramp = Image.new("L", (n, n))
    ramp.putdata([max(0, min(255, round(((x - cx) * ux + (y - cy) * uy + half) / (2 * half) * 255)))
                  for y in range(n) for x in range(n)])
    luts = [[], [], []]
    for i in range(256):
        t = i / 255
        for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
            if t <= p1 or p1 == stops[-1][0]:
                u = 0 if p1 == p0 else min(1, max(0, (t - p0) / (p1 - p0)))
                for k in range(3):
                    luts[k].append(round(c0[k] + (c1[k] - c0[k]) * u))
                break
    return Image.merge("RGB", [ramp.point(l) for l in luts])


def shadow_and_tile(stops, angle):
    """Return the 1024 px RGBA canvas with the drop shadow and the gradient tile.

    The shadow is the shipped one (tile shape offset 14 px down, black at alpha 90,
    Gaussian blur 18). The fill maps a linear ramp along the gradient axis (tilted
    `angle` degrees from vertical, normalised so it spans exactly the tile) through
    the colour stops with linear interpolation between neighbours."""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((PAD, PAD + 14, PAD + TILE, PAD + TILE + 14), RADIUS, fill=(0, 0, 0, 90))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
    # Ramp t in 0..255 along the axis. 256 levels over a colour change of at most
    # ~150 units per channel is under one 8-bit step per level, so no banding.
    grad = gradient_image(S, stops, angle, (PAD, PAD, PAD + TILE, PAD + TILE)).convert("RGBA")
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((PAD, PAD, PAD + TILE, PAD + TILE), RADIUS, fill=255)
    img.paste(grad, (0, 0), mask)
    return img


def turnstile_boxes(v):
    """Return the two bars of the turnstile as (x0, y0, x1, y1) in 1024-canvas units.

    The vertical bar runs the full extent at the left; the horizontal bar runs from
    the vertical bar's left edge to the right edge at mid-height (a T joint, as in
    the glyph). The box is centred on the canvas, then moved right by `shift` times
    the gap between the box centre and the area centroid, and up by `lift`."""
    w, e = v["stroke"], v["extent"]
    # centroid x of the union, measured from the box's left edge
    a_v, x_v = w * e, w / 2
    a_h, x_h = (e - w) * w, w + (e - w) / 2
    cx = (a_v * x_v + a_h * x_h) / (a_v + a_h)
    x0 = S / 2 - e / 2 + v["shift"] * (e / 2 - cx)
    y0 = S / 2 - e / 2 - v["lift"]
    ym = y0 + e / 2
    return [(x0, y0, x0 + w, y0 + e), (x0, ym - w / 2, x0 + e, ym + w / 2)]


def turnstile_layer(v, n, hint=True):
    """Render the turnstile alone at n x n px (RGBA, transparent background).

    Its colour is v["ink"] (default INK), or a gradient through v["ink_stops"] laid
    along the background axis and spanning the turnstile's bounding box.

    Drawn at n*SS and box-filtered down so coverage is area-exact. With `hint` and
    n <= 64, each bar's leading edge (left of the vertical bar, top of the
    horizontal bar) is snapped to a whole target pixel while the true width is
    kept, so one edge is crisp and the stroke's extra weight still shows; strokes
    thinner than one target pixel (all variants at 16 px) are widened to exactly 1 px."""
    k = n / S
    bars, vx = [], 0.0
    for i, (x0, y0, x1, y1) in enumerate(turnstile_boxes(v)):
        x0, y0, x1, y1 = x0 * k, y0 * k, x1 * k, y1 * k
        if hint and n <= 64:
            # below ~1 px a stroke turns grey and the ⊢ dissolves (16 px: 0.6-0.7 px),
            # so thin strokes are widened to one full pixel, keeping their centre line
            if i == 0 and x1 - x0 < 1:
                m = (x0 + x1) / 2
                x0, x1 = m - 0.5, m + 0.5
            if i == 1 and y1 - y0 < 1:
                m = (y0 + y1) / 2
                y0, y1 = m - 0.5, m + 0.5
            if i == 1:
                x0 = bars[0][0] - vx                      # start at the (widened) vertical bar
            if i == 0:
                vx = round(x0) - x0                       # snap the vertical bar's left edge
            dy = round(y0) - y0 if i == 1 else 0          # snap the horizontal bar's top edge
            x0, x1, y0, y1 = x0 + vx, x1 + vx, y0 + dy, y1 + dy
            if n <= 32:                                   # whole-pixel bar ends: no grey nubs
                if i == 0:
                    y0, y1 = round(y0), round(y1)
                else:
                    x1 = round(x1)
        bars.append((x0, y0, x1, y1))
    big = Image.new("L", (n * SS, n * SS), 0)
    d = ImageDraw.Draw(big)
    rad = v["soft"] * v["stroke"] * k * SS if v["cap"] == "soft" else 0
    for x0, y0, x1, y1 in bars:
        box = [round(c * SS) for c in (x0, y0, x1, y1)]
        box = (box[0], box[1], box[2] - 1, box[3] - 1)    # PIL boxes are inclusive
        if rad >= 1:
            d.rounded_rectangle(box, rad, fill=255)
        else:
            d.rectangle(box, fill=255)
    if "ink_stops" in v:
        # gradient spans the turnstile's (unhinted) bounding box along the background axis
        (bx0, by0, _, by1), (_, _, bx1, _) = turnstile_boxes(v)
        layer = gradient_image(n, v["ink_stops"], v["angle"], (bx0 * k, by0 * k, bx1 * k, by1 * k)).convert("RGBA")
    else:
        layer = Image.new("RGBA", (n, n), v.get("ink", INK) + (0,))
    layer.putalpha(big.resize((n, n), Image.BOX))
    return layer


_tiles = {}
def render(name, n):
    """Return the icon of variant `name` at n x n px (RGBA); tiles are cached per variant."""
    v = VARIANTS[name]
    if name not in _tiles:
        _tiles[name] = shadow_and_tile(flipped(v["stops"]) if v.get("flip") else v["stops"], v["angle"])
    base = _tiles[name] if n == S else _tiles[name].resize((n, n), Image.LANCZOS)
    out = base.copy()
    out.alpha_composite(turnstile_layer(v, n))
    return out


def write_icns(name, out):
    """Write all ten standard iconset sizes (16..512 @1x/@2x) and pack them with iconutil."""
    with tempfile.TemporaryDirectory() as td:
        iconset = os.path.join(td, "IDEiL.iconset")
        os.mkdir(iconset)
        for n in (16, 32, 128, 256, 512):
            render(name, n).save(os.path.join(iconset, f"icon_{n}x{n}.png"))
            render(name, 2 * n).save(os.path.join(iconset, f"icon_{n}x{n}@2x.png"))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", out], check=True)


def describe(name):
    """Parameter label for a contact-sheet row (one line; round-two variants get a second line)."""
    v = VARIANTS[name]
    pct = round((v["stroke"] / CURRENT_STROKE - 1) * 100)
    st = flipped(v["stops"]) if v.get("flip") else v["stops"]
    stops = " > ".join("%d,%d,%d" % c for _, c in st)
    cap = "square" if v["cap"] == "butt" else "soft %.2f" % v["soft"]
    axis = "vertical" if v["angle"] == 0 else f"{v['angle']} deg"
    head = f"{name.upper()}: stroke {v['stroke']} (+{pct}%), extent {v['extent']}, {cap}, {len(st)} stops {axis}"
    line = f"{head}: {stops}"
    if not (v.get("flip") or "ink" in v or "ink_stops" in v or v.get("note")):
        return line
    if "ink_stops" in v:
        ink = "ink gradient " + " > ".join("%d,%d,%d" % c for _, c in v["ink_stops"])
    else:
        ink = "ink solid %d,%d,%d" % v.get("ink", INK)
    extra = ("bg flipped: " if v.get("flip") else "bg: ") + stops
    if v.get("note"):
        ink += "   [" + v["note"] + "]"
    return head + "\n   " + extra + "\n   " + ink


SHEET1 = ["a", "b", "c"]  # round one also had the round-five icon as its first row (see the module doc)
SHEET2 = ["c", "c-flip-gold", "c-flip-whitegold", "b-flip-gold", "b-flip-whitegold", "a-flip-gold",
          "c-flip-gold-tuned"]


def contact_sheet(dirname, names=SHEET1, fname="contact-sheet.png", pngs=None):
    """Write <dir>/icon-<v>-1024.png for each name in `pngs` (default: all rows) and <dir>/<fname>.

    Sheet: two panels (light and dark desktop), one row per name (round one: A, B, C); columns = 1024 shown at 256, 128, 32 and 16 px at true size, then 32 px
    x4 and 16 px x8 magnified with nearest-neighbour so the pixel grid can be inspected.
    Labels with two lines (round-two variants) get a taller label strip."""
    os.makedirs(dirname, exist_ok=True)
    for nme in (names if pngs is None else pngs):
        render(nme, S).save(os.path.join(dirname, f"icon-{nme}-1024.png"))
    label_font = ImageFont.truetype(FONT, 15)
    head_font = ImageFont.truetype(FONT, 13)
    lines = max(describe(n).count("\n") + 1 for n in names)
    row_h, label_h, margin, gap = 262, 8 + 18 * lines, 24, 28
    cols = [("1024 (at 256)", 256), ("128", 128), ("32", 32), ("16", 16), ("32 x4", 128), ("16 x8", 128)]
    width = margin + sum(w + gap for _, w in cols) + margin
    panel_h = 30 + len(names) * (row_h + label_h)
    sheet = Image.new("RGB", (width, 2 * panel_h), (0, 0, 0))
    for p, (bg, fg) in enumerate([((236, 236, 238), (40, 40, 44)), ((30, 30, 34), (215, 215, 220))]):
        panel = Image.new("RGBA", (width, panel_h), bg + (255,))
        d = ImageDraw.Draw(panel)
        x = margin
        for title, w in cols:
            d.text((x, 8), title, font=head_font, fill=fg)
            x += w + gap
        for r, nme in enumerate(names):
            y = 30 + r * (row_h + label_h)
            d.multiline_text((margin, y), describe(nme), font=label_font, fill=fg, spacing=3)
            y += label_h
            x = margin
            for title, w in cols:
                if title.startswith("1024"):
                    im = render(nme, S).resize((256, 256), Image.LANCZOS)
                elif " x" in title:
                    im = render(nme, int(title.split()[0])).resize((w, w), Image.NEAREST)
                else:
                    im = render(nme, w)
                panel.alpha_composite(im, (x, y + (256 - im.height) // 2))
                x += w + gap
        sheet.paste(panel.convert("RGB"), (0, p * panel_h))
    path = os.path.join(dirname, fname)
    sheet.save(path)
    return path


def main():
    """Parse the command line; the bare `mac-icon.py out.icns` form used by bundle-app.sh still works."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("out", nargs="?", default=os.path.join(os.path.dirname(__file__), "..", "mac", "IDEiL.icns"))
    ap.add_argument("--variant", default=DEFAULT, choices=sorted(VARIANTS))
    ap.add_argument("--logo", metavar="PNG", help="write only the welcome-page mark: the icon at --size px (no .icns)")
    ap.add_argument("--size", type=int, default=256, help="--logo size in px (default 256: 64 pt at 1x and 2x)")
    ap.add_argument("--png", help="also save the 1024 px PNG here")
    ap.add_argument("--sheet", metavar="DIR", help="write the comparison sheet and per-variant PNGs (no .icns)")
    ap.add_argument("--sheet2", metavar="DIR", help="write the round-two sheet (contact-sheet-2.png) and the C PNGs")
    args = ap.parse_args()
    if args.logo:
        render(args.variant, args.size).save(args.logo, optimize=True)
        print(args.logo)
        return
    if args.sheet:
        print(contact_sheet(args.sheet))
        return
    if args.sheet2:
        print(contact_sheet(args.sheet2, SHEET2, "contact-sheet-2.png",
                            pngs=["c-flip-gold", "c-flip-whitegold"]))
        return
    if args.png:
        render(args.variant, S).save(args.png)
    write_icns(args.variant, args.out)
    print(args.out)


if __name__ == "__main__":
    main()
