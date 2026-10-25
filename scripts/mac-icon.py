#!/usr/bin/env python3
"""Draw mac/IDEIL.icns: a macOS-shaped tile with a turnstile (⊢) and the name.
Usage: python3 scripts/mac-icon.py [out.icns]   (needs Pillow and iconutil)."""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont, ImageFilter

out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "mac", "IDEIL.icns")
FONT = "/System/Library/Fonts/Menlo.ttc"            # the name
SYM = "/System/Library/Fonts/Apple Symbols.ttf"   # has a real ⊢ (Menlo and SF Mono do not)
S = 1024                       # canvas; macOS icons fill an 824 px rounded square inside it
tile, r, pad = 824, 185, (1024 - 824) // 2

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
# shadow
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 14, pad + tile, pad + tile + 14), r, fill=(0, 0, 0, 90))
img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
# tile: vertical gradient, deep blue to teal
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
top, bot = (24, 36, 74), (16, 110, 128)
for y in range(pad, pad + tile + 1):
    t = (y - pad) / tile
    gd.line([(pad, y), (pad + tile, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)) + (255,))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((pad, pad, pad + tile, pad + tile), r, fill=255)
img.paste(grad, (0, 0), mask)
# glyphs
d = ImageDraw.Draw(img)
big = ImageFont.truetype(SYM, 640)
small = ImageFont.truetype(FONT, 150)
bb = d.textbbox((0, 0), "⊢", font=big)
d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], 150 - bb[1]), "⊢", font=big, fill=(240, 244, 248, 255))
bb = d.textbbox((0, 0), "IDEIL", font=small)
d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], 690 - bb[1]), "IDEIL", font=small, fill=(255, 196, 92, 255))

with tempfile.TemporaryDirectory() as td:
    iconset = os.path.join(td, "IDEIL.iconset")
    os.mkdir(iconset)
    for n in (16, 32, 128, 256, 512):
        img.resize((n, n), Image.LANCZOS).save(os.path.join(iconset, f"icon_{n}x{n}.png"))
        img.resize((2 * n, 2 * n), Image.LANCZOS).save(os.path.join(iconset, f"icon_{n}x{n}@2x.png"))
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", out], check=True)
print(out)
