# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Decoder of IDEiL's window-size probe in window captures, for the live-resize check.

IDEiL draws a probe (IDEIL_GUI_LIVE_MARK=1) that encodes the canvas size a frame was drawn for. In
captures taken with `screencapture -l <window id> -o` this script compares that size with the
capture's own pixel size: a frame drawn for another size (the stretched old frame of a live resize)
decodes to another size or loses its sync cells.

    python3 -I tests/gui/a4_probe.py <scale> <png>...   (scale: capture pixels per window point)

Prints one line per capture, then a summary; exit 0 iff no capture is stretched (a frame one resize
step apart, at most 8 px, is counted apart). Run by tests/gui/a4_live_check.sh. Test tooling, never
shipped. Python because it is pixel reading with Pillow and needs no build.
"""
import sys
from PIL import Image
k = float(sys.argv[1]); ok = bad = near = 0
for p in sys.argv[2:]:
    im = Image.open(p).convert("RGB"); W, H = im.size
    hpt = H / k; y = int((hpt - 6) * k)
    bits = []
    for i in range(31):
        x = int((16 + 2 * i + 1) * k)
        r, g, b = im.getpixel((x, y)); bits.append(1 if (r + g + b) > 384 else 0)
    sync = bits[0] == 1 and bits[1] == 0 and bits[30] == 1
    w = int("".join(map(str, bits[2:16])), 2); h = int("".join(map(str, bits[16:30])), 2)
    good = sync and w == W and h == H
    # the window server showed the frame one resize step before / after its window size (a few
    # pixels; the frame is right, its swap and the window's new size reached the screen apart)
    step = sync and not good and abs(w - W) <= 8 and abs(h - H) <= 8
    ok += good; near += step; bad += not good and not step
    verdict = "OK" if good else "ONE STEP APART" if step else "STRETCHED/MISMATCH"
    print(f"{p.split('/')[-1]} capture {W}x{H} drawn-for {w}x{h} sync={int(sync)} {verdict}")
print(f"summary: {ok} matching, {near} one resize step apart (<= 8 px), {bad} stretched, of {ok + near + bad}")
sys.exit(0 if bad == 0 and ok > 0 else 1)
