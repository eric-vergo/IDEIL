# The disk image's lettering: the two renders to pick from by eye

The comparison behind `docs/decisions/WP7-DM2-blueprint-art.md` (its "Lettering" section): the mounted disk image's
window as `scripts/dmg-art.py --mock` draws it, with a light and a dark title bar and Finder's labels in the system
font.

| File | Lettering |
|---|---|
| `stroke-window-light.png`, `stroke-window-dark.png` | the script's own single-stroke drafting letters: the committed art (`mac/dmg-background.png`, `@2x`) |
| `dejavu-window-light.png`, `dejavu-window-dark.png` | DejaVu Sans Mono, DejaVu Sans Mono Bold and DejaVu Sans (comparison only; no font is committed) |

Both are drawn by the script on this machine, byte for byte the renders DM2 made:

    python3 -B scripts/dmg-art.py --mock OUT/stroke
    F=/Library/Frameworks/Python.framework/Versions/3.12/lib/python3.12/site-packages/matplotlib/mpl-data/fonts/ttf
    python3 -B scripts/dmg-art.py --mock OUT/dejavu --font $F/DejaVuSansMono.ttf \
        --font-bold $F/DejaVuSansMono-Bold.ttf --font-title $F/DejaVuSans.ttf

The fonts are Matplotlib's copies (Bitstream Vera licence, DejaVu changes in the public domain; the licence text is
`LICENSE_DEJAVU` beside them); nothing was downloaded.

The reference mock-up the decision drew the art from (the drafting sheet at one and two pixels per point, and the
sheet in the mounted window, light and dark) is not in the repository, since QA pictures are not committed
(`.gitignore`, `docs/qa/**/*.png`): it is kept in the overseer's session folder (`keep/dm0/blueprint-background.png`,
`@2x`, `blueprint-window-{light,dark}.png`), and `scripts/dmg-art.py` redraws the sheet from its parameters.
