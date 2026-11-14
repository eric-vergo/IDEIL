#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Compare formulas drawn by LeAnTeX with the same formulas drawn by KaTeX in WebKit.

Two shots of the same editor (tests/gui/math_parity.sh: a stored shot of KaTeX in WebKit and one of
IDEiL's LeAnTeX, the same fixture, window and scale) are cut into the horizontal bands that hold ink right of a given
x (the display formulas, indented past the comment's own text). Each pair of bands is aligned
(the shift that best matches the ink's column and row profiles: the formula's place in its cells
is each renderer's choice) and compared in tiles of 32 × 32 device pixels, each at its best shift
within `--reach` device pixels of the band's (a point at 1x, half a point at 2x: each nested part
of a formula is put on whole device pixels on its own, by WebKit as by IDEiL, so parts may move by
a device pixel each level), pixel by pixel on the ink of either: a pixel matches when a pixel of
the other shot within one device pixel has an ink value within 64 of its own (0 to 255, the
brightest channel above the background). The report per band: the ink pixels, the share that do not match, the mean
absolute difference over the ink; the check fails when a band's unmatched share exceeds the
tolerance, or the two shots have different numbers of bands.

    math_parity.py KATEX.png LEAN.png --x0 PX [--x1 PX] [--y0 PX] [--y1 PX] [--tol 0.03]
                   [--min-gap PX] [--reach PX]

Python with the standard library only (the PNG reader of tests/gui/png_probe.py): a test tool that
reads the app's shots from outside; nothing of it ships.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from png_probe import read_png  # noqa: E402

INK = 40       # an ink value above this is ink when finding bands
MATCH = 64     # values within this match


def ink_map(path):
    """The image as rows of ink values: the brightest channel minus the background's (the most
    common colour of the first row), clamped at 0."""
    w, h, bpp, px = read_png(path)
    bg = max(px[0][0:3])
    rows = []
    for y in range(h):
        r = px[y]
        rows.append([max(0, max(r[i], r[i + 1], r[i + 2]) - bg) for i in range(0, w * bpp, bpp)])
    return w, h, rows


def bands(rows, x0, x1, y0, y1, gap):
    """The `(top, bottom)` row ranges of `[y0, y1)` holding ink in columns `[x0, x1)`, ranges closer
    than `gap` rows joined."""
    out = []
    for y in range(y0, min(y1, len(rows))):
        r = rows[y]
        if any(v > INK for v in r[x0:x1]):
            if out and y - out[-1][1] <= gap:
                out[-1] = (out[-1][0], y + 1)
            else:
                out.append((y, y + 1))
    return out


def ink_box(rows, band, x0, x1):
    """The ink's bounding box in a band: `(left, top, right, bottom)`."""
    xs, ys = [], []
    for y in range(*band):
        for x in range(x0, x1):
            if rows[y][x] > INK:
                xs.append(x)
                ys.append(y)
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1


def profile_shift(pa, pb, reach):
    """The shift `d` in `[-reach, reach]` with `pb[i + d]` closest to `pa[i]` (least sum of absolute
    differences)."""
    best = None
    for d in range(-reach, reach + 1):
        e = sum(abs(pa[i] - (pb[i + d] if 0 <= i + d < len(pb) else 0)) for i in range(len(pa)))
        if best is None or e < best[0]:
            best = (e, d)
    return best[1]


def profiles(rows, box, x0, x1, y0, y1):
    """The ink summed per column of `[x0, x1)` and per row of `[y0, y1)`, inside `box`'s rows and
    columns respectively."""
    cols = [sum(rows[y][x] for y in range(box[1], box[3])) for x in range(x0, x1)]
    rws = [sum(rows[y][x] for x in range(box[0], box[2])) for y in range(y0, y1)]
    return cols, rws


def get(rows, x, y):
    """The ink value at (x, y), 0 outside."""
    if 0 <= y < len(rows) and 0 <= x < len(rows[y]):
        return rows[y][x]
    return 0


def compare(a, b, cols, rows, dx, dy):
    """Unmatched ink pixels, ink pixels and the sum of absolute differences of the columns `cols`
    and rows `rows` of `a` against `b` shifted by (dx, dy), with the one-pixel neighbourhood
    rule."""
    bad = ink = sad = 0
    for y in rows:
        for x in cols:
            va, vb = get(a, x, y), get(b, x + dx, y + dy)
            if va <= MATCH and vb <= MATCH:
                continue
            ink += 1
            sad += abs(va - vb)
            ok_a = any(abs(va - get(b, x + dx + i, y + dy + j)) <= MATCH
                       for i in (-1, 0, 1) for j in (-1, 0, 1))
            ok_b = any(abs(vb - get(a, x + i, y + j)) <= MATCH for i in (-1, 0, 1) for j in (-1, 0, 1))
            if not (ok_a and ok_b):
                bad += 1
    return bad, ink, sad


def main(argv):
    """Compare the shots; print one line per band and a verdict; exit 0 on PASS."""
    ap = argparse.ArgumentParser()
    ap.add_argument("katex")
    ap.add_argument("lean")
    ap.add_argument("--x0", type=int, required=True)
    ap.add_argument("--x1", type=int, default=0)
    ap.add_argument("--y0", type=int, default=0)
    ap.add_argument("--y1", type=int, default=1 << 30)
    ap.add_argument("--tol", type=float, default=0.03)
    ap.add_argument("--min-gap", type=int, default=6)
    ap.add_argument("--reach", type=int, default=1)
    o = ap.parse_args(argv)
    wa, ha, a = ink_map(o.katex)
    wb, hb, b = ink_map(o.lean)
    x1 = o.x1 or min(wa, wb)
    na = bands(a, o.x0, x1, o.y0, o.y1, o.min_gap)
    nb = bands(b, o.x0, x1, o.y0, o.y1, o.min_gap)
    if len(na) != len(nb):
        print(f"math-parity: FAIL ({len(na)} formula bands in the KaTeX shot, {len(nb)} in LeAnTeX's)")
        return 1
    worst = 0.0
    for k, (sa, sb) in enumerate(zip(na, nb)):
        ba, bb = ink_box(a, sa, o.x0, x1), ink_box(b, sb, o.x0, x1)
        cx0, cx1 = min(ba[0], bb[0]), max(ba[2], bb[2])
        cy0, cy1 = min(ba[1], bb[1]), max(ba[3], bb[3])
        ca, ra = profiles(a, ba, cx0, cx1, cy0, cy1)
        cb, rb = profiles(b, bb, cx0, cx1, cy0, cy1)
        dx0, dy0 = profile_shift(ca, cb, 24), profile_shift(ra, rb, 12)
        x0, x1b = min(ba[0], bb[0] - dx0) - 1, max(ba[2], bb[2] - dx0) + 1
        y0b, y1b = min(ba[1], bb[1] - dy0) - 2, max(ba[3], bb[3] - dy0) + 2
        bad = ink = sad = 0
        for t, u in [(t, u) for t in range(x0, x1b, 32) for u in range(y0b, y1b, 32)]:
            cols, rows = range(t, min(t + 32, x1b)), range(u, min(u + 32, y1b))
            best = None
            for ddx in range(-o.reach, o.reach + 1):
                for ddy in range(-o.reach, o.reach + 1):
                    r = compare(a, b, cols, rows, dx0 + ddx, dy0 + ddy)
                    if best is None or (r[0], r[2]) < (best[0], best[2]):
                        best = r
            bad, ink, sad = bad + best[0], ink + best[1], sad + best[2]
        dx, dy = dx0, dy0
        share = bad / max(ink, 1)
        worst = max(worst, share)
        print(f"band {k}: rows {sa[0]}-{sa[1]}, {ink} ink pixels, unmatched {share * 100:.2f} %, "
              f"mean |diff| {sad / max(ink, 1):.1f}, LeAnTeX's moved by ({dx}, {dy})")
    verdict = "PASS" if worst <= o.tol else "FAIL"
    print(f"math-parity: {verdict} ({len(na)} bands, worst unmatched {worst * 100:.2f} %, "
          f"tolerance {o.tol * 100:.1f} %)")
    return 0 if verdict == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
