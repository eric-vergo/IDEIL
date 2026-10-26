"""Pixel probes for scripts/gui-regress.sh (F-A).

    python3 tests/gui/png_probe.py count <png> <x> <r> <g> <b>   pixels of that colour in column x
    python3 tests/gui/png_probe.py maxcol <png> <r> <g> <b>      "x count" of the column with most

Prints the result. Reads the 8-bit RGB/RGBA non-interlaced PNGs raylib's ExportImage writes
(no third-party modules: zlib + the five PNG row filters).
"""

import struct
import sys
import zlib


def read_png(path):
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
    return sum(1 for line in rows if tuple(line[x * bpp:x * bpp + 3]) == rgb)


def main():
    mode, path = sys.argv[1], sys.argv[2]
    w, _, bpp, rows = read_png(path)
    if mode == "count":
        x, r, g, b = map(int, sys.argv[3:7])
        print(column_count(rows, bpp, x, (r, g, b)))
    else:
        rgb = tuple(map(int, sys.argv[3:6]))
        best = max(range(w), key=lambda x: column_count(rows, bpp, x, rgb))
        print(best, column_count(rows, bpp, best, rgb))


if __name__ == "__main__":
    main()
