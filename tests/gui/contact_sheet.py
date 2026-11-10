"""Round 5 V7: a contact sheet of a sweep's shots (tests/gui/v7_sweep.sh): every <out>/<cfg>/s*.png, 6 per row,
each labelled with its surface name, written as a 256-colour PNG (small enough to keep in docs/).
Usage: python3 tests/gui/contact_sheet.py <out> <cfg> <sheet.png> [thumb-width]   (needs Pillow)."""
import os, sys
from PIL import Image, ImageDraw

def main():
    out, cfg, sheet = sys.argv[1], sys.argv[2], sys.argv[3]
    tw = int(sys.argv[4]) if len(sys.argv) > 4 else 360
    d = os.path.join(out, cfg)
    shots = sorted(f for f in os.listdir(d) if f.startswith("s") and f.endswith(".png"))
    if not shots:
        print("contact_sheet: no shots in", d); return 1
    ims = [Image.open(os.path.join(d, f)).convert("RGB") for f in shots]
    th = int(tw * ims[0].height / ims[0].width)
    cols, lab = 6, 18
    rows = (len(ims) + cols - 1) // cols
    W, H = cols * (tw + 8) + 8, rows * (th + lab + 8) + 8
    o = Image.new("RGB", (W, H), (60, 60, 60))
    dr = ImageDraw.Draw(o)
    for k, (f, im) in enumerate(zip(shots, ims)):
        x, y = 8 + (k % cols) * (tw + 8), 8 + (k // cols) * (th + lab + 8)
        o.paste(im.resize((tw, th), Image.LANCZOS), (x, y + lab))
        dr.text((x, y + 3), f[:-4], fill=(230, 230, 230))
    o.quantize(colors=256, method=Image.Quantize.MEDIANCUT).save(sheet, optimize=True)
    print(sheet, os.path.getsize(sheet))
    return 0

if __name__ == "__main__":
    sys.exit(main())
