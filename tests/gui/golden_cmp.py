# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Golden-image comparison for scripts/gui-regress.sh and tests/gui/golden.sh.

    python3 tests/gui/golden_cmp.py <golden.png> <actual.png> <diff.png> [mask ...]
    python3 tests/gui/golden_cmp.py --half <actual.png> <golden.png>   (write a golden: 2x2 average)

Goldens are stored at point resolution (the Retina shot averaged over 2x2 pixels: a quarter of the
size, and less sensitive to text antialiasing); an actual shot twice the golden's size is averaged
the same way.

A mask is `x,y,w,h` in window points (the shots are Retina: 2 pixels per point) or `@name` /
`@prefix*` of a named target whose rectangle the run printed (`--targets FILE`: the `probe
targetrects` line of the run's log, `name x y w h; ...`); `cursor` masks the text cursor (`--cursor
x,y`). Masked pixels are ignored. Two pixels match when every channel is within +-8; the shot passes
when at most 0.5 % of the unmasked pixels differ, in the whole image and in every 64 x 64 point tile
(so a change confined to one small region is not diluted by the rest of the window; a tile needs 20
differing pixels to fail), and the sizes are equal. On failure the diff PNG shows the actual shot
darkened with the differing pixels in magenta and the masks in blue. Prints `golden <name>:
<differing> / <compared> px (<per mille>) PASS|FAIL`; exit 1 on FAIL.

Test tooling, never shipped. Python (zlib, as png_probe.py) because it is PNG decoding and pixel
arithmetic in the standard library, with no build needed.
"""

import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from png_probe import read_png  # noqa: E402

TOL = 8
MAX_FRAC = 0.005
TILE = 64
TILE_MIN = 20


def write_png(path, w, h, rows):
    """rows: list of bytearrays of RGB triples."""
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    def chunk(k, d):
        """One PNG chunk: length, type `k`, data `d` and the CRC of type and data."""
        c = struct.pack(">I", len(d)) + k + d
        return c + struct.pack(">I", zlib.crc32(k + d) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def half(w, h, bpp, rows):
    """2×2 average -> (w/2, h/2, rows of RGB bytearrays)."""
    W, H = w // 2, h // 2
    out = []
    for y in range(H):
        r0, r1 = rows[2 * y], rows[2 * y + 1]
        o = bytearray(W * 3)
        for x in range(W):
            i, j = 2 * x * bpp, (2 * x + 1) * bpp
            for c in range(3):
                o[3 * x + c] = (r0[i + c] + r0[j + c] + r1[i + c] + r1[j + c] + 2) // 4
        out.append(o)
    return W, H, 3, out


def parse_masks(args, targets, cursor):
    """The list of masked rectangles (x, y, w, h in points) for the mask arguments `args`: explicit
    rectangles, `@name` targets from `targets` (a trailing `*` matches a prefix) and `cursor` (a
    small box around the `cursor` point).
    """
    out = []
    for a in args:
        if a == "cursor":
            if cursor:
                x, y = cursor
                out.append((x - 2, y - 2, 6, 22))
        elif a.startswith("@"):
            pat = a[1:]
            hits = [r for n, r in targets.items() if (n.startswith(pat[:-1]) if pat.endswith("*") else n == pat)]
            out += hits
        else:
            x, y, w, h = (int(v) for v in a.split(","))
            out.append((x, y, w, h))
    return out


def load_targets(path):
    """The named target rectangles {name: (x, y, w, h)} from the last `probe targetrects` line of
    the log file `path` (empty when there is none).
    """
    t = {}
    if not path or not os.path.exists(path):
        return t
    for line in open(path, encoding="utf-8"):
        if line.startswith("probe targetrects\t"):
            t = {}
            for item in line.split("\t", 1)[1].strip().split("; "):
                p = item.split()
                if len(p) == 5:
                    t[p[0]] = tuple(int(v) for v in p[1:])
    return t


def main(argv):
    """Command-line entry: with `--half` write a golden, otherwise compare the actual shot with the
    golden under the masks and write the diff image on failure; returns 0 on PASS and 1 on FAIL.
    """
    if argv[:1] == ["--half"]:
        W, H, _, rows = half(*read_png(argv[1]))
        write_png(argv[2], W, H, rows)
        print(f"golden {os.path.basename(argv[2])}: written {W}x{H} ({os.path.getsize(argv[2]) // 1024} KB)")
        return 0
    targets_file, cursor = None, None
    args = []
    i = 0
    while i < len(argv):
        if argv[i] == "--targets":
            targets_file = argv[i + 1]; i += 2; continue
        if argv[i] == "--cursor":
            cursor = tuple(int(v) for v in argv[i + 1].split(",")); i += 2; continue
        args.append(argv[i]); i += 1
    golden, actual, diff = args[:3]
    masks = parse_masks(args[3:], load_targets(targets_file), cursor)
    gw, gh, gb, g = read_png(golden)
    aw, ah, ab, a = read_png(actual)
    if (aw, ah) == (2 * gw, 2 * gh):
        aw, ah, ab, a = half(aw, ah, ab, a)
    name = os.path.basename(golden)
    if (gw, gh) != (aw, ah):
        print(f"golden {name}: size {aw}x{ah} != {gw}x{gh} FAIL")
        return 1
    k = 1  # goldens are at point resolution (masks are in points)
    masked = [bytearray(gw) for _ in range(gh)]
    for (x, y, w, h) in masks:
        for yy in range(max(0, y * k), min(gh, (y + h) * k)):
            row = masked[yy]
            for xx in range(max(0, x * k), min(gw, (x + w) * k)):
                row[xx] = 1
    bad = compared = 0
    tiles = {}
    out = []
    for y in range(gh):
        gr, ar, mr = g[y], a[y], masked[y]
        orow = bytearray(gw * 3)
        for x in range(gw):
            p, q = gr[x * gb:x * gb + 3], ar[x * ab:x * ab + 3]
            if mr[x]:
                orow[3 * x:3 * x + 3] = bytes((q[0] // 4, q[1] // 4, min(255, q[2] // 4 + 120)))
                continue
            compared += 1
            t = tiles.setdefault((x // TILE, y // TILE), [0, 0])
            t[0] += 1
            if abs(p[0] - q[0]) > TOL or abs(p[1] - q[1]) > TOL or abs(p[2] - q[2]) > TOL:
                bad += 1
                t[1] += 1
                orow[3 * x:3 * x + 3] = b"\xff\x00\xff"
            else:
                orow[3 * x:3 * x + 3] = bytes((q[0] // 3, q[1] // 3, q[2] // 3))
        out.append(orow)
    frac = bad / max(compared, 1)
    worst = max(tiles.items(), key=lambda kv: kv[1][1] / max(kv[1][0], 1), default=((0, 0), [1, 0]))
    (tx, ty), (tc, tb) = worst
    tile_frac = tb / max(tc, 1)
    ok = frac <= MAX_FRAC and not (tile_frac > MAX_FRAC and tb >= TILE_MIN)
    if not ok:
        write_png(diff, gw, gh, out)
    print(f"golden {name}: {bad} / {compared} px ({frac * 1000:.1f}‰; worst tile at {tx * TILE},{ty * TILE} pt: "
          f"{tb} / {tc}, {tile_frac * 1000:.1f}‰) {'PASS' if ok else 'FAIL (diff ' + diff + ')'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
