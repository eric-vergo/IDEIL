"""Round 6 A4 (QA8-308): decode IDEiL's size probe (IDEIL_GUI_LIVE_MARK=1, c/ideil_gui_inject3.m) in
window captures (`screencapture -l <window id> -o`): the canvas size the shown frame was drawn for,
against the capture's own pixel size. A frame drawn for another size (the stretched old frame of a
live resize) decodes to another size or loses its sync cells.
usage: python3 -I tests/gui/a4_probe.py <scale> <png>...   one line per capture, then a summary;
exit 0 iff no capture is stretched (a frame one resize step apart, <= 8 px, is counted apart)."""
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
