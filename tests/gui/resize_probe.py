# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Decoder of IDEiL's window-size probe in window captures, for the live-resize check.

IDEiL draws a probe (IDEIL_GUI_LIVE_MARK=1) that encodes the canvas size a frame was drawn for. In
captures taken with `screencapture -l <window id> -o` this script compares that size with the
capture's own pixel size: a frame drawn for another size (the stretched old frame of a live resize)
decodes to another size or loses its sync cells.

    python3 -I tests/gui/resize_probe.py [--animated | --transition] <scale> <png>...
                                     (scale: capture pixels per window point)

Prints one line per capture, then a summary; exit 0 iff no capture is stretched (a frame one resize
step apart, at most 8 px, is counted apart). --animated (AppKit's zoom, which resizes through the
live frames in large steps): "one step apart" allows one such step, 6 % of the size. --transition
(full screen on and off): AppKit's transition shows its own snapshot of the window, scaled, while it
animates, so every capture but the last is counted apart when it does not match ("in the system's
transition"); the last one, after the transition, must match. Run by tests/gui/live_resize_check.sh.
Test tooling, never shipped. Python because it is pixel reading with Pillow and needs no build.
"""
import sys
args = sys.argv[1:]
mode = args[0] if args[:1] in (["--animated"], ["--transition"]) else ""
args = args[1:] if mode else args
from PIL import Image
k = float(args[0]); paths = args[1:]; ok = bad = near = trans = 0
for n, p in enumerate(paths):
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
    tw, th = (max(8, 0.06 * W), max(8, 0.06 * H)) if mode == "--animated" else (8, 8)
    step = sync and not good and abs(w - W) <= tw and abs(h - H) <= th
    tr = mode == "--transition" and not good and not step and n < len(paths) - 1
    ok += good; near += step; trans += tr; bad += not good and not step and not tr
    verdict = ("OK" if good else "ONE STEP APART" if step else
               "IN THE SYSTEM'S TRANSITION" if tr else "STRETCHED/MISMATCH")
    print(f"{p.split('/')[-1]} capture {W}x{H} drawn-for {w}x{h} sync={int(sync)} {verdict}")
lim = "<= 8 px or one zoom step" if mode == "--animated" else "<= 8 px"
extra = f", {trans} in the system's transition" if mode == "--transition" else ""
print(f"summary: {ok} matching, {near} one resize step apart ({lim}){extra}, {bad} stretched, "
      f"of {ok + near + trans + bad}")
sys.exit(0 if bad == 0 and ok > 0 else 1)
