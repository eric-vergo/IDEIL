# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Pixel probes on screenshots, for scripts/gui-regress.sh, scripts/gui-smoke.sh and golden_cmp.py.

    python3 tests/gui/png_probe.py count <png> <x> <r> <g> <b>   pixels of that colour in column x
    python3 tests/gui/png_probe.py maxcol <png> <r> <g> <b> [x0] "x count" of the column with most (from x0)
    python3 tests/gui/png_probe.py ink <png> <cols> <rows> <c0> <r0> <c1> <r1>
        pixels in cells [c0, c1) x [r0, r1) of a <cols> x <rows> grid that differ from the most
        common colour there (text "ink")
    python3 tests/gui/png_probe.py near <png> <cols> <rows> <c0> <r0> <c1> <r1> <r> <g> <b> <tol>
        per mille of the pixels in those cells within <tol> of the colour on each channel (a web
        page composited into a shot is white where the editor is dark)
    python3 tests/gui/png_probe.py inkpt <png> <winW> <x0> <y0> <x1> <y1>
    python3 tests/gui/png_probe.py nearpt <png> <winW> <x0> <y0> <x1> <y1> <r> <g> <b> <tol>
        `ink` / `near` over a rectangle in window points (the window <winW> points wide; the
        composed layout has no uniform cell grid)
    python3 tests/gui/png_probe.py samept <png> <winW> <x0> <y0> <x1> <y1> <sx> <sy> <tol>
        `nearpt` with the colour of the pixel at the point (sx, sy) (a page's own colour next to
        a box that must show the page)

Prints the result. Reads the 8-bit RGB/RGBA non-interlaced PNGs raylib's ExportImage writes (no
third-party modules: zlib and the five PNG row filters). Test tooling, never shipped. Python because
it is PNG decoding and pixel counting in the standard library, with no build needed.
"""

import struct
import sys
import zlib


def read_png(path):
    """Decode the 8-bit RGB or RGBA non-interlaced PNG at `path` into (width, height, bytes per
    pixel, rows), each row a bytearray of unfiltered pixel bytes.
    """
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    pos, idat, w = 8, b"", 0
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and ctype in (2, 6) and interlace == 0, "unsupported PNG"
            bpp = 3 if ctype == 2 else 4
        elif kind == b"IDAT":
            idat += body
        pos += 12 + n
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, bpp, rows


def column_count(rows, bpp, x, rgb):
    """The number of rows whose pixel at column `x` has the colour `rgb` (an (r, g, b) tuple)."""
    return sum(1 for line in rows if tuple(line[x * bpp:x * bpp + 3]) == rgb)


def main():
    """Command-line entry: run the probe named by the first argument on the PNG named by the second
    and print its result (see the module docstring for the modes).
    """
    mode, path = sys.argv[1], sys.argv[2]
    w, _, bpp, rows = read_png(path)
    if mode == "ink":
        cols, nrows, c0, r0, c1, r1 = map(int, sys.argv[3:9])
        cw, chh = w // cols, len(rows) // nrows
        px = [tuple(rows[y][x * bpp:x * bpp + 3]) for y in range(r0 * chh, r1 * chh)
              for x in range(c0 * cw, c1 * cw)]
        counts = {}
        for p in px:
            counts[p] = counts.get(p, 0) + 1
        bg = max(counts, key=counts.get)
        print(len(px) - counts[bg])
    elif mode == "near":
        cols, nrows, c0, r0, c1, r1, r, g, b, tol = map(int, sys.argv[3:13])
        cw, chh = w // cols, len(rows) // nrows
        px = [tuple(rows[y][x * bpp:x * bpp + 3]) for y in range(r0 * chh, r1 * chh)
              for x in range(c0 * cw, c1 * cw)]
        ok = sum(1 for p in px if abs(p[0] - r) <= tol and abs(p[1] - g) <= tol and abs(p[2] - b) <= tol)
        print(ok * 1000 // max(1, len(px)))
    elif mode == "samept":
        win, x0, y0, x1, y1, sx, sy, tol = map(int, sys.argv[3:11])
        k = w / win if win > 0 else 2
        r, g, b = rows[int(sy * k)][int(sx * k) * bpp:int(sx * k) * bpp + 3]
        px = [tuple(rows[y][x * bpp:x * bpp + 3]) for y in range(int(y0 * k), min(len(rows), int(y1 * k)))
              for x in range(int(x0 * k), min(w, int(x1 * k)))]
        ok = sum(1 for p in px if abs(p[0] - r) <= tol and abs(p[1] - g) <= tol and abs(p[2] - b) <= tol)
        print(ok * 1000 // max(1, len(px)), f"rgb({r},{g},{b})")
    elif mode in ("inkpt", "nearpt"):
        win, x0, y0, x1, y1 = map(int, sys.argv[3:8])
        k = w / win if win > 0 else 2  # 0: a Retina shot (2 pixels per point)
        px = [tuple(rows[y][x * bpp:x * bpp + 3]) for y in range(int(y0 * k), min(len(rows), int(y1 * k)))
              for x in range(int(x0 * k), min(w, int(x1 * k)))]
        if mode == "inkpt":
            counts = {}
            for p in px:
                counts[p] = counts.get(p, 0) + 1
            bg = max(counts, key=counts.get)
            print(len(px) - counts[bg])
        else:
            r, g, b, tol = map(int, sys.argv[8:12])
            ok = sum(1 for p in px if abs(p[0] - r) <= tol and abs(p[1] - g) <= tol and abs(p[2] - b) <= tol)
            print(ok * 1000 // max(1, len(px)))
    elif mode == "count":
        x, r, g, b = map(int, sys.argv[3:7])
        print(column_count(rows, bpp, x, (r, g, b)))
    else:
        rgb = tuple(map(int, sys.argv[3:6]))
        x0 = int(sys.argv[6]) if len(sys.argv) > 6 else 0  # round 5 V3: from this pixel column
        best = max(range(x0, w), key=lambda x: column_count(rows, bpp, x, rgb))
        print(best, column_count(rows, bpp, best, rgb))


if __name__ == "__main__":
    main()
