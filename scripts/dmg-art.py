#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Draw the background of the mounted IDEiL disk-image window (the "Blueprint" design).

A developer and build tool, never shipped in the app. Python because it is image drawing with
Pillow and a few standard-library calls, with no build needed, and because it reads the app icon's
settings from scripts/mac-icon.py, which is Python too.

The art is a drafting sheet in the app icon's colours: the icon's diagonal gradient as the paper, a
fine grid, a double border with zone marks (1 to 4 across, A to C down), crop marks, registration
targets, centre lines, corner brackets and part circles 1 and 2 around the two icon positions, a gold
dimension-style arrow from the app to Applications labelled DRAG TO INSTALL, teal plates where
Finder draws the two labels, a NOTES block at the lower left and a title block at the lower right
(the version and the architecture come in as arguments, so the build draws the art for what it
ships). The window is 640 x 400 points; the art is drawn at one and at two pixels per point.

Contract shared with the disk-image layout writer: icons 128 points, labels 14 points, IDEiL.app
centred at (170, 168) and Applications at (470, 168) in window points (top left origin); the label
plates are 132 x 24 points with their top at y 235.

Colours come from the icon generator: IDEIL_BACKGROUND (the tile gradient, its angle and stops) and
IDEIL_TURNSTILE (the gold gradient) of scripts/mac-icon.py, imported by path with bytecode writing
switched off, so nothing lands in scripts/. The label plates take the luminance at which black and
white text have the same contrast, so either colour Finder picks reads at about 4.6 to 1.

Lettering. The art uses no font file: every letter is a single-stroke drafting letter drawn by this
script (GLYPHS, in the manner of engineering lettering: straight strokes and arcs, round ends),
supersampled four times and box-filtered down, so the result is the same on every machine with the
same Pillow and owes no font licence. `--font`, `--font-bold` and `--font-title` replace the
lettering with TrueType fonts for side-by-side comparison only; the committed art never uses them.

