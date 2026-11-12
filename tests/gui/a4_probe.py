# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Decoder of IDEiL's window-size probe in window captures, for the live-resize check.

IDEiL draws a probe (IDEIL_GUI_LIVE_MARK=1) that encodes the canvas size a frame was drawn for. In
captures taken with `screencapture -l <window id> -o` this script compares that size with the
capture's own pixel size: a frame drawn for another size (the stretched old frame of a live resize)
decodes to another size or loses its sync cells.

    python3 -I tests/gui/a4_probe.py [--animated] <scale> <png>...   (scale: capture pixels per point)

Prints one line per capture, then a summary; exit 0 iff no capture is stretched (a frame one resize
step apart, at most 8 px, is counted apart). With --animated (the full-screen transition) a frame
shown at one uniform scale of the size it was drawn for (both axes within 1.5 % of each other) is
the system's animation scaling the window, counted apart too, and "one step apart" allows one step
of the transition (6 % of the size; its steps are about 60 points). Run by tests/gui/a4_live_check.sh. Test tooling, never
shipped. Python because it is pixel reading with Pillow and needs no build.
"""
import sys
from PIL import Image
args = sys.argv[1:]; anim = args[:1] == ["--animated"]; args = args[1:] if anim else args
k = float(args[0]); ok = bad = near = scaled = 0
for p in args[1:]:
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
    # (with --animated: one step of the transition, up to 6 % of the size)
    tw, th = (max(8, 0.06 * W), max(8, 0.06 * H)) if anim else (8, 8)
    step = sync and not good and abs(w - W) <= tw and abs(h - H) <= th
    sx, sy = W / w if w else 0, H / h if h else 0
    sc = anim and sync and not good and not step and sx > 0 and abs(sx - sy) <= 0.015 * max(sx, sy)
    ok += good; near += step; scaled += sc; bad += not good and not step and not sc
    verdict = ("OK" if good else "ONE STEP APART" if step else
               f"SCALED BY THE SYSTEM ANIMATION ({sx:.3f})" if sc else "STRETCHED/MISMATCH")
    print(f"{p.split('/')[-1]} capture {W}x{H} drawn-for {w}x{h} sync={int(sync)} {verdict}")
extra = f", {scaled} scaled by the system animation" if anim else ""
lim = "<= 8 px or one transition step" if anim else "<= 8 px"
print(f"summary: {ok} matching, {near} one resize step apart ({lim}){extra}, {bad} stretched, "
      f"of {ok + near + scaled + bad}")
sys.exit(0 if bad == 0 and ok > 0 else 1)
