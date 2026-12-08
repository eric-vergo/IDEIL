# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Measure resize flicker in a recording of a real window drag (tests/gui/flicker_run.sh, wincap).

    python3 -I tests/gui/flicker_measure.py <rec>... [--sheet] [--json] [--mixed-displays]
    python3 -I tests/gui/flicker_measure.py --aggregate <rec>... [--json] [--mixed-displays]
    python3 -I tests/gui/flicker_measure.py --self-test

<rec> is a folder written by tests/tools/wincap (f00001.png ..., frames.json; display mode, what the
screen shows: every pixel that is not one of the app's windows is pure magenta; window mode, the
window's own surface: the rest is transparent), optionally with trace.txt (the app's
frame-trace lines, IDEIL_GUI_TRACE=1: the layout it drew for each window size) and drag.txt. For each
frame the window's rectangle is found in the image and everything is measured relative to its
top-left corner, in points: a frame of a display with a backing scale above 1 is reduced by it first,
so every length and threshold below is in points on any display. The summary keeps the display the
recording was taken on (wincap's `display_config`); recordings from different display configurations
are refused together unless --mixed-displays is given (their figures are not comparable):

(a) text anchors: patches of text chosen in the last frame before the drag (textured, unique in their
    neighbourhood, above the panel) in the side bar and in the first editor group (only the side bar
    when the scenario is `web`: a page reflows with its width), found again in every frame by
    normalised cross-correlation to a tenth of a pixel. Less the movement the layout trace expects
    (the editor card's x, `ed`, for the editor's patches), a robust line through their displacements
    (dx = a + b x, dy = c + d y), one per field, gives the text's movement at each field's left and
    right (top and bottom) ends; a change of more than 1 px between consecutive frames is a jump, and a jump against
    the previous one a reversal.
(b) content scale: 1 + b and 1 + d of the widest field. A frame whose content is a stretched or shrunk copy (the window
    server showing a surface drawn for another size in this frame's rectangle) has a scale other
    than 1; it is counted as stretched when the scale moves the field's ends apart by 1 px or more,
    with the size it was drawn for (the image's size over the scale). Sharpness: the mean horizontal
    gradient over the anchors, against the reference frame's; blur-then-sharpen is a frame below 0.92
    followed within three frames by one at 0.97 or more.
(c) pane edges: long straight vertical edges (the side bar's edge, a split's divider) and horizontal
    ones (the panel's top) found in the reference frame and followed from frame to frame; against the
    position the layout trace gives for that window size (the editor card's x `ed`, the left group's
    width `gw`) where it names the edge, and in every case for movement against the drag's direction
    within a phase of the drag (growing or shrinking): a reversal. An edge drawn as a one-point line
    has two profile peaks side by side; it is named by the first of the run, so which of the two is
    the larger does not move it.
(d) corners: patches of chrome pinned to the window's bottom-left (the activity bar's last control
    and, when it is shown, the status bar's start, within 46 points of the left edge) and top-right
    (the title row's last controls), found again in every frame at the same distance from their corner;
    one more than 1 point away (or not found) means the content shown was drawn for another size and
    is cropped or has a strip at the far edges: the corner symptom.
(e) content lost: fewer than half of the anchors inside the frame's window are found (an empty or
    half-drawn frame).
(f) strip: a band at least STRIP_PT wide of near-black pixels along one of the window's edges (the
    columns taken below the title row and above the status bar), wider than in the reference frame: a
    part of the window that the frame on screen does not cover.
(g) weight shift: every frame from the last size change on that has the final size, against the
    recording's last frame (the ordinary frame of that size after the live layer was dropped): more
    than WEIGHT_SHARE of the pixels differ by over WEIGHT_DIFF levels, spread over the window (text
    drawn bolder or brighter, a colour converted differently); a caret's blink or a hover is one spot
    and does not count. The summary keeps the largest difference over edge and over flat pixels.
A frame in which the window server lists no window of the app is the system's own transition (entering or
leaving full screen animates a snapshot of the window before and one after): it is counted apart
(`transition_frames`) and not measured, with the animation's last frame, a snapshot larger than the
listed window by its shadow; the frames on either side are.
Every frame with at least one of these is affected; `affected` in the summary counts them. In the
`web` scenario the edges inside the page (horizontal ones below the tab row, vertical ones right of
the page's left edge) are WebKit's: its own process paints the page after the view took its new size,
so their symptoms are counted apart (`web_paint`); the web view's outer frame counts as any pane
edge, and the status bar there is judged by the corner patches.

Writes <rec>/flicker.json (the summary and every frame's figures) and with --sheet <rec>/sheet.png (a
timeline of the three measures and the worst frames, each with its neighbours); prints one summary
line per recording (all of flicker.json with --json). Exit status: 0 when every recording was
measured (the measure reports, it does not judge); 1 when one could not be; for --self-test 0 iff
synthetic sequences with a planted fault of each kind are each caught at the planted frame and a clean
sequence shows none. Test tooling, never shipped. Python because it reads images and needs no build;
numpy for the cross-correlation (pure Python is orders of magnitude too slow) and Pillow, which the
GUI checks already use.
"""
import json
import math
import os
import sys
import tempfile

try:
    import numpy as np
    from numpy.lib.stride_tricks import sliding_window_view
except ImportError:  # pragma: no cover
    sys.exit("flicker_measure: needs numpy (installed with the system's python3 here)")
from PIL import Image, ImageDraw, ImageFont

# Every length below is in points (load reduces a frame by its display's backing scale).
PW, PH = 36, 16          # anchor patch
RX, RY = 36, 24          # search radius
JUMP_PX = 1.0            # the pass bar: no text movement over 1 point between frames
STRETCH_PX = 1.0         # a scale that moves a field's ends apart by 1 point or more is a stretch
BLUR, SHARP = 0.92, 0.97
STRIP_PT = 2             # a band of near-black pixels at least this wide along a window edge is a strip
DARK = 8                 # near-black: every channel below this (the dark themes' darkest colour is ~17)
WEIGHT_DIFF = 4          # a pixel differs when a channel moved by more than this many levels of 255
WEIGHT_SHARE = 0.003     # weight shift: more than this share of the window's pixels differ ...
WEIGHT_TILES = 0.5       # ... spread over at least this share of the tiles that hold any detail


def window_box(rgb):
    """The window's rectangle (x0, y0, x1, y1) in a frame: the bounding box of the pixels that are not
    pure magenta (display mode) and, given an alpha channel, not transparent (window mode); None when
    there are none."""
    m = ~((rgb[..., 0] > 240) & (rgb[..., 1] < 16) & (rgb[..., 2] > 240))
    if rgb.shape[2] == 4:
        m &= rgb[..., 3] > 0
    rows, cols = np.where(m.any(1))[0], np.where(m.any(0))[0]
    if len(rows) == 0:
        return None
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1


def load(path, k=1, rgb=None):
    """A frame in points: (grey levels as float32, the window's rectangle). With a backing scale k > 1
    the window and a margin of whole points around it are cut out at the window's exact pixel
    rectangle and reduced by k (box filter), so the rectangle's corner stays exact and every length
    the measure uses is in points on any display. Given a list `rgb`, the window's own pixels at full
    resolution (RGB, int16; None without a window) are appended to it."""
    rgba = np.asarray(Image.open(path).convert("RGBA"))
    b = window_box(rgba)
    if rgb is not None:
        rgb.append(rgba[b[1]:b[3], b[0]:b[2], :3].astype(np.int16) if b else None)
    if k == 1 or b is None:
        return rgba[..., :3].astype(np.float32).mean(2), b
    H, W = rgba.shape[:2]
    m = RX + 4
    ml, mt = min(m, b[0] // k), min(m, b[1] // k)
    mr, mb = min(m, (W - b[2]) // k), min(m, (H - b[3]) // k)
    x0, y0, x1, y1 = b[0] - ml * k, b[1] - mt * k, b[2] + mr * k, b[3] + mb * k
    crop = Image.fromarray(rgba[y0:y1, x0:x1, :3]).convert("L")
    w, h = (x1 - x0) // k, (y1 - y0) // k
    g = np.asarray(crop.resize((w, h), Image.BOX)).astype(np.float32)
    return g, (ml, mt, ml + (b[2] - b[0]) // k, mt + (b[3] - b[1]) // k)


def strip_widths(win, k):
    """The near-black bands along the window's edges, in points per side (`left`, `right`, `top`,
    `bottom`): the run of columns (rows) from that edge in which nine pixels in ten are near-black, the
    columns taken below the title row and above the status bar. A part of the window the frame on
    screen does not cover (content drawn for a smaller size, a surface not yet drawn) shows as such a
    band; no theme draws one."""
    dark = win.max(2) < DARK
    H, W = dark.shape
    cols = dark[min(40 * k, H // 3):max(H - 30 * k, H // 2), :].mean(0) >= 0.9
    rows = dark.mean(1) >= 0.9

    def run(flags):
        """The length of the run of true values at the start."""
        n = 0
        for f in flags:
            if not f:
                break
            n += 1
        return n
    return {"left": run(cols) // k, "right": run(cols[::-1]) // k,
            "top": run(rows) // k, "bottom": run(rows[::-1]) // k}


def weight_of(win, final, tiles=6):
    """How a frame differs from the ordinary frame of the same size shown after the drag: the share of
    the window's pixels with a channel more than WEIGHT_DIFF levels away, the share of the detailed
    tiles (a tiles x tiles grid; a tile holds detail when an edge, a step of over 24 levels between
    neighbours, lies in it) with more than 0.5 % such pixels, the mean difference over edge pixels and
    over flat ones, and the mean shift of the mid-tones (48..127). Text drawn bolder or a colour
    conversion moves pixels everywhere; a caret's blink or a hover changes one spot."""
    d = np.abs(win - final).max(2)
    g = final.max(2)
    edge = np.zeros(g.shape, bool)
    edge[:, 1:] |= np.abs(np.diff(g, axis=1)) > 24
    edge[1:, :] |= np.abs(np.diff(g, axis=0)) > 24
    H, W = d.shape
    hot = detailed = 0
    for ty in range(tiles):
        for tx in range(tiles):
            sl = (slice(ty * H // tiles, (ty + 1) * H // tiles), slice(tx * W // tiles, (tx + 1) * W // tiles))
            if edge[sl].any():
                detailed += 1
                hot += (d[sl] > WEIGHT_DIFF).mean() > 0.005
    mid = (g >= 48) & (g < 128)
    return {"share": round(float((d > WEIGHT_DIFF).mean()), 5), "tiles": round(hot / max(1, detailed), 3),
            "edge_diff": round(float(d[edge].mean()) if edge.any() else 0.0, 2),
            "flat_diff": round(float(d[~edge].mean()) if (~edge).any() else 0.0, 2),
            "midtone_shift": round(float((win.max(2)[mid] - g[mid]).mean()) if mid.any() else 0.0, 2)}


def display_of(rec):
    """The display configuration a recording was taken on (wincap's `display_config`: pixel and point
    size, backing scale, refresh rate), or None for a recording without one."""
    try:
        c = json.load(open(os.path.join(rec, "frames.json"))).get("display_config")
    except (OSError, ValueError):
        return None
    return {key: c[key] for key in ("pixels", "points", "scale", "refresh_hz") if key in c} if c else None


def parse_trace(path):
    """The layout per window size from frame-trace lines (`ft ... win=WxH tx= ed=X:W side= gw=`): a
    dict (w, h) -> {tx, edx, edw, side, gw} (the last line for a size wins); empty without a file."""
    out = {}
    if not path or not os.path.exists(path):
        return out
    for line in open(path, encoding="utf-8", errors="replace"):
        if not line.startswith("ft "):
            continue
        f = dict(kv.split("=", 1) for kv in line.split()[1:] if "=" in kv)
        try:
            w, h = (int(v) for v in f["win"].split("x"))
            ex, ew = (int(v) for v in f["ed"].split(":"))
            gw = int(f["gw"]) if f.get("gw", "-").lstrip("-").isdigit() else None
            out[(w, h)] = {"tx": int(f["tx"]), "edx": ex, "edw": ew, "side": int(f["side"]), "gw": gw}
        except (KeyError, ValueError):
            continue
    return out


def parse_live(path):
    """The app's live frames from its log (`live <w> <h> <drawn> <lean ms> <ms> <in live resize>
    t=<s> ...`, IDEIL_GUI_LIVE_LOG=1): (start s, end s, w, h) sorted by start, on the
    CACurrentMediaTime clock that wincap's frame times use."""
    out = []
    if not path or not os.path.exists(path):
        return out
    for line in open(path, encoding="utf-8", errors="replace"):
        f = line.split()
        if len(f) >= 8 and f[0] == "live" and f[7].startswith("t="):
            try:
                t = float(f[7][2:])
                out.append((t, t + float(f[5]) / 1000, int(float(f[1])), int(float(f[2]))))
            except ValueError:
                continue
    return sorted(out)


def parse_pointer(path):
    """The commanded pointer of an edgedrag (IDEIL_DRIVE_LOG: `<s> <type> <x> <y>` per event): (s, x,
    y) sorted by time."""
    out = []
    if not path or not os.path.exists(path):
        return out
    for line in open(path):
        f = line.split()
        if len(f) == 4:
            out.append((float(f[0]), float(f[2]), float(f[3])))
    return sorted(out)


def subpixel(c, i):
    """The parabola vertex through c[i-1], c[i], c[i+1] (i itself at an end or on a flat top)."""
    if 0 < i < len(c) - 1:
        den = c[i - 1] - 2 * c[i] + c[i + 1]
        if den < 0:
            return i + 0.5 * (c[i - 1] - c[i + 1]) / den
    return float(i)


def ncc_map(patch, region):
    """Normalised cross-correlation of a patch at every position of a larger region."""
    p = (patch - patch.mean()) / (patch.std() + 1e-6)
    w = sliding_window_view(region, patch.shape)
    m = w.mean((2, 3), keepdims=True)
    s = w.std((2, 3), keepdims=True) + 1e-6
    return (((w - m) / s) * p).mean((2, 3))


def track(ref, rbox, img, box, x, y, at=None):
    """Where the reference patch at window point (x, y) is in a frame: (dx, dy, score) from its place
    in the frame (the same window point, or the window point `at`), or None when the search region
    leaves the frame."""
    patch = ref[rbox[1] + y:rbox[1] + y + PH, rbox[0] + x:rbox[0] + x + PW]
    X, Y = (box[0] + x, box[1] + y) if at is None else (box[0] + at[0], box[1] + at[1])
    if X - RX < 0 or Y - RY < 0 or Y + RY + PH > img.shape[0] or X + RX + PW > img.shape[1]:
        return None
    c = ncc_map(patch, img[Y - RY:Y + RY + PH, X - RX:X + RX + PW])
    iy, ix = np.unravel_index(int(c.argmax()), c.shape)
    return subpixel(c[iy], ix) - RX, subpixel(c[:, ix], iy) - RY, float(c[iy, ix])


def choose_anchors(ref, rbox, region, n=48):
    """Up to n anchor points (window coordinates) in region (x0, y0, x1, y1): textured patches whose
    best match in the reference itself, away from their own place, scores under 0.8."""
    x0, y0, x1, y1 = region
    cands = []
    for y in range(y0, max(y0 + 1, y1 - PH), 18):
        for x in range(x0, max(x0 + 1, x1 - PW), 24):
            p = ref[rbox[1] + y:rbox[1] + y + PH, rbox[0] + x:rbox[0] + x + PW]
            if p.shape != (PH, PW):
                continue
            g = float(np.abs(np.diff(p, axis=1)).mean())
            if g > 5 and p.std() > 12:
                cands.append((g, x, y))
    cands.sort(reverse=True)
    out = []
    for _, x, y in cands:
        if len(out) >= n:
            break
        X, Y = rbox[0] + x, rbox[1] + y
        if X - RX < 0 or Y - RY < 0:
            continue
        reg = ref[Y - RY:Y + RY + PH, X - RX:X + RX + PW]
        if reg.shape != (2 * RY + PH, 2 * RX + PW):
            continue
        c = ncc_map(ref[Y:Y + PH, X:X + PW], reg)
        c[max(0, RY - 2):RY + 3, max(0, RX - 2):RX + 3] = -1  # its own place
        if c.max() < 0.8:
            out.append((x, y))
    return out


def robust_line(xs, vs):
    """A line v = a + b (x - mean x) through the points, refitted twice without the points more than
    max(0.6, 3 MAD) from it: (a, b, the x mean, inlier count)."""
    xs, vs = np.asarray(xs, float), np.asarray(vs, float)
    keep = np.ones(len(xs), bool)
    xc = xs.mean()
    a, b = float(np.median(vs)), 0.0
    for _ in range(3):
        if keep.sum() < 3:
            break
        A = np.vstack([np.ones(keep.sum()), xs[keep] - xc]).T
        a, b = (float(v) for v in np.linalg.lstsq(A, vs[keep], rcond=None)[0])
        r = np.abs(vs - (a + b * (xs - xc)))
        mad = float(np.median(r[keep]))
        keep = r <= max(0.6, 3 * 1.4826 * mad)
    return a, b, float(xc), int(keep.sum())


def edge_profile(g, box, axis, lo, hi):
    """The fraction of pixels along each column (axis 0: vertical edges) or row (axis 1) of the
    window, taken between the fractions lo..hi of the other direction, where the level changes by more
    than 10 from the previous column / row."""
    x0, y0, x1, y1 = box
    w = g[y0:y1, x0:x1]
    if axis == 0:
        band = w[int(lo * w.shape[0]):int(hi * w.shape[0])]
        return (np.abs(np.diff(band, axis=1)) > 10).mean(0)
    band = w[:, int(lo * w.shape[1]):int(hi * w.shape[1])]
    return (np.abs(np.diff(band, axis=0)) > 10).mean(1)


def run_start(p, i, lo=0):
    """The first position of the run of edge-profile values over 0.5 that holds i: a one-point line
    has two edges side by side of nearly equal strength, and which of the two is the larger varies
    with the rows the profile is taken over, so an edge is always named by its run's first position."""
    while i - 1 >= lo and p[i - 1] > 0.5:
        i -= 1
    return i


def find_edges(g, box, axis):
    """The long straight edges of the reference window: positions (1-based offsets of the second
    pixel) where the edge profile is over 0.8 and a local maximum, away from the window's border."""
    lo, hi = (0.15, 0.85) if axis == 0 else (0.3, 0.9)
    p = edge_profile(g, box, axis, lo, hi)
    out = []
    for i in range(8, len(p) - 8):
        if p[i] > 0.8 and p[i] == p[max(0, i - 3):i + 4].max() and (not out or i - out[-1] > 6):
            out.append(i)
    return sorted({run_start(p, i, 8) + 1 for i in out})


def edge_at(g, box, axis, near):
    """The edge's position in a frame, within 40 px of near (the edge's place in the frame before),
    never on the window's border: the long straight edge (profile 0.75 or more, as the reference edges
    are) nearest to near, else the strongest position; a page's text lines, weaker and many, are not
    taken for the edge when it moves past them."""
    lo, hi = (0.15, 0.85) if axis == 0 else (0.3, 0.9)
    p = edge_profile(g, box, axis, lo, hi)
    a, b = max(6, near - 41), min(len(p) - 6, near + 40)
    if a >= b:
        return None
    strong = sorted({run_start(p, j, max(6, a - 8)) for j in range(a, b) if p[j] >= 0.75})
    if strong:
        return min(strong, key=lambda j: abs(j + 1 - near)) + 1
    i = a + int(p[a:b].argmax())
    return run_start(p, i, max(6, a - 8)) + 1 if p[i] > 0.5 else None


def measure(rec, sheet=False):
    """Measure one recording folder (see the module docstring); returns the summary dict and writes
    flicker.json (and sheet.png)."""
    idx = json.load(open(os.path.join(rec, "frames.json")))
    disp = display_of(rec)
    k = int(round((disp or {}).get("scale") or idx.get("scale") or 1)) or 1
    # a frame in which the window server lists no window of the app (wincap's `win` null) is the system's
    # own transition, full screen's animation of two snapshots: counted apart, not measured
    frames = [f for f in idx["frames"] if f.get("written", True) and not ("win" in f and f["win"] is None)]
    transition = sum(1 for f in idx["frames"] if "win" in f and f["win"] is None)  # (and the tail below)
    trace = parse_trace(os.path.join(rec, "trace.txt"))
    boxes = []
    for f in frames:
        boxes.append(window_box(np.asarray(Image.open(os.path.join(rec, f["file"])).convert("RGBA"))))
    sizes = [((b[2] - b[0]) // k, (b[3] - b[1]) // k) if b else None for b in boxes]
    # the transition's last frame: the snapshot with its shadow, larger than the listed window on both axes
    tail = [i for i, (f, sz) in enumerate(zip(frames, sizes)) if sz and f.get("win") and
            sz[0] > f["win"][2] + 2 and sz[1] > f["win"][3] + 2 and any("win" in g and g["win"] is None for g in idx["frames"])]
    if tail:
        frames = [f for i, f in enumerate(frames) if i not in tail]
        boxes = [x for i, x in enumerate(boxes) if i not in tail]
        sizes = [x for i, x in enumerate(sizes) if i not in tail]
    changed = [i for i in range(1, len(sizes)) if sizes[i] != sizes[i - 1]]
    if not changed:
        raise ValueError("the window never changed size")
    first, last = changed[0], changed[-1]
    # the reference: the recording's first frame, at rest (the frames just before the first size change
    # may already show the next size's surface: it changes at the press)
    ri = 0
    refrgb = []
    ref, rbox = load(os.path.join(rec, frames[ri]["file"]), k, refrgb)
    strip_ref = strip_widths(refrgb[0], k) if refrgb[0] is not None else {}
    rw, rh = rbox[2] - rbox[0], rbox[3] - rbox[1]
    lay0 = trace.get((rw, rh))
    # the anchor field: the first editor group's text, below the tab row, above the panel
    hedges = find_edges(ref, rbox, 1)
    ytop = 60
    ybot = int(0.55 * rh)
    for e in hedges:
        if int(0.3 * rh) < e < ybot:
            ybot = e - 8
    # the fields: the side bar's text (it stays put) and the first editor group's text (it moves with
    # the card's x); a web tab's page reflows with its width, so there only the side bar
    scen = scenario(rec)
    fields = []
    if lay0:
        if lay0["side"] > 40:
            fields.append(("side", (lay0["edx"] - lay0["side"] + 6, ytop, lay0["edx"] - 10, ybot)))
        if scen != "web":
            gx = lay0["edx"] + int(0.85 * (lay0["gw"] or lay0["edw"]))
            fields.append(("editor", (lay0["edx"] + 8, ytop, min(gx, rw - 40), ybot)))
    else:
        fields.append(("editor", (int(0.25 * rw), ytop, int(0.85 * rw), ybot)))
    anchors, field_of = [], {}
    for name, region in fields:
        for a in choose_anchors(ref, rbox, region, n=48 if name == "editor" else 24):
            anchors.append(a)
            field_of[a] = name
    if len(anchors) < 6:
        raise ValueError(f"only {len(anchors)} anchors in {fields}")
    # the corner patches: chrome pinned to the window's bottom-left (the activity bar's last control
    # and the status bar's start, when it is shown; the side bar's and the editor's rows beside them
    # are laid out from the top) and top-right (the title row's last controls), which a frame drawn
    # for another size, cropped or with a strip, shows away from its corner
    corners = []
    for name, region in (("bottom-left", (4, rh - 60, 46, rh - 4)),
                         ("top-right", (rw - 160, 4, rw - 8, 30))):
        corners += [(name, x, y) for x, y in choose_anchors(ref, rbox, region, n=4)]
    vedges = find_edges(ref, rbox, 0)
    edges = [("v", e) for e in vedges] + [("h", e) for e in hedges]

    # expected edge position: the side bar's edge follows the card's x, a split's divider the group
    def expect(kind, e0, lay):
        if not (lay0 and lay) or kind != "v":
            return None
        if abs(e0 - lay0["edx"]) <= 12:
            return e0 + lay["edx"] - lay0["edx"]
        split = lay0["gw"] and lay0["gw"] < lay0["edw"] - 20 and e0 < rw - 20
        if split and lay["gw"] and abs(e0 - (lay0["edx"] + lay0["gw"])) <= 12:
            return e0 + (lay["edx"] + lay["gw"]) - (lay0["edx"] + lay0["gw"])
        return None

    sharp_ref = float(np.median([np.abs(np.diff(ref[rbox[1] + y:rbox[1] + y + PH, rbox[0] + x:rbox[0] + x + PW],
                                                axis=1)).mean() for x, y in anchors]))
    last_pos = [e for _, e in edges]
    # an edge in the window's bottom half (the panel's and the status bar's tops) or its right quarter
    # moves with that side of the window: its search starts where the window's resize puts it
    pinned = [(kind == "h" and e > rh / 2) or (kind == "v" and e > 0.75 * rw) for kind, e in edges]
    last_size = (rw, rh)
    rows = []
    lo, hi = max(0, first - 4), min(len(frames), last + 6)
    for i in range(lo, hi):
        rgbl = []
        g, box = load(os.path.join(rec, frames[i]["file"]), k, rgbl)
        w, h = box[2] - box[0], box[3] - box[1]
        lay = trace.get((w, h))
        pts = []
        sharp = []
        shift = (lay["edx"] - lay0["edx"]) if (lay and lay0) else 0  # the card's x moved the text
        for (x, y) in anchors:
            r = track(ref, rbox, g, box, x, y)
            if r and r[2] > 0.7:
                pts.append((x, y, r[0] - (shift if field_of[(x, y)] == "editor" else 0), r[1]))
                X, Y = box[0] + x + int(round(r[0])), box[1] + y + int(round(r[1]))
                p = g[Y:Y + PH, X:X + PW]
                if p.shape == (PH, PW):
                    sharp.append(float(np.abs(np.diff(p, axis=1)).mean()))
        row = {"i": frames[i]["i"], "t": round(frames[i]["t"], 4), "size": [w, h], "anchors": len(pts)}
        # content lost: fewer than half of the anchors that lie inside this frame's window are found
        inside = sum(1 for x, y in anchors if x + PW < w - 2 and y + PH < h - 2)
        row["lost"] = bool(inside >= 6 and len(pts) < 0.5 * inside)
        # a strip: a near-black band along an edge, wider than in the reference frame
        sw = strip_widths(rgbl[0], k)
        row["strip"] = {side: v for side, v in sw.items() if v >= STRIP_PT and v > strip_ref.get(side, 0) + 1}
        row["corners"] = []
        for name, x, y in corners:
            at = (x, h - (rh - y)) if name == "bottom-left" else (w - (rw - x), y)
            r = track(ref, rbox, g, box, x, y, at)
            if r is not None:
                off = bool(r[2] < 0.7 or max(abs(r[0]), abs(r[1])) > JUMP_PX)
                row["corners"].append({"at": name, "dx": round(r[0], 2), "dy": round(r[1], 2),
                                       "score": round(r[2], 3), "off": off})
        # one robust fit per field: every field's ends for the jumps; the widest field for the scale
        fits = []
        for name, _ in fields:
            P = np.array([p for p in pts if field_of[(p[0], p[1])] == name])
            if len(P) < 4:
                continue
            ax, bx, xc, _ = robust_line(P[:, 0], P[:, 2])
            ay, by, yc, _ = robust_line(P[:, 1], P[:, 3])
            xs0, xs1, ys0, ys1 = P[:, 0].min(), P[:, 0].max() + PW, P[:, 1].min(), P[:, 1].max() + PH
            fits.append({"dx": [ax + bx * (xs0 - xc), ax + bx * (xs1 - xc)],
                         "dy": [ay + by * (ys0 - yc), ay + by * (ys1 - yc)],
                         "bx": bx, "by": by, "wx": xs1 - xs0, "wy": ys1 - ys0})
        if fits:
            fx, fy = max(fits, key=lambda f: f["wx"]), max(fits, key=lambda f: f["wy"])
            row.update({
                "dx": [round(v, 2) for f in fits for v in f["dx"]],
                "dy": [round(v, 2) for f in fits for v in f["dy"]],
                "scale": [round(1 + fx["bx"], 5), round(1 + fy["by"], 5)],
                "stretch_pt": [round(abs(fx["bx"]) * fx["wx"], 2), round(abs(fy["by"]) * fy["wy"], 2)],
                "drawn_for": [round(w / (1 + fx["bx"])), round(h / (1 + fy["by"]))],
                "expected_shift": shift,
            })
        if sharp:
            row["sharp_raw"] = float(np.median(sharp))
        row["edges"] = []
        for ei, (kind, e0) in enumerate(edges):
            moved = (w - last_size[0]) if kind == "v" else (h - last_size[1])
            pos = edge_at(g, box, 0 if kind == "v" else 1, last_pos[ei] + (moved if pinned[ei] else 0))
            last_pos[ei] = pos if pos is not None else last_pos[ei]
            row["edges"].append({"kind": kind, "ref": e0, "pos": pos, "expected": expect(kind, e0, lay)})
        last_size = (w, h)
        rows.append(row)
    for r in rows:
        r["sharp"] = round(r["sharp_raw"] / sharp_ref, 3) if sharp_ref and "sharp_raw" in r else None
        r.pop("sharp_raw", None)
    annotate(rows, idx, rec)
    page_x0 = lay0["edx"] + 12 if (lay0 and scen == "web") else None
    summary = summarise(rows, frames, sizes, first, last, scen, page_x0)
    weigh_tail(rec, frames, rows, last, summary, page_x0, k)
    summary.update({"transition_frames": transition + len(tail), "corner_patches": len(corners), "rec": rec, "display": disp, "units": "points", "frames": len(frames), "anchors": len(anchors), "scenario": scen,
                    "anchor_fields": {n: [a for a in anchors if field_of[a] == n].__len__() for n, _ in fields},
                    "edges_ref": edges, "reference_frame": frames[ri]["i"], "trace_sizes": len(trace)})
    if os.path.exists(os.path.join(rec, "drag.txt")):
        summary["drag"] = open(os.path.join(rec, "drag.txt")).readline().strip()
    out = {"summary": summary, "rows": rows}
    json.dump(out, open(os.path.join(rec, "flicker.json"), "w"), indent=1)
    if sheet:
        draw_sheet(rec, frames, rows, summary, anchors, k)
    return summary


def weigh_tail(rec, frames, rows, last, summary, page_x0=None, k=1):
    """The weight-shift symptom: every frame from the last size change on that has the final size is
    compared with the recording's last frame, the ordinary frame of that size (the live layer dropped,
    the window's layer presenting): the frame a live resize left on screen must look exactly like it (no
    bolder or brighter text, no shifted colour). One that differs over WEIGHT_SHARE of its pixels,
    spread over WEIGHT_TILES of the detailed tiles, is affected (`weight`); a frame after the measured
    range gets a row of its own. Adds `weight` to the summary (with the worst frame's figures and the
    largest edge and flat differences of all compared frames) and to `affected_frames`. In the `web`
    scenario (`page_x0` given) the page, right of `page_x0` and below the tab row, is WebKit's, which
    may repaint it after the drag: only the window's part left of it (the activity and side bars) is
    compared."""
    final = []
    load(os.path.join(rec, frames[-1]["file"]), 1, final)
    final = final[0]
    by_i = {r["i"]: r for r in rows}
    hits, worst, compared = [], None, []
    if final is not None:
        for j in range(last, len(frames) - 1):
            win = []
            load(os.path.join(rec, frames[j]["file"]), 1, win)
            if win[0] is None or win[0].shape != final.shape:
                continue
            a, b = win[0], final
            if page_x0 is not None:  # the page left out: the window's part left of it
                a, b = a[:, :page_x0 * k], b[:, :page_x0 * k]
            wf = weight_of(a, b)
            compared.append(wf)
            if wf["share"] > WEIGHT_SHARE and wf["tiles"] >= WEIGHT_TILES:
                i = frames[j]["i"]
                hits.append(i)
                worst = wf if worst is None or wf["share"] > worst["share"] else worst
                r = by_i.get(i)
                if r is None:
                    r = {"i": i, "t": round(frames[j]["t"], 4), "size": summary.get("final_size"),
                         "tail": True, "affected": []}
                    rows.append(r)
                    by_i[i] = r
                    summary["affected_frames"] += 1
                elif not r["affected"]:
                    summary["affected_frames"] += 1
                r["weight"] = wf
                r["affected"] = sorted(set(r["affected"]) | {"weight"})
    summary["weight"] = {"frames": len(hits), "list": hits[:12], "worst": worst, "compared": len(compared),
                         "max_edge_diff": max([c["edge_diff"] for c in compared] or [0]),
                         "max_flat_diff": max([c["flat_diff"] for c in compared] or [0]),
                         "reproduced": bool(hits)}


def scenario(rec):
    """The recording's scenario: `scenario=` on drag.txt's first line, else the parent folder's name
    (tests/gui/flicker_run.sh writes <out>/<scenario>/<drag>)."""
    d = os.path.join(rec, "drag.txt")
    if os.path.exists(d):
        for kv in open(d).readline().split():
            if kv.startswith("scenario="):
                return kv.split("=", 1)[1]
    return os.path.basename(os.path.dirname(os.path.abspath(rec)))


def sign(v):
    """The sign of a number as -1, 0 or 1."""
    return int(v > 0) - int(v < 0)


def annotate(rows, idx, rec):
    """Line each measured frame up with what drove it: its display time on the shared clock (`t_abs`);
    the last live frame the app had finished before it (`app_drew`: the size it drew for, against the
    window's size in the frame; `live_ms`, `live_gap_ms` since the live frame before); how many live
    frames behind that newest one the content on screen and the window's frame are (`content_lag`,
    `window_lag`: the content is right when they agree); the commanded
    pointer then (`pointer`); and the window size's change per frame (`dsize`, points, width plus
    height), its first difference (`dsize2`, the change of speed) and whether the drag turned within
    two frames (`turn`)."""
    t0 = idx.get("t0", 0)
    live = parse_live(os.path.join(rec, "trace.txt"))
    ptr = parse_pointer(os.path.join(rec, "pointer.txt"))
    ends = [lv[1] for lv in live]
    pts = [p[0] for p in ptr]
    import bisect
    for r in rows:
        ta = t0 + r["t"]
        r["t_abs"] = round(ta, 6)
        j = bisect.bisect_right(ends, ta) - 1
        if j >= 0:
            lv = live[j]
            r["app_drew"] = [lv[2], lv[3]]
            r["live_ms"] = round((lv[1] - lv[0]) * 1000, 2)
            r["live_gap_ms"] = round((lv[0] - live[j - 1][0]) * 1000, 2) if j > 0 else None
        if j >= 0 and "drawn_for" in r:
            # how many live frames behind the app's newest are the content shown (the size it was drawn
            # for, from its scale) and the window's frame (its size), within 3 points; None: neither
            def lag(size):
                for back in range(0, min(6, j + 1)):
                    lv = live[j - back]
                    if abs(lv[2] - size[0]) <= 3 and abs(lv[3] - size[1]) <= 3:
                        return back
                return None
            r["content_lag"], r["window_lag"] = lag(r["drawn_for"]), lag(r["size"])
        q = bisect.bisect_right(pts, ta) - 1
        if q >= 0:
            r["pointer"] = [round(ptr[q][1], 1), round(ptr[q][2], 1)]
    for k, r in enumerate(rows):
        a = rows[k - 1]["size"] if k else r["size"]
        r["dsize"] = (r["size"][0] - a[0]) + (r["size"][1] - a[1])
    for k, r in enumerate(rows):
        r["dsize2"] = r["dsize"] - (rows[k - 1]["dsize"] if k else 0)
        near = [x["dsize"] for x in rows[max(0, k - 2):k + 3] if x["dsize"]]
        r["turn"] = any(sign(x) != sign(near[0]) for x in near)


def summarise(rows, frames, sizes, first, last, scen=None, page_x0=None):
    """The symptoms over the drag's frames: jumps and reversals of the text, stretched frames and
    blur-then-sharpen, pane-edge deviations and reversals, corner chrome off its corner, content lost,
    a near-black strip along an edge; each with its worst frames. In the `web` scenario an edge inside
    the page (a horizontal one below the tab row, a vertical one right of `page_x0`, the page's left
    edge less 12 points) is WebKit's, whose own process paints the page after the view has its new
    size: its symptoms are counted apart (`web_paint`), not as affected frames; the web view's outer
    frame (the side bar's edge at its left, the tab row above it) is counted as any pane edge, and the
    status bar there is judged by the corner patches."""
    t_by_i = {f["i"]: f["t"] for f in frames}
    # the drag's phase per frame: growing (+1) or shrinking (-1), from the window's area
    area = {r["i"]: r["size"][0] * r["size"][1] for r in rows}
    phase, cur = {}, 0
    prev = None
    for r in rows:
        a = area[r["i"]]
        if prev is not None and a != prev:
            cur = sign(a - prev)
        phase[r["i"]] = cur
        prev = a
    jumps, revs, worst_jump = [], [], []
    stretched, blur_events = [], []
    last_move = {"x": 0, "y": 0}
    for k in range(1, len(rows)):
        a, b = rows[k - 1], rows[k]
        if "dx" not in a or "dx" not in b:
            continue
        for ax in ("x", "y"):
            if len(a["d" + ax]) != len(b["d" + ax]):
                continue  # a field lost its anchors in one of the two frames
            d = [vb - va for va, vb in zip(a["d" + ax], b["d" + ax])]
            m = max(d, key=abs)
            if abs(m) > JUMP_PX:
                jumps.append((b["i"], ax, round(m, 2)))
                if last_move[ax] and sign(m) != sign(last_move[ax]):
                    revs.append((b["i"], ax, round(m, 2)))
                last_move[ax] = m
    for r in rows:
        if "stretch_pt" in r and max(r["stretch_pt"]) >= STRETCH_PX:
            stretched.append((r["i"], r["scale"], r["size"], r["drawn_for"]))
    sh = [r for r in rows if r.get("sharp") is not None]
    for k, r in enumerate(sh):
        if r["sharp"] < BLUR and any(s["sharp"] >= SHARP for s in sh[k + 1:k + 4]):
            blur_events.append((r["i"], r["sharp"]))
    # pane edges
    edge_dev, edge_revs = [], []
    ne = len(rows[0]["edges"]) if rows else 0
    for e in range(ne):
        last_d, last_ph = 0, None
        prevpos = None
        for r in rows:
            ed = r["edges"][e]
            ph = phase[r["i"]]  # a new phase starts afresh, also where the edge is not found
            if ph != last_ph:
                last_d, last_ph = 0, ph
            if ed["pos"] is None:  # lost in this frame: the next movement is not taken across the gap
                prevpos = None
                continue
            if ed["expected"] is not None and abs(ed["pos"] - ed["expected"]) >= 1:
                edge_dev.append((r["i"], ed["kind"], ed["ref"], ed["pos"], ed["expected"]))
            if prevpos is not None:
                d = ed["pos"] - prevpos
                if d:
                    if last_d and sign(d) != sign(last_d):
                        edge_revs.append((r["i"], ed["kind"], ed["ref"], d))
                    last_d = d
            prevpos = ed["pos"]
    by_i = {r["i"]: r for r in rows}
    for r in rows:
        r["affected"] = []
    for j in jumps:
        by_i[j[0]]["affected"].append("jump")
    for st_ in stretched:
        by_i[st_[0]]["affected"].append("stretch")
    in_page = (lambda e: scen == "web" and ((e[1] == "h" and e[2] > 90) or
                                            (e[1] == "v" and page_x0 is not None and e[2] > page_x0)))
    web_paint = sorted({e[0] for e in edge_dev + edge_revs if in_page(e)})
    edge_dev = [e for e in edge_dev if not in_page(e)]
    edge_revs = [e for e in edge_revs if not in_page(e)]
    for e in edge_dev + edge_revs:
        if "pane" not in by_i[e[0]]["affected"]:
            by_i[e[0]]["affected"].append("pane")
    corner_off = [(r["i"], c["at"], c["dx"], c["dy"], c["score"]) for r in rows for c in r.get("corners", [])
                  if c["off"]]
    lost = [r["i"] for r in rows if r.get("lost")]
    strips = [(r["i"], r["strip"]) for r in rows if r.get("strip")]
    for c in corner_off:
        by_i[c[0]]["affected"].append("corner")
    for i in lost:
        by_i[i]["affected"].append("lost")
    for i, _ in strips:
        by_i[i]["affected"].append("strip")
    for r in rows:
        r["affected"] = sorted(set(r["affected"]))
        if r.get("app_drew") and r["app_drew"] != r["size"]:
            r["drawn_vs_window"] = [r["app_drew"][0] - r["size"][0], r["app_drew"][1] - r["size"][1]]
    drag_rows = [r for r in rows if "dx" in r]
    maxj = {ax: max([abs(j[2]) for j in jumps if j[1] == ax] or [0]) for ax in ("x", "y")}
    scales = [max(abs(r["scale"][0] - 1), abs(r["scale"][1] - 1)) for r in drag_rows]
    return {
        "drag_frames": len(drag_rows),
        "duration_s": round(t_by_i[rows[-1]["i"]] - t_by_i[rows[0]["i"]], 3) if rows else 0,
        "text": {"jumps": len(jumps), "max_jump_x_pt": maxj["x"], "max_jump_y_pt": maxj["y"],
                 "reversals": len(revs), "worst": sorted(jumps, key=lambda j: -abs(j[2]))[:8],
                 "reproduced": bool(jumps)},
        "scale": {"stretched_frames": len(stretched),
                  "stretched_share": round(len(stretched) / max(1, len(drag_rows)), 3),
                  "max_scale_dev": round(max(scales or [0]), 5),
                  "min_sharpness": min([r["sharp"] for r in sh] or [None], key=lambda v: v or 9),
                  "blur_then_sharpen": len(blur_events), "blur_events": blur_events[:12],
                  "worst": sorted(stretched, key=lambda s: -max(abs(s[1][0] - 1), abs(s[1][1] - 1)))[:8],
                  "reproduced": bool(stretched)},
        "panes": {"deviating_frames": len({d[0] for d in edge_dev}), "deviations": edge_dev[:12],
                  "max_dev_pt": max([abs(d[3] - d[4]) for d in edge_dev] or [0]),
                  "reversals": len(edge_revs), "reversal_list": edge_revs[:12],
                  "reproduced": bool(edge_dev or edge_revs)},
        "corners": {"off_frames": len({c[0] for c in corner_off}), "off": corner_off[:12],
                    "reproduced": bool(corner_off)},
        "lost": {"frames": len(lost), "list": lost[:12], "reproduced": bool(lost)},
        "strip": {"frames": len(strips), "list": strips[:12], "reproduced": bool(strips)},
        "final_size": rows[-1]["size"] if rows else None,
        "web_paint": {"frames": len(web_paint), "list": web_paint[:12]},
        "affected_frames": sum(1 for r in rows if r["affected"]),
    }


def draw_sheet(rec, frames, rows, s, anchors, ks=1):
    """sheet.png: a timeline (text movement at the field's far end, scale deviation x 1000, sharpness,
    pane-edge deviation) and the worst frames, each between its neighbours, cropped around the
    rightmost anchor (170 x 60 points, drawn 340 x 120) with its place before the drag marked in red."""
    font = ImageFont.load_default()
    W, TH = 1100, 220
    worst = []
    for lst in (s["text"]["worst"], s["scale"]["worst"], [(d[0],) for d in s["panes"]["deviations"]]):
        for item in lst:
            if item[0] not in worst:
                worst.append(item[0])
    worst = worst[:4]
    cw, ch = 340, 120
    sheet = Image.new("RGB", (W, TH + 20 + len(worst) * (ch + 22)), (24, 24, 24))
    d = ImageDraw.Draw(sheet)
    dr = [r for r in rows if "dx" in r]
    if dr:
        n = len(dr)
        series = [("text dx far end (px)", [r["dx"][-1] for r in dr], (240, 200, 80), 1),
                  ("text dy far end (px)", [r["dy"][-1] for r in dr], (240, 120, 80), 1),
                  ("scale dev x1000", [1000 * (max(r["scale"], key=lambda v: abs(v - 1)) - 1) for r in dr], (90, 180, 255), 1),
                  ("sharpness-1 x20", [20 * ((r["sharp"] or 1) - 1) for r in dr], (120, 220, 120), 1)]
        lim = max(4.0, max(abs(v) for _, vs, _, _ in series for v in vs))
        y0 = TH // 2
        d.line([(40, y0), (W - 10, y0)], fill=(80, 80, 80))
        for k, (name, vs, col, _) in enumerate(series):
            ptsl = [(40 + (W - 50) * j / max(1, n - 1), y0 - (TH / 2 - 14) * v / lim) for j, v in enumerate(vs)]
            d.line(ptsl, fill=col, width=1)
            d.text((44 + 230 * k, 4), name, fill=col, font=font)
        d.text((4, y0 - 6), "0", fill=(160, 160, 160), font=font)
        d.text((4, 16), f"+{lim:.0f}", fill=(160, 160, 160), font=font)
    ax, ay = max(anchors)  # the rightmost anchor: the largest movement of a stale frame
    byi = {f["i"]: k for k, f in enumerate(frames)}
    rmap = {r["i"]: r for r in rows}
    y = TH + 20
    for wi in worst:
        k = byi[wi]
        for j, kk in enumerate((k - 1, k, k + 1)):
            if not 0 <= kk < len(frames):
                continue
            im = Image.open(os.path.join(rec, frames[kk]["file"])).convert("RGBA")
            b = window_box(np.asarray(im))
            im = im.convert("RGB")
            box = (b[0] + (ax - 60) * ks, b[1] + (ay - 22) * ks, b[0] + (ax + 110) * ks, b[1] + (ay + 38) * ks)
            crop = im.crop(box).resize((cw, ch), Image.NEAREST)
            cd = ImageDraw.Draw(crop)
            cd.line([(120, 0), (120, ch)], fill=(255, 60, 60))  # the anchor's place before the drag
            cd.line([(0, 44), (cw, 44)], fill=(255, 60, 60))
            sheet.paste(crop, (10 + j * (cw + 10), y))
            r = rmap.get(frames[kk]["i"], {})
            cap = (f"#{frames[kk]['i']} {r.get('size')} dx {(r.get('dx') or [None])[-1]} "
                   f"scale {r.get('scale')} sharp {r.get('sharp')}")
            d.text((10 + j * (cw + 10), y + ch + 4), cap[:64], fill=(220, 220, 220), font=font)
        y += ch + 22
    sheet.save(os.path.join(rec, "sheet.png"), optimize=True)


def headline(s):
    """One line for a recording: drag frames and the three symptoms' figures."""
    t, c, p = s["text"], s["scale"], s["panes"]
    d = s.get("display") or {}
    disp = (f"{d['points'][0]}x{d['points'][1]} pt @{d['scale']:g}x {d['refresh_hz']:g} Hz"
            if d.get("points") else "display unknown")
    return (f"{'/'.join(os.path.abspath(s['rec']).split(os.sep)[-3:])} [{disp}]: "
            f"{s['drag_frames']} frames; text jumps {t['jumps']} (max x {t['max_jump_x_pt']} y {t['max_jump_y_pt']} pt, "
            f"{t['reversals']} reversals); stretched {c['stretched_frames']} ({100 * c['stretched_share']:.0f} %, "
            f"max scale dev {c['max_scale_dev']}), sharpness min {c['min_sharpness']}, blur-then-sharpen "
            f"{c['blur_then_sharpen']}; pane edges off {p['deviating_frames']} frames (max {p['max_dev_pt']} pt), "
            f"{p['reversals']} reversals; corners off {s['corners']['off_frames']} frames "
            f"({s.get('corner_patches', 0)} patches); content lost {s['lost']['frames']} frames; "
            f"strip {s.get('strip', {}).get('frames', 0)} frames; weight shift {s.get('weight', {}).get('frames', 0)} "
            f"frames (edge diff max {s.get('weight', {}).get('max_edge_diff', 0)}, flat "
            f"{s.get('weight', {}).get('max_flat_diff', 0)}); "
            f"web page painting {s.get('web_paint', {}).get('frames', 0)} frames (apart); "
            f"affected {s['affected_frames']}")


# ---------------------------------------------------------------- many drags

SYMPTOMS = ("jump", "stretch", "pane", "corner", "lost", "strip", "weight")


def drag_kind(rec):
    """A recording's drag kind: its folder name without a repetition suffix (`br-fast-07` -> `br-fast`)."""
    n = os.path.basename(os.path.abspath(rec))
    return n.rsplit("-", 1)[0] if n.rsplit("-", 1)[-1].isdigit() else n


def wilson_low(k, n, z=1.96):
    """The lower end of the 95 % Wilson interval of k successes in n trials."""
    if n == 0:
        return 0.0
    p = k / n
    d = 1 + z * z / n
    return max(0.0, (p + z * z / (2 * n) - z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))) / d)


def runs(flags):
    """The longest run of true values."""
    best = cur = 0
    for f in flags:
        cur = cur + 1 if f else 0
        best = max(best, cur)
    return best


def perm_p(flags, factor, rnd, n=2000):
    """How often a random relabelling of the factor gives an affected-rate difference at least as large
    as the observed one (two-sided permutation test)."""
    def diff(fac):
        """The affected rate with the factor less the rate without it."""
        a = [f for f, x in zip(flags, fac) if x]
        b = [f for f, x in zip(flags, fac) if not x]
        return (sum(a) / len(a) if a else 0) - (sum(b) / len(b) if b else 0)
    obs = abs(diff(factor))
    fac = list(factor)
    hits = 0
    for _ in range(n):
        rnd.shuffle(fac)
        hits += abs(diff(fac)) >= obs - 1e-12
    return (hits + 1) / (n + 1)


def aggregate(recs):
    """Rates over many drags (each recording's flicker.json): per drag kind and symptom the share of drags
    affected, the share of frames and of display time affected and the longest burst; whether affected
    frames cluster with a factor (the window size's acceleration and speed, a turn of the drag, the
    drag's first frames, a slow or late live frame, the pointer's acceleration, a frame whose size
    differs from the size the app last drew for), each with a permutation test; and the number of drags
    N of a kind that a fix must show without an affected frame, so that the baseline's rate would have
    shown in them with 99 % probability (from the lower 95 % bound of the baseline's per-drag share)."""
    import random
    data = []
    for rec in recs:
        f = os.path.join(rec, "flicker.json")
        if os.path.exists(f):
            d = json.load(open(f))
            # every measured frame, also one with no anchor fit (an empty or black frame) and a frame
            # after the drag that the weight check flagged
            data.append((drag_kind(rec), d["summary"], sorted(d["rows"], key=lambda r: r["i"])))
    out = {"drags": len(data), "kinds": {}, "factors": {}, "lags": {}}
    hz = next((s["display"]["refresh_hz"] for _, s, _ in data if s.get("display")), 60) or 60
    for kind in sorted({k for k, _, _ in data}):
        ds = [(s, rows) for k, s, rows in data if k == kind]
        row = {"drags": len(ds)}
        for sym in SYMPTOMS + ("any",):
            hit = lambda r: (sym in r["affected"]) if sym != "any" else bool(r["affected"])
            nd = sum(any(hit(r) for r in rows) for _, rows in ds)
            nf = sum(len(rows) for _, rows in ds)
            af = sum(hit(r) for _, rows in ds for r in rows)
            tot = aff = 0.0
            burst_ms = 0.0
            for _, rows in ds:
                cur = 0.0
                for a, b in zip(rows, rows[1:] + [None]):
                    dt = min(b["t"] - a["t"], 2 / hz) if b else 1 / hz
                    tot += dt
                    if hit(a):
                        aff += dt
                        cur += dt
                        burst_ms = max(burst_ms, cur * 1000)
                    else:
                        cur = 0.0
            low = wilson_low(nd, len(ds))
            n_pass = math.ceil(math.log(0.01) / math.log(1 - low)) if 0 < low < 1 else (1 if low >= 1 else None)
            row[sym] = {"drags_affected": nd, "drag_share": round(nd / len(ds), 3), "frames_affected": af,
                        "frames": nf,
                        "frame_share": round(af / max(1, nf), 3), "time_share": round(aff / max(1e-9, tot), 3),
                        "longest_burst_frames": max(runs([hit(r) for r in rows]) for _, rows in ds),
                        "longest_burst_ms": round(burst_ms, 1), "pass_bar_drags": n_pass}
        out["kinds"][kind] = row
    # the factors, over every frame of every drag
    allrows = [r for _, _, rows in data for r in rows]
    flags = [bool(r["affected"]) for r in allrows]
    def quart(vals):
        """The upper quartile of the values."""
        v = sorted(vals)
        return v[int(0.75 * (len(v) - 1))] if v else 0
    acc = [abs(r.get("dsize2", 0)) for r in allrows]
    spd = [abs(r.get("dsize", 0)) for r in allrows]
    pacc = []
    for _, _, rows in data:
        prev = None
        for k, r in enumerate(rows):
            p0 = rows[k - 1].get("pointer") if k else None
            p1 = r.get("pointer")
            v = math.dist(p0, p1) / max(1e-6, r["t"] - rows[k - 1]["t"]) if (p0 and p1 and k) else 0
            pacc.append(abs(v - prev) if prev is not None else 0)
            prev = v
    qa, qs, qp = quart(acc), quart(spd), quart(pacc)
    starts = []
    for _, _, rows in data:
        moving = [k for k, r in enumerate(rows) if r.get("dsize")]
        k0 = moving[0] if moving else 0
        starts += [k0 <= k < k0 + 10 for k in range(len(rows))]
    refresh = 1000 / hz
    factors = {
        "size acceleration in the top quarter": [a > qa and a > 0 for a in acc],
        "size speed in the top quarter": [x > qs and x > 0 for x in spd],
        "the drag turns within 2 frames": [bool(r.get("turn")) for r in allrows],
        "the drag's first 10 moving frames": starts,
        "the live frame took over one refresh": [(r.get("live_ms") or 0) > refresh for r in allrows],
        "the live frame came over 1.5 refreshes after the one before": [(r.get("live_gap_ms") or 0) > 1.5 * refresh for r in allrows],
        "pointer acceleration in the top quarter": [x > qp and x > 0 for x in pacc],
        "the window's size is not the size the app last drew for": ["drawn_vs_window" in r for r in allrows],
    }
    factors["the content and the window's frame are from different live frames"] = [
        r.get("content_lag") is not None and r.get("window_lag") is not None and r["content_lag"] != r["window_lag"]
        for r in allrows]
    from collections import Counter
    pairs = Counter((r.get("content_lag"), r.get("window_lag")) for r in allrows if "content_lag" in r)
    out["lags"] = {f"content {a} / window {b}": n for (a, b), n in pairs.most_common(10)}
    rnd = random.Random(7)
    for name, fac in factors.items():
        a = [f for f, x in zip(flags, fac) if x]
        b = [f for f, x in zip(flags, fac) if not x]
        out["factors"][name] = {"frames_with": len(a), "affected_with": round(sum(a) / len(a), 3) if a else None,
                                "affected_without": round(sum(b) / len(b), 3) if b else None,
                                "p": round(perm_p(flags, fac, rnd), 4) if a and b else None}
    return out


def print_aggregate(a):
    """The aggregate as text tables."""
    print(f"{a['drags']} drags")
    print("kind        symptom  drags affected  frame share  time share  longest burst  pass bar N")
    for kind, row in a["kinds"].items():
        for sym in SYMPTOMS + ("any",):
            x = row[sym]
            print(f"{kind:11} {sym:8} {x['drags_affected']:>3}/{row['drags']:<3} ({100 * x['drag_share']:3.0f} %)"
                  f"  {100 * x['frame_share']:9.0f} %  {100 * x['time_share']:8.0f} %"
                  f"  {x['longest_burst_frames']:4} fr {x['longest_burst_ms']:6.0f} ms  {x['pass_bar_drags']}")
    print("live frames behind the app's newest, content / window frame: frames")
    for k, n in a["lags"].items():
        print(f"  {k}: {n}")
    print("factor                                                        frames  affected with / without  p")
    for name, f in a["factors"].items():
        print(f"{name:61} {f['frames_with']:6}  {f['affected_with']} / {f['affected_without']}  {f['p']}")


# ---------------------------------------------------------------- the self-test

def synth_frame(w, h, text_dx=0, text_dy=0, side=200, page_line=None):
    """A synthetic window w x h on a magenta canvas: a side bar of the given width with its edge, a
    tab row, lines of code-like text (at a fixed x, as the editor's text) and a status bar; with
    `page_line` a vertical rule at that x, as a web page draws inside itself."""
    rnd = __import__("random").Random(7)
    font = ImageFont.load_default()
    win = Image.new("RGB", (w, h), (30, 30, 32))
    d = ImageDraw.Draw(win)
    d.rectangle([0, 0, side - 1, h], fill=(48, 48, 52))
    d.line([(side, 0), (side, h)], fill=(110, 110, 110), width=1)
    d.rectangle([side + 1, 0, w, 28], fill=(40, 40, 44))
    d.text((side + 12, 8), "Demo.lean", fill=(220, 220, 220), font=font)
    for k in range(18):
        s = "".join(rnd.choice("abcdefghijklmnop qrstuvw:=()[]{}") for _ in range(rnd.randint(20, 60)))
        d.text((240 + text_dx, 44 + 18 * k + text_dy), s, fill=(210, 210, 200), font=font)
        d.text((14, 44 + 18 * k), s[:14], fill=(190, 190, 190), font=font)
    if page_line is not None:
        d.line([(page_line, 40), (page_line, h - 30)], fill=(150, 150, 150), width=1)
    d.text((w - 76, 8), "[=] [|] [x]", fill=(220, 220, 220), font=font)
    d.rectangle([0, h - 22, w, h], fill=(0, 110, 190))
    d.text((10, h - 17), "IDEiL  (x) 0  /!\\ 0  Demo", fill=(240, 240, 240), font=font)
    canvas = Image.new("RGB", (w + 240, h + 120), (255, 0, 255))
    canvas.paste(win, (40, 40))
    return canvas


def synth_rec(folder, fault=None, k=None, scale=1):
    """A synthetic right-edge drag (600 -> 760 -> 600 points wide, 8 a frame) in folder, with one
    planted fault at frame number k: 'jump' (the text 3 points right and 2 down), 'stretch' (the next
    size's frame shown at this size), 'pane' (the side bar edge 4 points out), 'crop' (the next size's
    frame shown at this size pinned to the top-left, its right part cut off) or 'lost' (an empty
    window), 'black' (a black window), 'strip' (the right 30 % of the window below the title row and
    above the status bar black), 'weight' (frame k, at the final size after the drag, with its
    mid-tones 14 levels brighter) or 'webline' (a web page's vertical rule inside the page 4 points
    off at frame k; the recording's scenario is `web`); a trace.txt with the honest layout of every
    size; with scale 2 the frames are stored at twice the size, as a Retina display records them, with
    a display_config saying so."""
    widths = [600] * 3 + list(range(608, 768, 8)) + list(range(752, 592, -8)) + [600] * 3
    h = 420
    os.makedirs(folder, exist_ok=True)
    rows, tr = [], []
    line = 500 if fault == "webline" else None
    for n, w in enumerate(widths, 1):
        if fault == "webline":
            im = synth_frame(w, h, page_line=line + (4 if n == k else 0))
        elif fault == "black" and n == k:
            im = Image.new("RGB", (w + 240, h + 120), (255, 0, 255))
            im.paste(Image.new("RGB", (w, h), (0, 0, 0)), (40, 40))
        elif fault == "strip" and n == k:
            im = synth_frame(w, h)
            ImageDraw.Draw(im).rectangle([40 + int(0.7 * w), 40 + 30, 40 + w - 1, 40 + h - 23], fill=(0, 0, 0))
        elif fault == "weight" and n == k:
            a = np.asarray(synth_frame(w, h)).astype(np.int16)
            g = a.max(2)
            mid = (g >= 48) & (g < 128)
            a[mid] = np.minimum(a[mid] + 14, 255)
            im = Image.fromarray(a.astype(np.uint8))
        elif fault == "jump" and n == k:
            im = synth_frame(w, h, text_dx=3, text_dy=2)
        elif fault == "stretch" and n == k:
            nxt = widths[n] if n < len(widths) else w
            big = synth_frame(nxt, h).crop((40, 40, 40 + nxt, 40 + h)).resize((w, h), Image.BILINEAR)
            im = Image.new("RGB", (w + 240, h + 120), (255, 0, 255))
            im.paste(big, (40, 40))
        elif fault == "pane" and n == k:
            im = synth_frame(w, h, side=204)
        elif fault == "crop" and n == k:
            nxt = widths[n] if n < len(widths) else w
            im = Image.new("RGB", (w + 240, h + 120), (255, 0, 255))
            im.paste(synth_frame(nxt, h).crop((40, 40, 40 + w, 40 + h)), (40, 40))
        elif fault == "lost" and n == k:
            im = Image.new("RGB", (w + 240, h + 120), (255, 0, 255))
            im.paste(Image.new("RGB", (w, h), (30, 30, 32)), (40, 40))
        else:
            im = synth_frame(w, h)
        full = Image.new("RGB", (1000, h + 120), (255, 0, 255))
        full.paste(im, (0, 0))
        name = f"f{n:05d}.png"
        if scale != 1:
            full = full.resize((full.size[0] * scale, full.size[1] * scale), Image.NEAREST)
        full.save(os.path.join(folder, name))
        rows.append({"i": n, "file": name, "t": n / 120, "written": True})
        tr.append(f"ft v=1 n={n} k=live win={w}x{h} tx=240 ed=200:{w - 200} side=200 gw={w - 202}")
    cfg = {"pixels": [1000 * scale, 540 * scale], "points": [1000, 540], "scale": scale, "refresh_hz": 120}
    json.dump({"mode": "display", "scale": scale, "display_config": cfg, "frames": rows},
              open(os.path.join(folder, "frames.json"), "w"))
    open(os.path.join(folder, "trace.txt"), "w").write("\n".join(tr) + "\n")
    if fault == "webline":
        open(os.path.join(folder, "drag.txt"), "w").write("drag synth scenario=web\n")


def self_test():
    """Planted faults of each kind are caught at their frame; the clean drag shows none."""
    bad = 0
    with tempfile.TemporaryDirectory(prefix="ideil-flicker-selftest.") as tmp:
        cases = [("clean", None, None, 1), ("jump", "jump", 12, 1), ("stretch", "stretch", 15, 1),
                 ("pane", "pane", 18, 1), ("crop", "corner", 9, 1), ("lost", "lost", 14, 1),
                 ("black", "black", 16, 1), ("strip", "strip", 11, 1), ("weight", "weight", 45, 1),
                 ("webline", "webline", 20, 1), ("jump at a backing scale of 2", "jump", 12, 2),
                 ("strip at a backing scale of 2", "strip", 11, 2)]
        for name, fault, k, scale in cases:
            folder = os.path.join(tmp, name.replace(" ", "-"))
            synth_rec(folder, {"corner": "crop"}.get(fault, fault), k, scale)
            s = measure(folder)
            t, c, p = s["text"], s["scale"], s["panes"]
            got = {"jump": t["reproduced"] and t["reversals"] > 0,
                   "stretch": c["reproduced"] and c["blur_then_sharpen"] > 0,
                   "pane": p["reproduced"] and p["reversals"] > 0,
                   "corner": s["corners"]["reproduced"], "lost": s["lost"]["reproduced"],
                   "strip": s["strip"]["reproduced"], "weight": s["weight"]["reproduced"]}
            at = {"jump": [j[0] for j in t["worst"]], "stretch": [w[0] for w in c["worst"]],
                  "pane": [d[0] for d in p["deviations"]] + [r[0] for r in p["reversal_list"]],
                  "corner": [c[0] for c in s["corners"]["off"]], "lost": s["lost"]["list"],
                  "strip": [x[0] for x in s["strip"]["list"]], "weight": s["weight"]["list"]}
            # the aggregate counts every affected frame the summary counts, also one with no anchor fit
            agg = aggregate([folder])["kinds"]
            agg_hit = {sym: sum(v[sym]["drags_affected"] for v in agg.values()) for sym in SYMPTOMS}
            agg_ok = sum(v["any"]["frames_affected"] for v in agg.values()) == s["affected_frames"]
            # a stretched frame also moves the text and the edges (that is what the user sees); a text
            # jump or a pane jitter alone must not be taken for anything else
            if fault is None:
                ok = not any(got.values()) and s["corner_patches"] >= 2
            elif fault == "lost":  # an empty frame: nothing to follow, so only the loss is judged
                ok = got[fault] and k in at[fault]
            elif fault == "black":  # a black window: lost and a strip at every edge, both counted
                ok = got["lost"] and got["strip"] and k in at["lost"] and agg_hit["lost"] and agg_hit["strip"]
            elif fault == "webline":  # the page's own rule: painting apart, never a pane edge
                ok = not any(got.values()) and bool({k, k + 1} & set(s["web_paint"]["list"]))
            elif fault == "stretch":
                ok = got[fault] and k in at[fault]
            else:
                ok = got[fault] and k in at[fault] and not any(v for f, v in got.items() if f != fault)
            if scale != 1 and fault == "jump":  # the planted 3 points must read as 3 points, not 6 pixels
                ok = ok and abs(t["max_jump_x_pt"] - 3) < 0.5 and s["display"]["scale"] == 2
            if scale != 1 and fault == "strip":  # the planted band is measured in points
                ok = ok and s["display"]["scale"] == 2
            ok = ok and agg_ok
            print(f"self-test {name}: {'PASS' if ok else 'FAIL'}  {headline(s)}")
            bad += not ok
    print("flicker_measure self-test: " + ("PASS" if bad == 0 else f"FAIL ({bad})"))
    return 1 if bad else 0


def main(argv):
    """The command line (see the module docstring)."""
    if argv[:1] == ["--self-test"]:
        return self_test()
    if argv[:1] == ["--aggregate"]:
        recs = [a for a in argv[1:] if not a.startswith("--")]
        configs = {json.dumps(display_of(r.rstrip("/")), sort_keys=True) for r in recs}
        if len(configs) > 1 and "--mixed-displays" not in argv:
            print("flicker_measure: these recordings were taken on different display configurations; "
                  "aggregate them apart, or pass --mixed-displays")
            return 2
        a = aggregate([r.rstrip("/") for r in recs])
        print(json.dumps(a, indent=1) if "--json" in argv else "", end="")
        if "--json" not in argv:
            print_aggregate(a)
        return 0
    sheet = "--sheet" in argv
    as_json = "--json" in argv
    recs = [a for a in argv if not a.startswith("--")]
    if not recs:
        print(__doc__.split("\n\n")[1])
        return 2
    configs = {json.dumps(display_of(r.rstrip("/")), sort_keys=True) for r in recs}
    if len(configs) > 1 and "--mixed-displays" not in argv:
        print("flicker_measure: these recordings were taken on different display configurations "
              f"({' / '.join(sorted(configs))}); measure them apart, or pass --mixed-displays")
        return 2
    rc = 0
    for rec in recs:
        try:
            s = measure(rec.rstrip("/"), sheet=sheet)
        except (ValueError, OSError, KeyError) as e:
            print(f"{rec}: not measured ({e})")
            rc = 1
            continue
        print(json.dumps(s, indent=1) if as_json else headline(s))
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
