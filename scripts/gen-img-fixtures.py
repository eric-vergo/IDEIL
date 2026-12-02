#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Writer of the image test fixtures tests/fixtures/img/{a.png,a.gif,a.bmp,a.jpg,b.jpg,a.svg,
over-pixel-cap.png}.

    python3 scripts/gen-img-fixtures.py [out-dir]

Standard library only. Every image is 2 x 3 pixels (width 2, height 3). a.png, a.gif and a.bmp carry
six colours (red green / blue white / black yellow); the JPEGs are a minimal baseline JPEG (one grey
8x8 block, DC only); b.jpg has a 4 KB APP1 (Exif) segment before the SOF, which Image.probe? has to
walk over. over-pixel-cap.png is a valid 1-bit grey PNG of 8193 x 8193 pixels (8 KB), one more row and
column than the decoders' cap of 2^26 pixels (IDEIL_R_MAX_PIXELS in c/ideil_r.h) allows: both decoders
must refuse it (LeanTests/NativeView.lean). The bytes are committed (LeanTests/ImageViewer.lean reads them); rerun only to change them. A
developer tool, never shipped in the app. Python because the encoders are a few lines of struct and
zlib byte packing in the standard library, with no build step.
"""
import os
import struct
import sys
import zlib

PIX = [[(255, 0, 0), (0, 160, 0)], [(0, 0, 255), (255, 255, 255)], [(0, 0, 0), (255, 220, 0)]]
W, H = 2, 3


def png():
    """The bytes of the 2 x 3 PNG (8-bit RGB, one deflated IDAT chunk)."""
    def chunk(t, d):
        """One PNG chunk: length, type `t`, data `d` and the CRC of type and data."""
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + bytes(c for px in row for c in px) for row in PIX)
    ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b""))


def png_over_cap():
    """The bytes of an all-black 1-bit grey PNG of 8193 x 8193 pixels: more than 2^26."""
    def chunk(t, d):
        """One PNG chunk: length, type `t`, data `d` and the CRC of type and data."""
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    n = 8193
    raw = (b"\x00" + b"\x00" * ((n + 7) // 8)) * n
    ihdr = struct.pack(">IIBBBBB", n, n, 1, 0, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b""))


def gif():
    """The bytes of the 2 x 3 GIF89a (8-colour global palette, LZW with a clear code before every
    pixel).
    """
    colours = [c for row in PIX for c in row] + [(0, 0, 0)] * 2  # 8-entry palette
    # LZW, minimum code size 3 (clear 8, end 9, 4-bit codes); a clear before every pixel keeps
    # the code size at 4 bits
    codes = []
    for i in range(6):
        codes += [8, i]
    codes.append(9)
    bits, n, out = 0, 0, bytearray()
    for c in codes:
        bits |= c << n
        n += 4
        while n >= 8:
            out.append(bits & 0xFF)
            bits >>= 8
            n -= 8
    if n:
        out.append(bits & 0xFF)
    data = bytes([len(out)]) + bytes(out) + b"\x00"
    head = b"GIF89a" + struct.pack("<HHBBB", W, H, 0xF2, 0, 0)  # global table of 8 colours
    pal = b"".join(bytes(c) for c in colours)
    desc = b"," + struct.pack("<HHHHB", 0, 0, W, H, 0)
    return head + pal + desc + b"\x03" + data + b";"


def bmp():
    """The bytes of the 2 x 3 24-bit BMP (bottom-up rows, each padded to four bytes)."""
    rows = []
    for row in reversed(PIX):  # bottom-up
        r = b"".join(bytes((b, g, r_)) for (r_, g, b) in row)
        rows.append(r + b"\x00" * ((4 - len(r) % 4) % 4))
    pixels = b"".join(rows)
    dib = struct.pack("<IiiHHIIiiII", 40, W, H, 1, 24, 0, len(pixels), 2835, 2835, 0, 0)
    head = b"BM" + struct.pack("<IHHI", 14 + len(dib) + len(pixels), 0, 0, 14 + len(dib))
    return head + dib + pixels


def jpeg(app1=0):
    """The bytes of the minimal baseline JPEG, with an Exif APP1 segment of `app1` bytes before the
    frame header when `app1` is non-zero.
    """
    def seg(m, d):
        """One JPEG segment with marker byte `m` and payload `d` (the length field includes itself).
        """
        return b"\xff" + bytes([m]) + struct.pack(">H", len(d) + 2) + d
    out = b"\xff\xd8"
    out += seg(0xE0, b"JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00")
    if app1:
        out += seg(0xE1, b"Exif\x00\x00" + b"\x00" * (app1 - 6))
    out += seg(0xDB, b"\x00" + b"\x01" * 64)  # quantisation table 0, all ones
    out += seg(0xC0, b"\x08" + struct.pack(">HH", H, W) + b"\x01" + b"\x01\x11\x00")  # SOF0, 1 component
    # Huffman tables with one 1-bit code each: DC symbol 0 (difference 0), AC symbol 0 (EOB)
    one = bytes([1] + [0] * 15)
    out += seg(0xC4, b"\x00" + one + b"\x00")
    out += seg(0xC4, b"\x10" + one + b"\x00")
    out += seg(0xDA, b"\x01\x01\x00\x00\x3f\x00")  # SOS
    out += b"\x3f"  # DC '0', EOB '0', padded with ones
    return out + b"\xff\xd9"


SVG = ('<svg xmlns="http://www.w3.org/2000/svg" width="2" height="3">'
       '<rect width="2" height="3" fill="red"/></svg>\n')


def main():
    """Write all seven fixtures into the directory given as the first argument (default
    tests/fixtures/img) and print each path and size.
    """
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "tests", "fixtures", "img")
    os.makedirs(out, exist_ok=True)
    files = {"a.png": png(), "a.gif": gif(), "a.bmp": bmp(), "a.jpg": jpeg(), "b.jpg": jpeg(4096),
             "a.svg": SVG.encode(), "over-pixel-cap.png": png_over_cap()}
    for name, data in files.items():
        with open(os.path.join(out, name), "wb") as f:
            f.write(data)
        print("%s %d bytes" % (os.path.join(out, name), len(data)))


if __name__ == "__main__":
    main()