Usage:

    python3 -B scripts/dmg-art.py OUTDIR [--version V] [--arch A]
        write OUTDIR/dmg-background.png (640 x 400) and OUTDIR/dmg-background@2x.png (1280 x 800);
        the version defaults to the one in Ideil/Core/Version.lean, the architecture to arm64
    python3 -B scripts/dmg-art.py --check
        exit 1 unless mac/dmg-background.png and mac/dmg-background@2x.png are byte for byte a fresh
        default render, the plates give black and white labels at least 4.5 to 1, every letter the
        art needs has a glyph, and tiffutil (when present) accepts the pair as one Retina TIFF
    python3 -B scripts/dmg-art.py --mock OUTDIR [--apps-icon ICNS] [--font ...]
        also write window mock-ups (light and dark title bar, Finder's labels in the system font)

Prints the plate colour and the contrast of white and of black label text on it. Needs Pillow.
"""
import argparse, importlib.util, math, os, re, shutil, subprocess, sys, tempfile

sys.dont_write_bytecode = True     # importing mac-icon.py must not write scripts/__pycache__

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def load_icon_module():
    """Import scripts/mac-icon.py by path (its name has a hyphen) without writing bytecode."""
    spec = importlib.util.spec_from_file_location("mac_icon", os.path.join(HERE, "mac-icon.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


MAC_ICON = load_icon_module()

# ---- geometry in points (window content, top-left origin) ----------------------------------
W, H = 640, 400                    # window content size
ICON = 128                         # Finder icon size (icvp iconSize)
TEXT = 14                          # Finder label size (icvp textSize)
APP_C = (170, 168)                 # IDEiL.app centre (Iloc)
APPS_C = (470, 168)                # Applications centre (Iloc)
FRAME_OUT, FRAME_IN = 10, 20       # frame insets: outer line, inner line
GRID_MINOR, GRID_MAJOR = 10, 50
LABEL_TOP = APP_C[1] + ICON // 2 + 3   # where Finder starts the label
PLATE = (132, 24)                  # label plate width, height
TB = (392, 318, W - FRAME_IN, H - FRAME_IN)   # title block box
ARCH = "arm64"                     # what bundle-app.sh ships today
OUT_1X, OUT_2X = "dmg-background.png", "dmg-background@2x.png"


def lerp(a, b, t):
    """Mix colours a and b: t = 0 gives a, t = 1 gives b (rounded per channel)."""
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def at(stops, t):
    """Colour of a stop list [(position, (r, g, b))] at position t, clamped to 0..1."""
    t = max(0.0, min(1.0, t))
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        if t <= p1:
            return lerp(c0, c1, 0 if p1 == p0 else (t - p0) / (p1 - p0))
    return stops[-1][1]


def lum(c):
    """WCAG relative luminance of an sRGB colour."""
    def ch(v):
        """Linearise one 0..255 sRGB channel."""
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(v) for v in c)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    """WCAG contrast ratio of two colours (1 to 21)."""
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def with_lum(c, target):
    """Mix colour c toward white or black until its relative luminance is `target`."""
    lo, hi = 0.0, 1.0
    toward = (255, 255, 255) if lum(c) < target else (0, 0, 0)
    for _ in range(40):
        m = (lo + hi) / 2
        if (lum(lerp(c, toward, m)) < target) == (toward[0] == 255):
            lo = m
        else:
            hi = m
    return lerp(c, toward, (lo + hi) / 2)


# ---- palette, all derived from the icon's settings ------------------------------------------
_BG = MAC_ICON.IDEIL_BACKGROUND
_GOLD = MAC_ICON.IDEIL_TURNSTILE
ANGLE = _BG["angle"]
LIGHT, MID, DARK = _BG["stops"][0][1], at(_BG["stops"], 0.45), _BG["stops"][-1][1]
FIELD_STOPS = [(0.0, lerp(MID, LIGHT, 0.25)), (0.55, lerp(MID, DARK, 0.35)), (1.0, lerp(DARK, MID, 0.15))]
LINE = lerp(LIGHT, (255, 255, 255), 0.70)            # drafting ink: pale teal-white
GOLD_LIGHT, GOLD_DEEP = _GOLD["stops"][0][1], _GOLD["stops"][-1][1]
GOLD_MID = at(_GOLD["stops"], 0.5)                   # lettering in gold
BALANCE = math.sqrt(1.05 * 0.05) - 0.05              # luminance where black and white tie
PLATE_FILL = with_lum(lerp(LIGHT, MID, 0.2), BALANCE)


# ---- single-stroke drafting letters ---------------------------------------------------------
# Units: cap height 10, glyph body 0..6 wide, baseline 0, y up; x-height 7, descender -3.
# A glyph is a list of strokes, a stroke a list of points; a one-point stroke is a dot.

def arc(cx, cy, rx, ry, a0, a1):
    """Points of an elliptical arc from angle a0 to a1 (degrees, counter-clockwise from +x)."""
    n = max(4, int(abs(a1 - a0) / 7.5))
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * k / n)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]


def stadium(x0, x1, y0, y1):
    """A closed rounded outline (O, 0, o): half circles top and bottom joined by straight sides."""
    r = (x1 - x0) / 2
    cx = (x0 + x1) / 2
    return (arc(cx, y1 - r, r, r, 0, 180) + arc(cx, y0 + r, r, r, 180, 360) + [(x1, y1 - r)])


def build_glyphs():
    """Return the stroke glyphs: upper and lower case, digits and the punctuation the art uses."""
    O = stadium(0, 6, 0, 10)
    o = stadium(0, 6, 0, 7)
    g = {
        " ": [],
        "A": [[(0, 0), (3, 10), (6, 0)], [(1.05, 3.5), (4.95, 3.5)]],
        "B": [[(0, 5), (0, 10), (3.5, 10)] + arc(3.5, 7.5, 2.4, 2.5, 90, -90) + [(0, 5)],
              [(3.5, 5)] + arc(3.6, 2.5, 2.4, 2.5, 90, -90) + [(0, 0), (0, 5)]],
        "C": [arc(3, 7, 3, 3, 35, 180) + arc(3, 3, 3, 3, 180, 325)],
        "D": [[(0, 0), (0, 10), (2.6, 10)] + arc(2.6, 6.6, 3.4, 3.4, 90, 0)
              + arc(2.6, 3.4, 3.4, 3.4, 0, -90) + [(0, 0)]],
        "E": [[(6, 10), (0, 10), (0, 0), (6, 0)], [(0, 5), (4.6, 5)]],
        "F": [[(6, 10), (0, 10), (0, 0)], [(0, 5), (4.6, 5)]],
        "G": [arc(3, 7, 3, 3, 35, 180) + arc(3, 3, 3, 3, 180, 360) + [(6, 4.6), (3.4, 4.6)]],
        "H": [[(0, 0), (0, 10)], [(6, 0), (6, 10)], [(0, 5), (6, 5)]],
        "I": [[(1.5, 10), (4.5, 10)], [(3, 10), (3, 0)], [(1.5, 0), (4.5, 0)]],
        "J": [[(6, 10), (6, 3)] + arc(3, 3, 3, 3, 0, -180) + [(0, 4)]],
        "K": [[(0, 0), (0, 10)], [(6, 10), (0, 3.5)], [(2.1, 5.7), (6, 0)]],
        "L": [[(0, 10), (0, 0), (6, 0)]],
        "M": [[(0, 0), (0, 10), (3, 3.6), (6, 10), (6, 0)]],
        "N": [[(0, 0), (0, 10), (6, 0), (6, 10)]],
        "O": [O],
        "P": [[(0, 0), (0, 10), (3.5, 10)] + arc(3.5, 7.4, 2.5, 2.6, 90, -90) + [(0, 4.8)]],
        "Q": [O, [(3.6, 2.6), (6.4, -0.6)]],
        "R": [[(0, 0), (0, 10), (3.5, 10)] + arc(3.5, 7.4, 2.5, 2.6, 90, -90) + [(0, 4.8)],
              [(3.2, 4.8), (6, 0)]],
        "S": [arc(3, 7.5, 2.9, 2.5, 25, 270) + arc(3, 2.5, 3, 2.5, 90, -155)],
        "T": [[(0, 10), (6, 10)], [(3, 10), (3, 0)]],
        "U": [[(0, 10), (0, 3)] + arc(3, 3, 3, 3, 180, 360) + [(6, 10)]],
        "V": [[(0, 10), (3, 0), (6, 10)]],
        "W": [[(0, 10), (1.5, 0), (3, 6.5), (4.5, 0), (6, 10)]],
        "X": [[(0, 10), (6, 0)], [(0, 0), (6, 10)]],
        "Y": [[(0, 10), (3, 5), (6, 10)], [(3, 5), (3, 0)]],
        "Z": [[(0, 10), (6, 10), (0, 0), (6, 0)]],
        "0": [stadium(0.4, 5.6, 0, 10), [(1.6, 2.6), (4.4, 7.4)]],
        "1": [[(1.2, 7.8), (3.4, 10), (3.4, 0)], [(1.2, 0), (5.6, 0)]],
        "2": [arc(3, 7, 3, 3, 160, -38) + [(0, 0), (6, 0)]],
        "3": [arc(3, 7.6, 2.7, 2.4, 155, -90) + arc(3, 2.6, 3, 2.6, 90, -155)],
        "4": [[(4.6, 0), (4.6, 10), (0, 3), (6, 3)]],
        "5": [[(5.6, 10), (0.6, 10), (0.3, 5.4)] + arc(3, 3.2, 3, 3.2, 122, -150)],
        "6": [arc(3, 7, 3, 3, 35, 180) + arc(3, 3, 3, 3, 180, 540)],
        "7": [[(0, 10), (6, 10), (2, 0)]],
        "8": [arc(3, 7.6, 2.6, 2.4, -90, 270), arc(3, 2.6, 3, 2.6, 90, 450)],
        "9": [arc(3, 7, 3, 3, 0, 360) + arc(3, 3, 3, 3, 0, -145)],
        ".": [[(3, 0.15)]],
        ",": [[(3.3, 0.6), (2.4, -1.6)]],
        ":": [[(3, 0.15)], [(3, 6.0)]],
        "-": [[(1.2, 5), (4.8, 5)]],
        "_": [[(0, -1), (6, -1)]],
        "+": [[(3, 2), (3, 8)], [(0, 5), (6, 5)]],
        "/": [[(1, -0.5), (5, 10.5)]],
        "(": [arc(6.6, 5, 3.6, 6.4, 128, 232)],
        ")": [arc(-0.6, 5, 3.6, 6.4, 52, -52)],
        "→": [[(-0.6, 5), (6.6, 5)], [(4.2, 7), (6.6, 5), (4.2, 3)]],
        ">": [[(0.6, 8.4), (5.4, 5), (0.6, 1.6)]],
        "a": [o, [(6, 7), (6, 0)]],
        "b": [o, [(0, 10), (0, 0)]],
        "c": [arc(3, 4, 3, 3, 35, 180) + arc(3, 3, 3, 3, 180, 325)],
        "d": [o, [(6, 10), (6, 0)]],
        "e": [[(0, 3.6), (6, 3.6), (6, 4)] + arc(3, 4, 3, 3, 0, 180) + arc(3, 3, 3, 3, 180, 322)],
        "f": [arc(4.6, 8, 1.9, 2, 40, 180) + [(2.7, 0)], [(0.6, 7), (5.2, 7)]],
        "g": [o, [(6, 7), (6, -1)] + arc(3, -1, 3, 2, 0, -150)],
        "h": [[(0, 10), (0, 0)], [(0, 4)] + arc(3, 4, 3, 3, 180, 0) + [(6, 0)]],
        "i": [[(3, 0), (3, 7)], [(3, 9.6)]],
        "j": [[(4, 7), (4, -1)] + arc(2, -1, 2, 2, 0, -150), [(4, 9.6)]],
        "k": [[(0, 10), (0, 0)], [(5.6, 7), (0, 2.4)], [(2.1, 4.1), (6, 0)]],
        "l": [[(3, 10), (3, 0)]],
        "m": [[(0, 0), (0, 7)], [(0, 5.5)] + arc(1.5, 5.5, 1.5, 1.5, 180, 0) + [(3, 0)],
              [(3, 5.5)] + arc(4.5, 5.5, 1.5, 1.5, 180, 0) + [(6, 0)]],
        "n": [[(0, 0), (0, 7)], [(0, 4)] + arc(3, 4, 3, 3, 180, 0) + [(6, 0)]],
        "o": [o],
        "p": [o, [(0, 7), (0, -3)]],
        "q": [o, [(6, 7), (6, -3)]],
        "r": [[(0, 0), (0, 7)], [(0, 4)] + arc(3.4, 4, 3.4, 3, 180, 48)],
        "s": [arc(3, 5.2, 2.9, 1.8, 25, 270) + arc(3, 1.7, 3, 1.7, 90, -155)],
        "t": [[(2.6, 9.6), (2.6, 1.6)] + arc(4.6, 1.6, 2, 1.6, 180, 290), [(0.6, 7), (5.4, 7)]],
        "u": [[(0, 7), (0, 3)] + arc(3, 3, 3, 3, 180, 360), [(6, 7), (6, 0)]],
        "v": [[(0, 7), (3, 0), (6, 7)]],
        "w": [[(0, 7), (1.5, 0), (3, 4.6), (4.5, 0), (6, 7)]],
        "x": [[(0, 7), (6, 0)], [(0, 0), (6, 7)]],
        "y": [[(0, 7), (3, 0)], [(6, 7), (1.6, -3)]],
        "z": [[(0, 7), (6, 7), (0, 0), (6, 0)]],
    }
    return g


GLYPHS = build_glyphs()
EM_CAP, EM_ADV, EM_ASC = 0.73, 0.602, 0.93   # cap height, advance, ascender per em (a Menlo-like set)
MONO_ADV = 10 * EM_ADV / EM_CAP              # advance in glyph units (about 8.25)
PROP_GAP = 2.6                               # gap between glyphs in proportional setting
WEIGHT = {"regular": 1.2, "bold": 2.0, "title": 1.15}    # stroke width in glyph units
MIN_STROKE = {"regular": 1.0, "bold": 1.3, "title": 1.0}  # and at least this many pixels
SS = 4                                       # supersampling of the lettering


def glyph_extent(ch):
    """Return (min x, max x) of a glyph's strokes in glyph units (0, 6 for an empty glyph)."""
    xs = [x for stroke in GLYPHS[ch] for x, _ in stroke]
    return (min(xs), max(xs)) if xs else (0.0, 6.0)


def missing_glyphs(text):
    """The characters of `text` that have no stroke glyph."""
    return sorted({ch for ch in text if ch not in GLYPHS})


def layout(text, prop):
    """Return [(char, x offset in glyph units)] and the inked width, monospaced or proportional."""
    out, x = [], 0.0
    for i, ch in enumerate(text):
        if prop:
            lo, hi = glyph_extent(ch)
            out.append((ch, x - lo))
            x += (hi - lo) + PROP_GAP
        else:
            out.append((ch, x))
            x += MONO_ADV
    width = x - (PROP_GAP if prop else MONO_ADV - 6.0) if text else 0.0
    return out, width


class Lettering:
    """Draws the art's text onto an RGBA overlay at `s` pixels per point.

    Without fonts every string is set in the stroke glyphs above; with `fonts` (paths for "regular",
    "bold" and "title") it uses those TrueType fonts instead, for comparison renders only."""

    def __init__(self, s, fonts=None):
        """Remember the scale and the optional comparison fonts."""
        self.s, self.fonts = s, fonts

    def text(self, ov, xy, text, size, fill, anchor="la", style="regular", prop=False):
        """Draw `text` at point `xy` with Pillow-style `anchor` (l/m/r then a/t/m/s).

        `size` is the em size in points (cap height 0.73 em); `fill` is an RGBA colour, or
        (stops, angle) for a gradient across the text's box in the icon's angle convention."""
        if self.fonts:
            return self._font_text(ov, xy, text, size, fill, anchor, style)
        bad = missing_glyphs(text)
        if bad:
            raise ValueError(f"no stroke glyph for {bad!r} in {text!r}")
        s = self.s
        u = EM_CAP * size / 10 * s                 # pixels per glyph unit
        # Light hinting: the glyph body (6 units wide, 10 high) spans whole pixels, every glyph and
        # the baseline start on a pixel edge (the advance itself is not rounded), and the stroke
        # centre sits mid-pixel when the stroke is an odd number of pixels wide, so stems and bars
        # land on the pixel grid as a hinted font's do.
        ux, uy = max(1, round(6 * u)) / 6, max(1, round(10 * u)) / 10
        cells, width = layout(text, prop)
        cells = [(ch, round(gx * (ux if prop else u))) for ch, gx in cells]
        width_px = (cells[-1][1] + 6 * ux if not prop else width * ux) if text else 0
        w = max(WEIGHT[style] * u, MIN_STROKE[style])
        c = 0.5 if round(w) % 2 else 0.0
        x = round(xy[0] * s - {"l": 0, "m": width_px / 2, "r": width_px}[anchor[0]])
        base = round(xy[1] * s + {"a": EM_ASC * size * s, "t": 10 * uy, "m": 5 * uy, "s": 0}[anchor[1]])
        pad = math.ceil(w + 4 * u)                 # room for round ends and descenders
        ox, oy = x - pad, base - math.ceil(10 * uy) - pad
        bw, bh = math.ceil(width_px) + 2 * pad + 2, math.ceil(13 * uy) + 2 * pad + 2
        mask = Image.new("L", (bw * SS, bh * SS), 0)
        d = ImageDraw.Draw(mask)
        k = SS
        lw = max(1, round(w * k))
        for ch, gx in cells:
            for stroke in GLYPHS[ch]:
                pts = [((x - ox + gx + px * ux + c) * k, (base - oy - py * uy - c) * k) for px, py in stroke]
                if len(pts) > 1:
                    d.line(pts, fill=255, width=lw, joint="curve")
                for px, py in (pts[0], pts[-1]):
                    r = lw / 2 * (1.25 if len(pts) == 1 else 1.0)
                    d.ellipse([px - r, py - r, px + r, py + r], fill=255)
        mask = mask.reduce(SS)
        self._paint(ov, mask, (ox, oy), fill)

    def _paint(self, ov, mask, origin, fill):
        """Composite a coverage mask onto the overlay in a solid colour or a gradient."""
        if isinstance(fill, tuple) and len(fill) == 2 and isinstance(fill[0], list):
            stops, angle = fill
            bbox = mask.getbbox() or (0, 0, 1, 1)
            n = max(mask.size)
            colour = MAC_ICON.gradient_image(n, stops, angle, bbox).crop((0, 0) + mask.size)
            layer = colour.convert("RGBA")
            layer.putalpha(mask)
        else:
            layer = Image.new("RGBA", mask.size, fill[:3] + (0,))
            layer.putalpha(mask.point(lambda v, a=fill[3]: v * a // 255))
        ov.alpha_composite(layer, dest=origin)

    def _font_text(self, ov, xy, text, size, fill, anchor, style):
        """Comparison renders: the same text set in a TrueType font."""
        s = self.s
        f = ImageFont.truetype(self.fonts[style], round(size * s))
        mask = Image.new("L", ov.size, 0)
        ImageDraw.Draw(mask).text((xy[0] * s, xy[1] * s), text, font=f, fill=255, anchor=anchor)
        bbox = mask.getbbox()
        if not bbox:
            return
        self._paint(ov, mask.crop(bbox), bbox[:2], fill)


def field(w, h):
    """The paper: the icon's gradient (FIELD_STOPS at the icon's angle) over a w x h image."""
    n = max(w, h)
    return MAC_ICON.gradient_image(n, FIELD_STOPS, ANGLE, (0, 0, w, h)).crop((0, 0, w, h))


def background(s, version, arch=ARCH, fonts=None):
    """Return the art at `s` pixels per point (W*s x H*s, RGB)."""
    img = field(W * s, H * s).convert("RGBA")
    ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    lt = Lettering(s, fonts)

    def P(v):
        """Points to pixels."""
        return round(v * s)

    def ink(a):
        """The drafting ink at alpha a."""
        return LINE + (a,)

    hair = max(1, s // 2) if s > 1 else 1

    # grid inside the inner frame
    x0, y0, x1, y1 = FRAME_IN, FRAME_IN, W - FRAME_IN, H - FRAME_IN
    for x in range(x0, x1 + 1, GRID_MINOR):
        d.line([(P(x), P(y0)), (P(x), P(y1))], fill=ink(46 if (x - x0) % GRID_MAJOR == 0 else 18), width=hair)
    for y in range(y0, y1 + 1, GRID_MINOR):
        d.line([(P(x0), P(y)), (P(x1), P(y))], fill=ink(46 if (y - y0) % GRID_MAJOR == 0 else 18), width=hair)

    # double frame
    d.rectangle([P(FRAME_OUT), P(FRAME_OUT), P(W - FRAME_OUT), P(H - FRAME_OUT)], outline=ink(150), width=hair)
    d.rectangle([P(FRAME_IN), P(FRAME_IN), P(W - FRAME_IN), P(H - FRAME_IN)], outline=ink(210), width=P(1.5))

    # zones: 1-4 across, A-C down, in the band between the frame lines
    band = (FRAME_OUT + FRAME_IN) / 2
    cols, rows = 4, 3
    zones = []
    for i in range(cols):
        cx = FRAME_IN + (W - 2 * FRAME_IN) * (i + 0.5) / cols
        zones += [((cx, band), str(i + 1)), ((cx, H - band), str(i + 1))]
        if i:
            bx = FRAME_IN + (W - 2 * FRAME_IN) * i / cols
            for ya, yb in ((FRAME_OUT, FRAME_IN), (H - FRAME_IN, H - FRAME_OUT)):
                d.line([(P(bx), P(ya)), (P(bx), P(yb))], fill=ink(150), width=hair)
    for j in range(rows):
        cy = FRAME_IN + (H - 2 * FRAME_IN) * (j + 0.5) / rows
        zones += [((band, cy), "ABC"[j]), ((W - band, cy), "ABC"[j])]
        if j:
            by = FRAME_IN + (H - 2 * FRAME_IN) * j / rows
            for xa, xb in ((FRAME_OUT, FRAME_IN), (W - FRAME_IN, W - FRAME_OUT)):
                d.line([(P(xa), P(by)), (P(xb), P(by))], fill=ink(150), width=hair)

    # crop marks at the four outer corners
    for cx, sx in ((FRAME_OUT, -1), (W - FRAME_OUT, 1)):
        for cy, sy in ((FRAME_OUT, -1), (H - FRAME_OUT, 1)):
            d.line([(P(cx + sx * 2), P(cy)), (P(cx + sx * 9), P(cy))], fill=ink(200), width=hair)
            d.line([(P(cx), P(cy + sy * 2)), (P(cx), P(cy + sy * 9))], fill=ink(200), width=hair)

    # registration targets on the icons' centre line, inside the left and right frame
    def target(cx, cy, r):
        """A circle with a cross and two filled quadrants."""
        box = [P(cx - r), P(cy - r), P(cx + r), P(cy + r)]
        d.ellipse(box, outline=ink(210), width=hair)
        d.line([(P(cx - r - 3), P(cy)), (P(cx + r + 3), P(cy))], fill=ink(210), width=hair)
        d.line([(P(cx), P(cy - r - 3)), (P(cx), P(cy + r + 3))], fill=ink(210), width=hair)
        d.pieslice(box, 0, 90, fill=ink(210))
        d.pieslice(box, 180, 270, fill=ink(210))
    target(FRAME_IN + 14, APP_C[1], 4)
    target(W - FRAME_IN - 14, APPS_C[1], 4)

    # centre lines (long dash, short dash) through each part; vertical ones stop above the label
    def dashdot(p, q, a=120):
        """A chain line from p to q (12 on, 3 off, 2 on, 3 off)."""
        (xa, ya), (xb, yb) = p, q
        L = math.hypot(xb - xa, yb - ya)
        ux, uy = (xb - xa) / L, (yb - ya) / L
        t, pat, i = 0.0, [(12, True), (3, False), (2, True), (3, False)], 0
        while t < L:
            n, on = pat[i % 4]
            e = min(L, t + n)
            if on:
                d.line([(P(xa + ux * t), P(ya + uy * t)), (P(xa + ux * e), P(ya + uy * e))], fill=ink(a), width=hair)
            t, i = e, i + 1
    r = ICON / 2
    for cx, cy in (APP_C, APPS_C):
        dashdot((cx - r - 12, cy), (cx + r + 12, cy))
        dashdot((cx, cy - r - 14), (cx, cy + r + 2))
        for sx in (-1, 1):                      # corner brackets of the part's envelope
            for sy in (-1, 1):
                X, Y = cx + sx * (r + 4), cy + sy * (r + 4)
                d.line([(P(X), P(Y)), (P(X - sx * 8), P(Y))], fill=ink(170), width=hair)
                d.line([(P(X), P(Y)), (P(X), P(Y - sy * 8))], fill=ink(170), width=hair)

    # part circles with leaders to the envelope's upper-left corner
    balloons = []
    for n, (cx, cy) in enumerate((APP_C, APPS_C), 1):
        bx, by = cx - r - 20, cy - r - 22
        d.line([(P(bx + 5), P(by + 5)), (P(cx - r - 4), P(cy - r - 4))], fill=ink(170), width=hair)
        d.ellipse([P(bx - 8), P(by - 8), P(bx + 8), P(by + 8)], outline=ink(220), width=P(1))
        balloons.append(((bx, by), str(n)))

    # dimension-style arrow between the parts, in the turnstile's gold (deep at the app, light at
    # Applications)
    ax0, ax1, ay = APP_C[0] + r + 22, APPS_C[0] - r - 22, APP_C[1]
    steps = max(1, P(ax1 - ax0))
    for k in range(steps):
        xa = ax0 + (ax1 - 10 - ax0) * k / steps
        xb = ax0 + (ax1 - 10 - ax0) * (k + 1) / steps
        d.line([(P(xa), P(ay)), (P(xb), P(ay))], fill=lerp(GOLD_DEEP, GOLD_LIGHT, k / steps) + (255,), width=P(2))
    d.polygon([(P(ax1), P(ay)), (P(ax1 - 14), P(ay - 5)), (P(ax1 - 14), P(ay + 5))], fill=GOLD_LIGHT + (255,))
    for xx, gcol in ((ax0, GOLD_DEEP), (ax1, GOLD_LIGHT)):   # extension ticks, as on a dimension
        d.line([(P(xx), P(ay - 12)), (P(xx), P(ay + 12))], fill=gcol + (230,), width=P(1))
    d.ellipse([P(ax0 - 3), P(ay - 3), P(ax0 + 3), P(ay + 3)], outline=GOLD_DEEP + (255,), width=P(1))

    # label plates (mid-tone: black and white label text both read at about 4.6:1)
    pw, ph = PLATE
    for cx, _ in (APP_C, APPS_C):
        d.rounded_rectangle([P(cx - pw / 2), P(LABEL_TOP), P(cx + pw / 2), P(LABEL_TOP + ph)],
                            radius=P(4), fill=PLATE_FILL + (255,), outline=ink(120), width=hair)

    # title block box
    tx0, ty0, tx1, ty1 = TB
    d.rectangle([P(tx0), P(ty0), P(tx1), P(ty1)], fill=DARK + (150,), outline=ink(220), width=P(1))
    split = ty0 + 34
    d.line([(P(tx0), P(split)), (P(tx1), P(split))], fill=ink(200), width=hair)
    cells = [("DRAWING", "INSTALL"), ("VERSION", version), ("ARCH", arch), ("SHEET", "1 / 1")]
    widths = [66, 66, 52, (tx1 - tx0) - 184]
    x = tx0
    for cw in widths[:-1]:
        x += cw
        d.line([(P(x), P(split)), (P(x), P(ty1))], fill=ink(200), width=hair)

    # lettering, last, so it lies over every line
    for (zx, zy), t in zones:
        lt.text(ov, (zx, zy), t, 6.5, ink(170), "mm")
    for (bx, by), t in balloons:
        lt.text(ov, (bx, by), t, 9, ink(240), "mm", "bold")
    mx = (ax0 + ax1) / 2
    lt.text(ov, (mx, ay - 11), "DRAG TO INSTALL", 10, GOLD_MID + (255,), "ms", "bold")
    lt.text(ov, (mx, ay + 10), "(1) → (2)", 8.5, ink(200), "mt")
    nx, ny = FRAME_IN + 10, TB[1] + 8
    lt.text(ov, (nx, ny), "NOTES", 7.5, ink(220), "la", "bold")
    for i, t in enumerate(NOTES):
        lt.text(ov, (nx, ny + 13 + i * 11), t, 7.5, ink(190), "la")
    lt.text(ov, (tx0 + 5, ty0 + 4), "TITLE", 6, ink(170), "la")
    lt.text(ov, (tx0 + 40, ty0 + 26), "IDEiL", 19, (_GOLD["stops"], _GOLD["angle"]), "ls", "title", prop=True)
    lt.text(ov, (tx1 - 7, ty0 + 26), "A LEAN 4 IDE", 8.5, ink(230), "rs")
    x = tx0
    for (k, v), cw in zip(cells, widths):
        lt.text(ov, (x + 5, split + 4), k, 6, ink(170), "la")
        lt.text(ov, (x + 5, ty1 - 7), v, 9, ink(240), "ls", "bold")
        x += cw
    return Image.alpha_composite(img, ov).convert("RGB")


NOTES = ["1. DRAG PART (1) ONTO PART (2).",
         "2. EJECT THE DISK WHEN DONE.",
         "3. OPEN IDEiL FROM APPLICATIONS."]
FIXED_TEXT = ["1234", "ABC", "DRAG TO INSTALL", "(1) → (2)", "NOTES", *NOTES, "TITLE", "IDEiL",
              "A LEAN 4 IDE", "DRAWING", "INSTALL", "VERSION", "ARCH", "SHEET", "1 / 1"]


def default_version():
    """The version in Ideil/Core/Version.lean (`def version : String := "..."`)."""
    with open(os.path.join(ROOT, "Ideil", "Core", "Version.lean"), encoding="utf-8") as f:
        m = re.search(r'^def version : String := "([^"]*)"', f.read(), re.M)
    if not m:
        raise SystemExit("dmg-art: no version in Ideil/Core/Version.lean")
    return m.group(1)


def write_pair(outdir, version, arch, fonts=None):
    """Write the 1x and 2x PNGs into `outdir` (72 and 144 dpi, so tiffutil pairs them); return both images."""
    b1, b2 = background(1, version, arch, fonts), background(2, version, arch, fonts)
    b1.save(os.path.join(outdir, OUT_1X), dpi=(72, 72))
    b2.save(os.path.join(outdir, OUT_2X), dpi=(144, 144))
    return b1, b2


def plate_report():
    """Return (white contrast, black contrast, printable line) for the label plate colour."""
    cw, cb = contrast((255, 255, 255), PLATE_FILL), contrast((0, 0, 0), PLATE_FILL)
    return cw, cb, f"plate {PLATE_FILL}: white label {cw:.2f}:1, black label {cb:.2f}:1"


def plates_at_rows(b1):
    """True when the 1x art shows the plate colour at the middle of both label rows."""
    y = LABEL_TOP + PLATE[1] // 2
    return all(b1.getpixel((cx, y)) == PLATE_FILL for cx in (APP_C[0], APPS_C[0]))


def check():
    """Return a list of problems: drift of the committed PNGs, contrast, glyph coverage, tiffutil."""
    problems = []
    mac = os.path.join(ROOT, "mac")
    for t in FIXED_TEXT + [default_version(), ARCH]:
        if missing_glyphs(t):
            problems.append(f"no stroke glyph for {missing_glyphs(t)} in {t!r}")
    cw, cb, line = plate_report()
    print("dmg-art: " + line)
    if min(cw, cb) < 4.5:
        problems.append(f"label contrast below 4.5:1 ({line})")
    with tempfile.TemporaryDirectory(prefix="dmg-art-") as td:
        b1, _ = write_pair(td, default_version(), ARCH)
        if not plates_at_rows(b1):
            problems.append("the label plates are not at the label rows")
        for name in (OUT_1X, OUT_2X):
            fresh, tracked = os.path.join(td, name), os.path.join(mac, name)
            if not os.path.exists(tracked):
                problems.append(f"mac/{name} is missing")
                continue
            with open(fresh, "rb") as a, open(tracked, "rb") as b:
                if a.read() != b.read():
                    with Image.open(fresh) as fa, Image.open(tracked) as fb:
                        same = fa.size == fb.size and fa.convert("RGB").tobytes() == fb.convert("RGB").tobytes()
                    problems.append(f"mac/{name} differs from a fresh render"
                                    + (" (same pixels, different PNG encoding)" if same else ""))
        if shutil.which("tiffutil"):
            tiff = os.path.join(td, "background.tiff")
            r = subprocess.run(["tiffutil", "-cathidpicheck", os.path.join(td, OUT_1X), os.path.join(td, OUT_2X),
                                "-out", tiff], capture_output=True, text=True)
            info = subprocess.run(["tiffutil", "-info", tiff], capture_output=True, text=True) if r.returncode == 0 else r
            reps = len(re.findall(r"^Directory at", info.stdout, re.M))
            if r.returncode != 0 or reps != 2:
                problems.append(f"tiffutil does not make a two-image Retina TIFF (exit {r.returncode}, {reps} images)")
    try:
        Lettering(1).text(Image.new("RGBA", (8, 8)), (0, 0), "☃", 9, (0, 0, 0, 255))
        problems.append("a character without a glyph was drawn silently")
    except ValueError:
        pass
    return problems


# ---- window mock-ups (evidence only: Finder's chrome and labels imitated with the system font) ----
SYSTEM_SANS = "/System/Library/Fonts/SFNS.ttf"
APPS_ICNS = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns"
ALIAS_ICNS = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/AliasBadgeIcon.icns"


def icns_image(path, px):
    """The largest image of an .icns file, scaled to px x px (RGBA)."""
    with Image.open(path) as im:
        im.size = max(im.info.get("sizes", [im.size]))   # pick the largest representation
        return im.convert("RGBA").resize((px, px), Image.LANCZOS)


def window(bg2x, appearance, apps_icns=APPS_ICNS):
    """A mock-up of the mounted window at 2 px per point: title bar, the art, both icons and labels."""
    s, title = 2, 28
    dark = appearance == "dark"
    win = Image.new("RGB", (W * s, (H + title) * s), (54, 54, 56) if dark else (236, 236, 238))
    win.paste(bg2x, (0, title * s))
    d = ImageDraw.Draw(win)
    d.line([(0, title * s - 1), (W * s, title * s - 1)], fill=(30, 30, 30) if dark else (200, 200, 200), width=1)
    for i, c in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]):
        x = (20 + i * 20) * s
        d.ellipse([x - 6 * s, title * s / 2 - 6 * s, x + 6 * s, title * s / 2 + 6 * s], fill=c)
    tcol = (225, 225, 225) if dark else (60, 60, 60)
    d.text((W * s / 2 + 9 * s, title * s / 2), "IDEiL", font=ImageFont.truetype(SYSTEM_SANS, 13 * s),
           fill=tcol, anchor="mm")
    gx, gy = W * s / 2 - 26 * s, title * s / 2
    d.rounded_rectangle([gx - 6 * s, gy - 7 * s, gx + 6 * s, gy + 7 * s], radius=2 * s, fill=(180, 180, 184),
                        outline=tcol)
    app = MAC_ICON.render("ideil", 1024).resize((ICON * s, ICON * s), Image.LANCZOS)
    apps = icns_image(apps_icns, ICON * s)
    if os.path.exists(ALIAS_ICNS):
        apps.alpha_composite(icns_image(ALIAS_ICNS, ICON * s))
    lf = ImageFont.truetype(SYSTEM_SANS, TEXT * s)
    for ic, (cx, cy), label in ((app, APP_C, "IDEiL"), (apps, APPS_C, "Applications")):
        win.paste(ic, ((cx - ICON // 2) * s, (cy - ICON // 2 + title) * s), ic)
        d.text((cx * s, (LABEL_TOP + PLATE[1] / 2 + title) * s), label, font=lf,
               fill=(255, 255, 255) if dark else (0, 0, 0), anchor="mm")
    d.rectangle([0, 0, win.size[0] - 1, win.size[1] - 1], outline=(20, 20, 20) if dark else (170, 170, 170))
    return win


def main():
    """Parse the command line: write the pair, run the check, or also write mock-ups."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("outdir", nargs="?", help="where to write dmg-background.png and dmg-background@2x.png")
    ap.add_argument("--version", help="the version in the title block (default: Ideil/Core/Version.lean)")
    ap.add_argument("--arch", default=ARCH, help=f"the architecture in the title block (default {ARCH})")
    ap.add_argument("--check", action="store_true", help="exit 1 unless the committed art is current (see above)")
    ap.add_argument("--mock", action="store_true", help="also write window-light.png and window-dark.png")
    ap.add_argument("--apps-icon", default=APPS_ICNS, help="--mock: the Applications folder icon (.icns)")
    ap.add_argument("--font", help="comparison only: a TrueType font for the lettering instead of strokes")
    ap.add_argument("--font-bold", help="comparison only: the bold font (default --font)")
    ap.add_argument("--font-title", help="comparison only: the title font (default --font)")
    a = ap.parse_args()
    if a.check:
        problems = check()
        for p in problems:
            print(f"dmg-art: {p}")
        print("dmg-art: " + ("FAIL (regenerate: python3 -B scripts/dmg-art.py mac)" if problems else "PASS"))
        raise SystemExit(1 if problems else 0)
    if not a.outdir:
        ap.error("an output folder is needed (or --check)")
    fonts = None
    if a.font:
        fonts = {"regular": a.font, "bold": a.font_bold or a.font, "title": a.font_title or a.font}
    version = a.version or default_version()
    for t in (version, a.arch):
        if not fonts and missing_glyphs(t):
            raise SystemExit(f"dmg-art: no stroke glyph for {missing_glyphs(t)} in {t!r}")
    _, b2 = write_pair(a.outdir, version, a.arch, fonts)
    if a.mock:
        for look in ("light", "dark"):
            window(b2, look, a.apps_icon).save(os.path.join(a.outdir, f"window-{look}.png"))
    print(plate_report()[2])


if __name__ == "__main__":
    main()
