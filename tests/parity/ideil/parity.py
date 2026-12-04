#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""IDEiL's side of the parity metrics (M1-M12, defined in docs/measurements/vscode-parity.md): reads one run
directory written by scripts/parity.sh and turns it into one JSON and one Markdown table, each figure beside
VS Code's recorded number (the same file) and its target; then the gate.

    python3 -I tests/parity/ideil/parity.py collect <run-dir>      writes <run-dir>/parity.json and PARITY.md
    python3 -I tests/parity/ideil/parity.py gate <run-dir>         exit 1 when a failing row fails
    python3 -I tests/parity/ideil/parity.py series <run-dir>...    one line per row over several runs
    python3 -I tests/parity/ideil/parity.py tree <pid> <secs> <out>  memory and CPU of a process tree (M8, M9)
    python3 -I tests/parity/ideil/parity.py --selftest

The run directory (scripts/parity.sh): feel/<scenario>.json (scripts/trace-stats.py on the frame trace of
tests/parity/ideil/feel.sh's scenarios) and feel/idle-*.cpu; launch/launch-<k>.log (M4); big/big.log
(M6); rok/rok.log and rok.mem (M5, M7, M8, M9 with a Lean file); m7/m7.log (M7 alone, when rok/rok.log is not
there); m10/goals.txt and m10/type-{idle,burn}.json
(M10); m11/elab.txt (scripts/elab-parity.sh --server, M11); meta.json (commit, binary, load averages, and
`parts`: the parts of the runner that ran, from its `--only` and the project copies it was given).

Each row has a mode: `fail` rows fail the gate when IDEiL misses the target or the probe produced nothing;
`report` rows are shown and never fail it; `not run` rows belong to a part of the runner that did not run (not
selected with `--only`, or without its project copy), so they neither pass nor fail (a run directory without
`parts` in its meta.json counts every part as run). A part that was selected but could not start (its binary
refused by the stale-binary guard, its script without a log) is listed in meta.json's `refused` (part -> reason):
its rows are `refused`, shown as NOT RUN with the reason, counted apart from the not selected ones, and each one
fails the gate. A metric becomes `fail` once it has passed with margin in
five consecutive runs on this machine (docs/design/vscode-parity.md); MODES below is the one place that says
which.

Latencies from scripted steps (M5, M6, M7) are read from the frame trace: a step that injects input runs at the
start of the first frame drawn after the step's stderr marker line (an `expect ok` or a `probe` line), so the
input's time is that frame's ft.t0; an `expect` is satisfied by the frame drawn before its `expect ok` line, so
the effect was on screen at that frame's swap (its ftc.s). While steps remain the loop draws every refresh, so
both ends are exact to a frame.
Python, not Lean: a test tool that reads logs and figures from outside the app, like scripts/trace-stats.py.
"""
import json
import os
import statistics
import subprocess
import sys
import tempfile
import time

# VS Code's numbers, docs/measurements/vscode-parity.md (pinned VS Code 1.145.3, lean4 0.0.241, this Mac).
VSCODE = {
    "m1_rate": 117.4, "m1_one": 97.8, "m1_tx": 0, "m1_side_ed": 220,
    "m2_notch": 50.0, "m2_precise": 12.8, "m2_rate": 120.0, "m2_lat": 15.8,
    "m3_med": 5.3, "m3_p95": 10.9, "m4": 800.0, "m5_text": 38.0, "m5_diag": 7800.0, "m5_diag_first": 16000.0,
    "m6_open": 113.0, "m6_key_p95": 11.6, "m6_far_cend": 12.0, "m6_far_goline": 9.0, "m7": 91.0, "m8_lean": 5158.0, "m8_feel": 3478.0,
    "m9_lean": 1.7, "m9_feel": 7.1,
}

# Which rows fail the gate (`fail`) and which are reported only (`report`); a row not named is `report`.
# M1's text-x row fails the gate since the point layout landed (0 points in eight runs); its pacing rows follow
# the machine's load and its side bar row has run three times, so they stay reported. See the decision files.
MODES = {
    "M1 text x": "fail",
    "M2 notch": "fail", "M2 burst": "fail", "M2 precise": "fail", "M2 posted": "fail", "M2 monotone": "fail",
    "M2 trace": "fail",
    # M7 since the goals are asked for on every tick (docs/design/lean-features.md): at most VS Code's
    # median; failing only in a run that opened the project (`--rok`, `--only m7`), reported "not run" otherwise
    "M7 goals": "fail",
}


def load(path):
    """The JSON at `path`, or None when it is missing or unreadable."""
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def get(d, *keys):
    """d[k0][k1]... or None when any step is missing."""
    for k in keys:
        if not isinstance(d, dict) or k not in d:
            return None
        d = d[k]
    return d


def pct(xs, q):
    """The q-quantile (0..1) of xs by the nearest-rank rule; None for no values."""
    if not xs:
        return None
    s = sorted(xs)
    return s[min(len(s) - 1, max(0, int(round(q * len(s) + 0.5)) - 1))]


def kv(words):
    """`key=value` words as a dict."""
    d = {}
    for w in words:
        k, sep, v = w.partition("=")
        if sep:
            d[k] = v
    return d


def num(d, k):
    """d[k] as an int (0 when missing or not a number)."""
    try:
        return int(float(d.get(k, 0)))
    except ValueError:
        return 0


def read_log(path):
    """A GUI log as a list of items in order: ("ft", dict, swap_ns) for drawn frames (the swap from the ftc line
    before it, else the frame's te), ("line", text) for every other line. None when the file is missing."""
    try:
        with open(path, errors="replace") as f:
            lines = f.read().splitlines()
    except OSError:
        return None
    out, last_ftc = [], None
    for ln in lines:
        parts = ln.split()
        tag = parts[0] if parts else ""
        if tag == "ftc":
            last_ftc = kv(parts[1:])
        elif tag == "ft":
            d = kv(parts[1:])
            swap = num(last_ftc, "s") if last_ftc and d.get("k") == "main" else num(d, "te")
            out.append(("ft", d, swap or num(d, "te")))
            last_ftc = None
        elif tag not in ("fwh", "ft-clock"):
            out.append(("line", ln))
    return out


def find_line(items, pat, start=0):
    """The index of the first line item at or after `start` containing `pat`; None when there is none."""
    for i in range(start, len(items)):
        if items[i][0] == "line" and pat in items[i][1]:
            return i
    return None


def frame_after(items, i):
    """The first frame item after index i, or None."""
    for j in range(i + 1, len(items)):
        if items[j][0] == "ft":
            return items[j]
    return None


def frame_before(items, i):
    """The last frame item before index i, or None."""
    for j in range(i - 1, -1, -1):
        if items[j][0] == "ft":
            return items[j]
    return None


def step_latency(items, start_pat, end_pat, start=0):
    """(ms, index of the end line): from the frame that ran the steps after the first line containing
    `start_pat` (its t0) to the swap of the frame before the next line containing `end_pat`; (None, None) when
    either is missing."""
    a = find_line(items, start_pat, start)
    if a is None:
        return None, None
    b = find_line(items, end_pat, a + 1)
    if b is None:
        return None, None
    fa, fb = frame_after(items, a), frame_before(items, b)
    if not fa or not fb or fb[2] < num(fa[1], "t0"):
        return None, b
    return round((fb[2] - num(fa[1], "t0")) / 1e6, 2), b


def stats(xs):
    """n, median, p95, max of a list of numbers (rounded), or None for an empty list."""
    if not xs:
        return None
    return {"n": len(xs), "median": round(statistics.median(xs), 2), "p95": round(pct(xs, 0.95), 2),
            "max": round(max(xs), 2)}


def cpu_percent(path):
    """The percent of a core from a `.cpu` sample line (`... percent=<x> ...`), or None."""
    try:
        with open(path) as f:
            return float(kv(f.read().split()).get("percent"))
    except (OSError, TypeError, ValueError):
        return None


def row(rows, metric, figure, ideil, vscode=None, target=None, op=None, unit="", note=""):
    """Append one table row; `pass` is the comparison `ideil op target` (None when either is missing)."""
    ok = None
    if ideil is not None and target is not None and op:
        ok = {"<=": ideil <= target, ">=": ideil >= target, "==": ideil == target}[op]
    key = metric + " " + figure.split(":")[0] if ":" in figure else metric
    rows.append({"metric": metric, "key": key, "figure": figure, "ideil": ideil, "vscode": vscode,
                 "target": target, "op": op, "unit": unit, "pass": ok, "mode": MODES.get(key, "report"),
                 "note": note})


M1_SAMPLES = 5  # the fewest track samples (one per 100 points of a 1500 -> 600 shrink) the text-x row judges


def m1(rows, d):
    """M1: live-resize pacing and the layout during a shrink (the resize scenarios)."""
    for sc in ("resize-c5", "resize-c200"):
        j = load(os.path.join(d, "feel", sc + ".json"))
        rate, one = get(j, "resize", "pacing", "rate"), get(j, "resize", "pacing", "one_refresh")
        cap = sc.replace("resize-", "caret ")
        hz = get(j, "refresh_hz") or 120  # the display's rate the run paced to (trace-stats)
        row(rows, "M1", "rate: live frames/s, " + cap, rate, VSCODE["m1_rate"], round(0.75 * hz), ">=", "/s",
            "floor three quarters of the display's %g Hz (VS Code's rate, at 120 Hz, is the goal)" % hz)
        row(rows, "M1", "one refresh: live frames one refresh apart, " + cap, one, VSCODE["m1_one"], 70, ">=",
            "%", "floor 70 %")
        track = get(j, "resize", "track") or []
        ch = get(j, "resize", "side_changes") or []
        edw = int(ch[0]["editor_w"][0]) if ch else None
        # the samples before the side bar first changes, which must span the shrink: at least M1_SAMPLES of them,
        # and a side bar that changed only once the editor groups were at 220 points (the side bar row met);
        # otherwise the figure is missing, which fails the gate
        side0 = track[0]["side"] if track else None
        n = next((i for i, t in enumerate(track) if t["side"] != side0), len(track))
        xs = [int(t["content_x"]) for t in track[:n]]
        short = len(xs) < M1_SAMPLES or (edw is not None and edw > 220)
        row(rows, "M1", "text x: document column 0 moves while the side bar keeps its width, " + cap,
            None if short else max(xs) - min(xs), VSCODE["m1_tx"], 0, "<=", "pt",
            ("not judged: %d samples before the side bar changed (at least %d), the side bar changed at %s pt"
             % (len(xs), M1_SAMPLES, edw)) if short and j else "")
        row(rows, "M1", "side bar: editor groups' width when the side bar first changes, " + cap, edw,
            VSCODE["m1_side_ed"], 220, "<=", "pt", "none: it never changed (met)" if j and not ch else "")
        if j and not ch:
            # the side bar kept its width through the whole shrink: the target (it changes only once the
            # editor is at 220 points) is met
            rows[-1]["pass"] = True


def m2(rows, d):
    """M2: wheel distance per notch and per precise point, events kept, rate while moving, monotone."""
    notch, burst = load(os.path.join(d, "feel", "wheel-notch.json")), load(os.path.join(d, "feel", "wheel-burst.json"))
    prec, stream = load(os.path.join(d, "feel", "wheel-precise.json")), load(os.path.join(d, "feel", "wheel-stream.json"))
    tps = get(notch, "wheel", "travel_per_step")
    row(rows, "M2", "notch: points per notch, 40 notches 30 ms apart", tps, VSCODE["m2_notch"], None, None, "pt")
    rows[-1]["pass"] = None if tps is None else abs(tps - 50) <= 1
    tps = get(burst, "wheel", "travel_per_step")
    row(rows, "M2", "burst: points per notch, 4 x 5 notches in one frame", tps, VSCODE["m2_notch"], None, None, "pt")
    rows[-1]["pass"] = None if tps is None else abs(tps - 50) <= 1
    tps = get(prec, "wheel", "travel_per_step")
    row(rows, "M2", "precise: points per scroll step (0.1 a point; 12.5 = 1.25 a point)", tps, VSCODE["m2_precise"],
        None, None, "pt", "trackpad factor 1.25")
    rows[-1]["pass"] = None if tps is None else abs(tps - 12.5) <= 0.1
    kept = None
    if all(x is not None for x in (notch, burst, prec)):
        kept = all(get(j, "wheel", "posted") == get(j, "wheel", "delivered") and get(j, "wheel", "posted")
                   for j in (notch, burst, prec))
    row(rows, "M2", "posted: every scroll event of the window reaches the reducer", kept, True, True, "==")
    mono = None if stream is None or notch is None else bool(get(stream, "wheel", "monotone")) and \
        bool(get(notch, "wheel", "monotone"))
    row(rows, "M2", "monotone: offsets monotone per gesture", mono, None, True, "==")
    # the same recorded trackpad trace posted 8 ms apart (120 Hz) and 16.7 ms apart (60 Hz): the distance
    # does not depend on the rate
    t120 = get(load(os.path.join(d, "feel", "wheel-trackpad.json")), "wheel", "travel_pt")
    t60 = get(load(os.path.join(d, "feel", "wheel-trackpad-60.json")), "wheel", "travel_pt")
    dev = round(abs(t60 - t120) * 100 / t120, 2) if t60 is not None and t120 else None
    row(rows, "M2", "trace: a trackpad trace at 60 Hz against 120 Hz, distance off by", dev, None, 5, "<=", "%")
    rate = get(stream, "wheel", "moving", "rate")
    hz = get(stream, "refresh_hz") or 120  # the display's rate the run paced to (trace-stats)
    row(rows, "M2", "rate: frames/s while a 120 Hz notch stream scrolls", rate, VSCODE["m2_rate"],
        round(110 * hz / 120), ">=", "/s", "floor 11/12 of the display's %g Hz" % hz)
    lat = get(stream, "latency", "input_to_swap_woken", "median")
    row(rows, "M2", "latency: wheel event to swap (woken frames), median", lat, VSCODE["m2_lat"], None, None, "ms",
        "reported only")


M3_KEYS = (("type", ""),)  # the keystroke scenario's runs: (feel scenario, the setting the row names)


def m3(rows, d):
    """M3: keystroke to swap (40 keys 60 ms apart, as VS Code's figure and the plan define it), once per setting of
    M3_KEYS; then input to swap through the window's input path (40 taps woken from idle)."""
    for sc, setting in M3_KEYS:
        k = get(load(os.path.join(d, "feel", sc + ".json")), "latency", "scripted_step_to_swap")
        n = get(k, "n")
        note = "40 keys 60 ms apart (a scripted key: step start to swap); n %s" % n if n else "probe missing: no feel/%s.json" % sc
        row(rows, "M3", "keys p95: keystroke to swap%s" % setting, get(k, "p95"), VSCODE["m3_p95"], 12, "<=", "ms", note)
        row(rows, "M3", "keys median: keystroke to swap%s" % setting, get(k, "median"), VSCODE["m3_med"],
            VSCODE["m3_med"], "<=", "ms")
    j = load(os.path.join(d, "feel", "taps-long.json"))
    w = get(j, "latency", "input_to_swap_woken")
    n = get(w, "n")
    row(rows, "M3", "p95: input to swap, exact (the input woke the idle loop)", get(w, "p95"), VSCODE["m3_p95"],
        12, "<=", "ms", "n %s" % n if n else "")
    row(rows, "M3", "median: input to swap, exact", get(w, "median"), VSCODE["m3_med"], VSCODE["m3_med"], "<=", "ms")


def m4(rows, d):
    """M4: the process's exec to the first frame's swap (hidden instance, the launch's stamp)."""
    xs = []
    logs = stamped = 0
    for k in range(1, 10):
        items = read_log(os.path.join(d, "launch", "launch-%d.log" % k))
        if items is None:
            break
        logs += 1
        t = next((kv(x[1].split()[1:]).get("t") for x in items if x[0] == "line" and x[1].startswith("parity-launch ")), None)
        f = next((x for x in items if x[0] == "ft" and x[1].get("k") == "main"), None)
        stamped += 1 if t else 0
        if t and f:
            xs.append((f[2] - int(t)) / 1e6)
    s = stats(xs)
    # a row without a figure says why: the launches were not run (no log), or ran without the stamp or a frame
    if xs:
        note = "n %d; hidden instance; VS Code: process start to first contentful paint" % len(xs)
    elif logs == 0:
        note = "probe missing: no launch/launch-1.log (the launch part did not run in this run directory)"
    elif stamped == 0:
        note = "probe missing: %d launch log(s) without a `parity-launch` stamp line" % logs
    else:
        note = "probe missing: %d launch log(s) stamped, none with a main frame trace line" % logs
    row(rows, "M4", "launch: exec to the first frame's swap, median", get(s, "median"), VSCODE["m4"], VSCODE["m4"],
        "<=", "ms", note)


def m6(rows, d):
    """M6: the 500,001-line file: Go to File Enter to its text, and keystroke work at its end."""
    items = read_log(os.path.join(d, "big", "big.log"))
    if items is None:
        for f in ("open: Go to File Enter to the text drawn", "key work: step start to the work's end, p95"):
            row(rows, "M6", f, None, note="probe missing: no big/big.log")
        return
    # from the Enter (the `probe file` step right before it), as VS Code's figure starts at Enter
    ms, b = step_latency(items, "probe file", "expect ok: tab = big500k.lean")
    row(rows, "M6", "open: Go to File Enter to the text drawn", ms, VSCODE["m6_open"], 1000, "<=", "ms")
    work = []
    if b is not None:
        start = find_line(items, "probe cursor", b)
        # up to the far jumps' Go to File (their opens are not keystrokes)
        stop = find_line(items, "expect ok: overlay ~ pick", start) if start is not None else None
        for x in items[(start or len(items)):(stop or len(items))]:
            if x[0] == "ft" and num(x[1], "ev") > 0 and x[1].get("k") == "main":
                work.append((num(x[1], "tl") - num(x[1], "t0")) / 1e6)
    s = stats(work)
    row(rows, "M6", "key work: step start to the frame handed to the backend, p95", get(s, "p95"), None, 8, "<=",
        "ms", "n %d; VS Code key to swap p95 %s ms" % (len(work), VSCODE["m6_key_p95"]) if work else "")
    far_jumps(rows, items)


def m6_decls(rows, d):
    """M6 on the file of 500,001 declarations (the side bar's OUTLINE section, the breadcrumbs and the current
    symbol show): the keystroke work at its start, its middle and its end (the frames with input between each
    `probe cursor` and the next `probe lines`), and the Go to Line far jump's slowest frame."""
    items = read_log(os.path.join(d, "big", "decls.log"))
    places = ("start", "middle", "end")
    if items is None:
        for w in places:
            row(rows, "M6", "declarations, key work at the %s: p95" % w, None,
                note="probe missing: no big/decls.log")
        return
    at = 0
    for w in places:
        a = find_line(items, "probe cursor", at)
        z = find_line(items, "probe lines", a) if a is not None else None
        work = []
        if a is not None and z is not None:
            for x in items[a + 1:z]:
                if x[0] == "ft" and num(x[1], "ev") > 0 and x[1].get("k") == "main":
                    work.append((num(x[1], "tl") - num(x[1], "t0")) / 1e6)
            at = z + 1
        s = stats(work)
        row(rows, "M6", "declarations, key work at the %s: p95" % w, get(s, "p95"), None, 8, "<=", "ms",
            "n %d; median %s ms; recovery copies on" % (len(work), fmt(get(s, "median"))) if work
            else "probe missing: no keys in big/decls.log")
    work, swap = far_jump_frame(items, "probe tab", "expect ok: cursor = 375000:1")
    row(rows, "M6", "declarations, far jump, Go to Line: the slowest frame's work",
        None if work is None else round(work, 2), VSCODE.get("m6_far_goline"), 8.3, "<=", "ms",
        ("its input to swap %.1f ms" % swap) if swap is not None else "probe missing: no far-jump frame")


def far_jump_frame(items, start_pat, end_pat, nth=1):
    """(work ms, input to swap ms) of the slowest main frame with input between the nth line containing `start_pat`
    and the next line containing `end_pat` (the log's end when `end_pat` is None): the jump's frame, wherever the
    step's input lands (Go to Line moves the view while its number is typed); (None, None) when there is none."""
    i, at = None, 0
    for _ in range(nth):
        i = find_line(items, start_pat, at)
        if i is None:
            return None, None
        at = i + 1
    j = find_line(items, end_pat, i + 1) if end_pat else None
    best = None
    for x in items[i + 1:(j if j is not None else len(items))]:
        if x[0] == "ft" and num(x[1], "ev") > 0 and x[1].get("k") == "main":
            w = (num(x[1], "tl") - num(x[1], "t0")) / 1e6
            if best is None or w > best[0]:
                best = (w, (x[2] - num(x[1], "t0")) / 1e6)
    return best if best else (None, None)


def far_jumps(rows, items):
    """M6's far jumps in fresh copies of the 500,001-line file : C-End, Go to Line, the scroll bar's thumb
    dragged to the end; the slowest frame's work (step start to the frame handed to the backend) against a fixed
    budget of 8.3 ms (one refresh at 120 Hz, on any display)."""
    for label, a, z, nth, vs in (
            ("C-End", "probe lines", "probe cursor", 1, "m6_far_cend"),
            ("Go to Line", "expect ok: tab = big500k-b.lean", "expect ok: cursor = 375000:1", 1, "m6_far_goline"),
            ("scroll-bar thumb to the end", "probe tab", None, 2, "m6_far_thumb")):
        work, swap = far_jump_frame(items, a, z, nth)
        row(rows, "M6", "far jump, %s: the slowest frame's work" % label, None if work is None else round(work, 2),
            VSCODE.get(vs), 8.3, "<=", "ms",
            ("its input to swap %.1f ms; VS Code: input to the first frame showing the lines" % swap)
            if swap is not None else "probe missing: no far-jump frame in big/big.log")


def goal_parts(items, a, b):
    """The parts of one cursor move between line items a and b, from the bridge's `fgo` lines (IDEIL_GUI_TRACE=1):
    (move to the request, the engine's answer, the answer to the swap) in ms, or None when the trace has none."""
    fa, fb = frame_after(items, a), frame_before(items, b)
    req = ans = None
    for x in items[a + 1:b]:
        if x[0] == "line" and x[1].startswith("fgo "):
            d = kv(x[1].split()[1:])
            if d.get("k") == "req" and req is None:
                req = num(d, "t")
            elif d.get("k") == "ans" and req is not None:
                ans = num(d, "t")
    if not fa or not fb or req is None or ans is None:
        return None
    t0 = num(fa[1], "t0")
    return ((req - t0) / 1e6, (ans - req) / 1e6, (fb[2] - ans) / 1e6)


def m7(rows, items):
    """M7: the cursor moves (a `probe line` and its key) to the frame drawn before the next `expect ok: goals`;
    the note splits them into the wait before the request, the engine and the way to the screen."""
    lat, parts, i = [], [], 0
    while True:
        ms, b = step_latency(items, "probe line", "expect ok: goals", i)
        if b is None:
            break
        if ms is not None:
            lat.append(ms)
            p = goal_parts(items, find_line(items, "probe line", i), b)
            if p:
                parts.append(p)
        i = b + 1
    s = stats(lat)
    note = "n %d, p95 %s" % (len(lat), get(s, "p95")) if lat else ""
    if parts:
        wait = [p[0] for p in parts]
        med = [round(statistics.median([p[k] for p in parts]), 1) for k in (1, 2)]
        note += "; move to request %.1f-%.1f ms, engine median %s ms, answer to swap median %s ms" % (
            min(wait), max(wait), med[0], med[1])
    row(rows, "M7", "goals: cursor move to the goals drawn, median", get(s, "median"), VSCODE["m7"], VSCODE["m7"],
        "<=", "ms", note)


def m5m7m8(rows, d):
    """M5, M7, M8 and M9 with a Lean file (a copy of the Rokicki project, PartialSums.lean); M7 alone from
    m7/m7.log when the rok part did not run."""
    items = read_log(os.path.join(d, "rok", "rok.log"))
    why = "probe missing: no project copy (parity.sh --rok)"
    if items is None:
        for m, f in (("M5", "text: Go to File Enter to the text drawn"),
                     ("M5", "elaboration, the first open: Enter to the end"),
                     ("M5", "elaboration, a later open (the tab closed between)")):
            row(rows, m, f, None, note=why)
        alone = read_log(os.path.join(d, "m7", "m7.log"))
        if alone is not None:
            m7(rows, alone)
        else:
            row(rows, "M7", "goals: cursor move to the goals drawn, median", None,
                note="not run (no project: parity.sh --rok or --only m7)")
            rows[-1]["mode"] = "report"  # the gate fails a missing figure only where the probe ran
        for m, f in (("M8", "memory: GUI and workers"), ("M9", "idle CPU with the file checked")):
            row(rows, m, f, None, note=why)
        return
    # from the Enter (the `probe file` step right before it), as VS Code's figures start at Enter
    ms, _ = step_latency(items, "probe file", "expect ok: tab = PartialSums.lean")
    row(rows, "M5", "text: Go to File Enter to the text drawn", ms, VSCODE["m5_text"], VSCODE["m5_text"], "<=", "ms")
    ms, end = step_latency(items, "probe file", "expect ok: progress = idle")
    row(rows, "M5", "elaboration, the first open: Enter to the end of elaboration (no progress line)", ms,
        VSCODE["m5_diag_first"], round(VSCODE["m5_diag_first"] * 1.1), "<=", "ms",
        "within 10 % of VS Code's first open")
    # the later open: the tab closed, the file opened again (the second `probe file`)
    second = find_line(items, "probe file", end + 1) if end is not None else None
    ms2 = step_latency(items, "probe file", "expect ok: progress = idle", second)[0] if second is not None else None
    row(rows, "M5", "elaboration, a later open (the tab closed between): Enter to the end of elaboration", ms2,
        VSCODE["m5_diag"], round(VSCODE["m5_diag"] * 1.1), "<=", "ms",
        "within 10 % of VS Code's later opens" if ms2 is not None else "probe missing: no second open in rok.log")
    m7(rows, items)
    mem = load(os.path.join(d, "rok", "rok.mem"))
    row(rows, "M8", "memory: GUI and workers, PartialSums.lean checked, infoview open (RSS sum)", get(mem, "total_mb"),
        VSCODE["m8_lean"], VSCODE["m8_lean"], "<=", "MB",
        "; ".join("%s %s" % (k, v) for k, v in (get(mem, "by_name") or {}).items()))
    row(rows, "M9", "idle CPU with the file checked (GUI and workers)", get(mem, "cpu_percent"),
        VSCODE["m9_lean"], 1.0, "<=", "%", "inside an idle step")


def m9(rows, d):
    """M9: idle CPU of the GUI process inside an idle step, against no script at all and a plain wait."""
    step, none = cpu_percent(os.path.join(d, "feel", "idle-step.cpu")), cpu_percent(os.path.join(d, "feel", "idle-none.cpu"))
    wait = cpu_percent(os.path.join(d, "feel", "idle-wait.cpu"))
    row(rows, "M9", "idle CPU inside an idle step (ok.lean)", step, VSCODE["m9_feel"], 1.0, "<=", "%",
        "no script %s %%; inside a plain wait %s %%" % (none, wait))
    diff = None if step is None or none is None else round(abs(step - none), 2)
    row(rows, "M9", "harness: idle step minus no script, absolute", diff, None, 0.2, "<=", "% of a core",
        "the scripted instance idles as a script-less one")


def m10(rows, d):
    """M10: goal latency beside 24 default-class burners against idle; keystroke p95 with and without."""
    idle, burn = [], []
    try:
        with open(os.path.join(d, "m10", "goals.txt")) as f:
            for ln in f:
                p = ln.split()
                if len(p) >= 3 and p[0] in ("idle", "burn"):
                    (idle if p[0] == "idle" else burn).append(float(p[2]))
    except OSError:
        pass
    ratio = round(statistics.median(burn) / statistics.median(idle), 2) if idle and burn else None
    refused = None
    try:
        with open(os.path.join(d, "m10", "refused.txt")) as f:
            refused = f.read().strip()
    except OSError:
        pass
    row(rows, "M10", "goals: median goal latency beside 24 burners / idle", ratio, None, 1.2, "<=", "x",
        ("idle %s s, burners %s s (n %d, %d)" % (round(statistics.median(idle), 2), round(statistics.median(burn), 2),
                                               len(idle), len(burn))) if ratio else (refused or "probe missing: no m10/goals.txt"))
    a = get(load(os.path.join(d, "m10", "type-idle.json")), "latency", "scripted_step_to_swap", "p95")
    b = get(load(os.path.join(d, "m10", "type-burn.json")), "latency", "scripted_step_to_swap", "p95")
    r = round(b / a, 2) if a and b else None
    row(rows, "M10", "keys: keystroke p95 beside 24 burners / without", r, None, 1.2, "<=", "x",
        "p95 %s -> %s ms (scripted key, step start to swap)" % (a, b) if r else "")


def m11(rows, d):
    """M11: elaboration against lean with the language server's options and plain lean (elab-parity.sh)."""
    try:
        with open(os.path.join(d, "m11", "elab.txt")) as f:
            lines = [ln for ln in f if ln.startswith("median ")]
    except OSError:
        lines = []
    if not lines:
        row(rows, "M11", "elaboration / lean -DElab.inServer", None, note="probe missing: parity.sh --pnt")
    for ln in lines:
        p = ln.split()
        f = p[1]
        srv = next((float(p[i + 1]) for i in range(len(p) - 1) if p[i] == "ratio-server"), None)
        plain = next((float(p[i + 1]) for i in range(len(p) - 1) if p[i] in ("ratio-plain", "ratio")), None)
        lim = 1.1 if f in ("Wiener.lean", "Erdos392.lean", "ZetaAppendix.lean") else 1.2
        row(rows, "M11", "elaboration: %s, engine / lean with the server's options" % f, srv, None, lim, "<=", "x",
            "plain lean: %s x; %s" % (plain, "diagnostics same" if "same=yes" in ln else "diagnostics differ"))


def m12(rows, d):
    """M12: return to an elaborated file (the kept workers): four Go to File switches between two checked files
    of the Rokicki copy; Enter to the tab drawn, and switches after which a progress line showed within 3 s."""
    items = read_log(os.path.join(d, "rok", "rok.log"))
    marks = [i for i, x in enumerate(items or []) if x[0] == "line" and x[1].startswith("probe docs")]
    if not marks:
        row(rows, "M12", "return: switches that re-elaborated", None, 0, 0, "<=", "",
            "probe missing: no project copy (parity.sh --rok)")
        row(rows, "M12", "switch: Go to File Enter to the tab drawn, max", None, None, 1000, "<=", "ms")
        return
    lat, again = [], 0
    for k, m in enumerate(marks):
        end = marks[k + 1] if k + 1 < len(marks) else len(items)
        ms, _ = step_latency(items, "expect ok: overlay ~ pick", "expect ok: tab =", m)
        if ms is not None:
            lat.append(ms)
        if any(x[0] == "line" and x[1].startswith("probe progress") and "line " in x[1] for x in items[m:end]):
            again += 1
    row(rows, "M12", "return: switches that re-elaborated", again, 0, 0, "<=", "",
        "of %d switches (a progress line within 3 s)" % len(marks))
    row(rows, "M12", "switch: Go to File Enter to the tab drawn, max", max(lat) if lat else None, None, 1000, "<=",
        "ms", "median %s" % (get(stats(lat), "median")))


# The runner's part (scripts/parity.sh --only) that measures each metric's rows: M7 comes from `rok` or from `m7`
# alone; M9's first two rows are the feel runner's, its row with the file checked is `rok`'s.
PARTS = {"M1": ("feel",), "M2": ("feel",), "M3": ("feel",), "M4": ("launch",), "M5": ("rok",), "M6": ("big",),
         "M7": ("rok", "m7"), "M8": ("rok",), "M9": ("feel",), "M10": ("m10",), "M11": ("m11",), "M12": ("rok",)}


def parts_of(f, r):
    """The parts that measure row r, which collect function f appended."""
    if f is m5m7m8 and r["metric"] == "M9":
        return ("rok",)
    return PARTS.get(r["metric"], ())


def collect(d):
    """Every metric's rows for run directory d, with the run's metadata; the rows of parts that did not run
    (meta.json's `parts`) are marked `not run`."""
    rows = []
    meta = load(os.path.join(d, "meta.json")) or {}
    ran = meta.get("parts")
    refused = meta.get("refused") or {}
    for f in (m1, m2, m3, m4, m5m7m8, m6, m6_decls, m9, m10, m11, m12):
        n = len(rows)
        f(rows, d)
        for r in rows[n:]:
            ps = parts_of(f, r)
            if ran is not None and ps and not set(ps) & set(ran):
                r["mode"], r["pass"] = "not run", None
                r["note"] = "not run (part %s not selected)" % " or ".join(ps)
            chosen = set(ps) & set(ran) if ran is not None else set(ps)
            if chosen and chosen <= set(refused):
                r["mode"], r["pass"] = "refused", None
                r["note"] = "NOT RUN: %s" % "; ".join(refused[x] for x in sorted(chosen))
    return {"meta": meta, "rows": rows}


def fmt(v):
    """A table cell for a value."""
    if v is None:
        return "—"
    if isinstance(v, bool):
        return "yes" if v else "no"
    return ("%.2f" % v).rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def verdict(r):
    """PASS / FAIL for a failing row (a missing figure fails), else the comparison's result in lower case."""
    if r["mode"] == "not run":
        return "not run"
    if r["mode"] == "refused":
        return "NOT RUN"
    if r["mode"] == "fail":
        return "PASS" if r["pass"] else "FAIL"
    return {True: "pass (report)", False: "miss (report)", None: "report"}[r["pass"]]


def markdown(res):
    """The Markdown table of a collected run."""
    m = res["meta"]
    out = ["# IDEiL parity run", "",
           "Commit `%s`, binary `%s`, %s. Load averages (1 min): %s." % (
               m.get("commit", "?"), m.get("bin", "?"), m.get("date", "?"),
               ", ".join("%s %s" % (k, v) for k, v in m.get("load", []))), "",
           "| Metric | Figure | IDEiL | VS Code | Target | Result | Note |", "|---|---|---|---|---|---|---|"]
    for r in res["rows"]:
        tgt = "%s %s" % (r["op"], fmt(r["target"])) if r["op"] else "—"
        out.append("| %s | %s | %s %s | %s | %s | %s | %s |" % (
            r["metric"], r["figure"], fmt(r["ideil"]), r["unit"] if r["ideil"] is not None else "", fmt(r["vscode"]),
            tgt, verdict(r), r["note"]))
    return "\n".join(out) + "\n"


def gate(res):
    """The rows that fail the gate (list of figures): a failing row that missed, and every row of a part that was
    selected and could not run (with its reason); empty when the gate passes."""
    return [r["metric"] + " " + r["figure"] + (" (" + r["note"] + ")" if r["mode"] == "refused" else "")
            for r in res["rows"] if (r["mode"] == "fail" and not r["pass"]) or r["mode"] == "refused"]


def write(path, obj):
    """Write obj as JSON (or text) to path."""
    with open(path, "w") as f:
        f.write(obj if isinstance(obj, str) else json.dumps(obj, indent=1) + "\n")


def m7_log(ms):
    """A synthetic GUI log of ten cursor moves whose goals are drawn `ms` after each move (None: no move is
    answered, so the log has no figure)."""
    out, t = [], 10 ** 9
    for _ in range(10):
        out += ["probe line", "ftc s=%d" % (t + 6 * 10 ** 6), "ft v=1 n=1 k=main t0=%d te=%d" % (t, t + 5 * 10 ** 6)]
        if ms is None:
            break
        sw = t + ms * 10 ** 6
        out += ["ftc s=%d" % sw, "ft v=1 n=2 k=main t0=%d te=%d" % (sw - 6 * 10 ** 6, sw - 10 ** 6),
                "expect ok: goals ~ hN :"]
        t = sw + 10 ** 8
    return "\n".join(out) + "\n"


def selftest():
    """A synthetic run that passes the gate, then planted regressions that must each fail it."""
    good = {
        "wheel-notch": {"wheel": {"travel_per_step": 50.0, "posted": 40, "delivered": 40, "monotone": True}},
        "wheel-burst": {"wheel": {"travel_per_step": 50.0, "posted": 20, "delivered": 20, "monotone": True}},
        "wheel-precise": {"wheel": {"travel_per_step": 12.5, "posted": 100, "delivered": 100, "monotone": True}},
        "wheel-trackpad": {"wheel": {"travel_pt": 225.0}},
        "wheel-trackpad-60": {"wheel": {"travel_pt": 225.0}},
        "wheel-stream": {"wheel": {"monotone": True, "moving": {"rate": 118.0}},
                         "latency": {"input_to_swap_woken": {"median": 6.0}}},
        "taps-long": {"latency": {"input_to_swap_woken": {"n": 80, "median": 5.0, "p95": 9.0}}},
    }
    for sc in ("resize-c5", "resize-c200"):
        good[sc] = {"resize": {"pacing": {"rate": 117.0, "one_refresh": 90.0}, "side_changes": [],
                               "track": [{"side": 196, "content_x": 291}] * 10}}
    good["type"] = {"latency": {"scripted_step_to_swap": {"n": 40, "median": 5.0, "p95": 9.0}}}
    plants = [("wheel-notch", ("wheel", "travel_per_step"), 54.0, "M2 notch"),
              ("wheel-burst", ("wheel", "delivered"), 4, "M2 posted"),
              ("wheel-precise", ("wheel", "travel_per_step"), 10.0, "M2 precise"),
              ("wheel-stream", ("wheel", "monotone"), False, "M2 monotone"),
              ("wheel-trackpad-60", ("wheel", "travel_pt"), 200.0, "M2 trace"),
              ("wheel-trackpad-60", None, None, "M2 trace"),
              ("wheel-notch", None, None, "M2 notch"),
              ("resize-c5", ("resize", "track"), [{"side": 196, "content_x": 291}, {"side": 196, "content_x": 487}],
               "M1 text"),
              ("resize-c200", None, None, "M1 text"),
              # the side bar changes at the second sample (one sample of text x is left) and early (editor at 900)
              ("resize-c5", ("resize", "track"), [{"side": 196, "content_x": 291}] + [{"side": 150, "content_x": 245}] * 9,
               "M1 text"),
              # too few samples in the whole shrink
              ("resize-c200", ("resize", "track"), [{"side": 196, "content_x": 291}] * 3, "M1 text")]
    errs = []
    with tempfile.TemporaryDirectory(prefix="parity-selftest.") as t:
        os.makedirs(os.path.join(t, "feel"))

        def put(data):
            """Write the synthetic scenario figures."""
            for k, v in data.items():
                p = os.path.join(t, "feel", k + ".json")
                if v is None:
                    if os.path.exists(p):
                        os.remove(p)
                else:
                    write(p, v)
        put(good)
        res = collect(t)
        if gate(res):
            errs.append("a good run fails the gate: %s" % gate(res))
        if "| M2 |" not in markdown(res):
            errs.append("the table has no M2 row")
        # a 60 Hz display: the rate floors follow the rate the run paced to (58 live frames/s passes there)
        slow = json.loads(json.dumps(good))
        for sc in ("resize-c5", "resize-c200"):
            slow[sc]["refresh_hz"], slow[sc]["resize"]["pacing"]["rate"] = 60.0, 58.0
        slow["wheel-stream"]["refresh_hz"], slow["wheel-stream"]["wheel"]["moving"]["rate"] = 60.0, 58.0
        rated = lambda: {r["key"]: r["pass"] for r in collect(t)["rows"] if r["key"] in ("M1 rate", "M2 rate")}
        put(slow)
        if rated() != {"M1 rate": True, "M2 rate": True}:
            errs.append("58 frames/s at 60 Hz is not met: %s" % rated())
        slow["wheel-stream"]["wheel"]["moving"]["rate"] = 40.0
        put(slow)
        if rated().get("M2 rate") is not False:
            errs.append("40 frames/s at 60 Hz is not short of M2 rate: %s" % rated())
        put(good)
        side = [r for r in res["rows"] if r["key"] == "M1 side bar"]
        if len(side) != 2 or not all(r["pass"] for r in side):
            errs.append("a side bar that never changed is not counted as met: %s" % side)
        for sc, path, val, key in plants:
            bad = json.loads(json.dumps(good))
            if path is None:
                bad[sc] = None
            else:
                bad[sc][path[0]][path[1]] = val
            if val and path == ("resize", "track") and val[1]["side"] != val[0]["side"]:
                bad[sc]["resize"]["side_changes"] = [{"win": "1400x900", "side": [196, 150], "editor_w": ["900", "900"]}]
            put(bad)
            f = gate(collect(t))
            if not any(x.startswith(key.split()[0]) and key.split()[1] in x for x in f):
                errs.append("planted %s=%s in %s did not fail %s (failed: %s)" % (path, val, sc, key, f))
            put(good)
        # M7: a run with the project's moves passes at 40 ms, fails at 197 ms (a goal request held for the engine
        # poll) and fails when its moves left no figure; a run without the project only reports it
        if [r for r in res["rows"] if r["key"] == "M7 goals" and r["mode"] != "report"]:
            errs.append("M7 without the project's run is not reported only")
        os.makedirs(os.path.join(t, "m7"))
        for ms, want in ((40, False), (197, True), (None, True)):
            write(os.path.join(t, "m7", "m7.log"), m7_log(ms))
            f = [x for x in gate(collect(t)) if x.startswith("M7 goals")]
            if bool(f) != want:
                errs.append("M7 at %s ms: the gate %s" % (ms, "passed" if want else "failed: %s" % f))
        # `--only m7`: the feel runner's rows (M1, M2 fail when their figures are missing in a full run) are not run,
        # the gate checks M7 alone; a part that was selected and left no figure still fails
        for p in os.listdir(os.path.join(t, "feel")):
            os.remove(os.path.join(t, "feel", p))
        write(os.path.join(t, "m7", "m7.log"), m7_log(40))
        write(os.path.join(t, "meta.json"), {"parts": ["m7"]})
        res7 = collect(t)
        if gate(res7):
            errs.append("--only m7 fails rows of parts not selected: %s" % gate(res7))
        if [r for r in res7["rows"] if r["metric"] in ("M1", "M2") and r["mode"] != "not run"]:
            errs.append("--only m7: M1 or M2 rows not marked not run")
        if "| not run |" not in markdown(res7):
            errs.append("--only m7: the table does not say not run")
        if [r for r in res7["rows"] if r["key"] == "M7 goals" and (r["mode"] != "fail" or not r["pass"])]:
            errs.append("--only m7: the M7 row is not checked")
        write(os.path.join(t, "meta.json"), {"parts": ["m7", "feel"]})
        if not [x for x in gate(collect(t)) if x.startswith("M2 ")]:
            errs.append("feel selected without its figures does not fail M2")
        os.remove(os.path.join(t, "meta.json"))
        put(good)
        os.remove(os.path.join(t, "m7", "m7.log"))
        # M6 on the file of declarations: each place's keys between its `probe cursor` and `probe lines`
        os.makedirs(os.path.join(t, "big"), exist_ok=True)
        lg, t0 = [], 10 ** 9
        for k, w in enumerate((3, 5, 4)):
            lg += ["probe cursor"] + ["ft v=1 n=%d k=main ev=1 t0=%d tl=%d te=%d" % (
                k, t0 + i * 10 ** 7, t0 + i * 10 ** 7 + w * 10 ** 6, t0 + i * 10 ** 7 + (w + 1) * 10 ** 6)
                for i in range(4)] + ["probe lines", "ft v=1 n=9 k=main ev=1 t0=1 tl=%d te=%d" % (90 * 10 ** 6,
                                                                                          91 * 10 ** 6)]
            t0 += 10 ** 9
        with open(os.path.join(t, "big", "decls.log"), "w") as f:
            f.write("\n".join(lg) + "\n")
        dec = {r["figure"]: r["ideil"] for r in collect(t)["rows"] if r["figure"].startswith("declarations, key")}
        if [dec.get("declarations, key work at the %s: p95" % w) for w in ("start", "middle", "end")] != [3, 5, 4]:
            errs.append("M6 declarations: the places' key work is not read from their own probes: %s" % dec)
        os.remove(os.path.join(t, "big", "decls.log"))
        # M3: the keystroke rows come first and read the keystroke scenario; the taps stay as the second rows
        m3rows = [r for r in res["rows"] if r["metric"] == "M3"]
        if [r["key"] for r in m3rows][:2] != ["M3 keys p95", "M3 keys median"] or m3rows[0]["ideil"] != 9.0 \
                or not [r for r in m3rows if r["key"] == "M3 p95" and r["ideil"] == 9.0]:
            errs.append("M3: keystroke rows first, taps second: %s" % [(r["key"], r["ideil"]) for r in m3rows])
        bad = json.loads(json.dumps(good))
        bad["type"]["latency"]["scripted_step_to_swap"]["p95"] = 30.0
        put(bad)
        if [r["pass"] for r in collect(t)["rows"] if r["key"] == "M3 keys p95"] != [False]:
            errs.append("M3: a keystroke p95 of 30 ms does not miss its target")
        put(good)
        # a report row never fails the gate, however far it misses
        bad = json.loads(json.dumps(good))
        bad["taps-long"]["latency"]["input_to_swap_woken"]["p95"] = 500.0
        put(bad)
        if MODES.get("M3 p95") != "fail" and gate(collect(t)):
            errs.append("a report row failed the gate")
        # M4: no launch log says so in the row's note; a stamped log with a main frame gives the exec-to-swap median
        m4row = lambda: next(r for r in collect(t)["rows"] if r["metric"] == "M4")
        if m4row()["ideil"] is not None or "no launch/launch-1.log" not in m4row()["note"]:
            errs.append("M4 without a launch log: %s" % m4row())
        os.makedirs(os.path.join(t, "launch"))
        with open(os.path.join(t, "launch", "launch-1.log"), "w") as f:
            f.write("parity-launch t=1000000000\nft k=main te=1\nftc s=1300000000\nft k=main te=1\n")
        if m4row()["ideil"] is None or "without" in m4row()["note"]:
            errs.append("M4 from a stamped launch log: %s" % m4row())
        with open(os.path.join(t, "launch", "launch-1.log"), "w") as f:
            f.write("ft k=main te=1\n")
        if m4row()["ideil"] is not None or "stamp" not in m4row()["note"]:
            errs.append("M4 from a log without the stamp: %s" % m4row())
        # a part that was selected and refused (the guard on its binary): NOT RUN with the reason, counted apart from
        # the parts not selected, and a failure of the gate; a part that was not selected is not
        os.remove(os.path.join(t, "launch", "launch-1.log"))
        why = "gui-drive: FAIL (stale binary)"
        write(os.path.join(t, "meta.json"), {"parts": ["feel", "launch"], "refused": {"launch": why}})
        resr = collect(t)
        m4r = next(r for r in resr["rows"] if r["metric"] == "M4")
        if m4r["mode"] != "refused" or why not in m4r["note"] or verdict(m4r) != "NOT RUN":
            errs.append("a refused launch part is not reported NOT RUN with its reason: %s" % m4r)
        if not any(x.startswith("M4 ") for x in gate(resr)):
            errs.append("a refused launch part does not fail the gate")
        if "| NOT RUN |" not in markdown(resr):
            errs.append("the table does not say NOT RUN for a refused part")
        write(os.path.join(t, "meta.json"), {"parts": ["feel"]})
        resn = collect(t)
        m4n = next(r for r in resn["rows"] if r["metric"] == "M4")
        if m4n["mode"] != "not run" or any(x.startswith("M4 ") for x in gate(resn)):
            errs.append("a part that was not selected is reported as refused or fails the gate: %s" % m4n)
        write(os.path.join(t, "meta.json"), {"parts": ["feel", "launch"], "refused": {"launch": why}})
        for sub in ("gate", "collect"):
            out = subprocess.run([sys.executable, "-I", os.path.abspath(__file__), sub, t],
                                 capture_output=True, text=True)
            if sub == "gate" and (out.returncode != 1 or "NOT RUN part launch: " + why not in out.stdout
                                  or " NOT RUN)" not in out.stdout):
                errs.append("the gate's summary does not name the refused part: %s" % out.stdout)
            if sub == "collect" and out.returncode != 0:
                errs.append("collect fails on a refused part: %s" % out.stderr)
    for e in errs:
        print("selftest:", e)
    print("parity selftest: %s" % ("FAIL" if errs else "PASS"))
    return 1 if errs else 0


def ps_table():
    """Every process as (pid, ppid, rss KB, cputime seconds, command name)."""
    out = subprocess.run(["ps", "-A", "-o", "pid=,ppid=,rss=,cputime=,comm="], capture_output=True, text=True).stdout
    rows = []
    for ln in out.splitlines():
        p = ln.split(None, 4)
        if len(p) < 5:
            continue
        t = 0.0
        for part in p[3].split(":"):
            t = t * 60 + float(part)
        rows.append((int(p[0]), int(p[1]), int(p[2]), t, os.path.basename(p[4])))
    return rows


def tree(rows, root):
    """The rows of `root` and every descendant of it."""
    kids, keep, todo = {}, [], [root]
    for r in rows:
        kids.setdefault(r[1], []).append(r)
    by = {r[0]: r for r in rows}
    if root in by:
        keep.append(by[root])
    while todo:
        for r in kids.get(todo.pop(), []):
            keep.append(r)
            todo.append(r[0])
    return keep


def sample_tree(pid, secs, out):
    """Write {total_mb, by_name, cpu_percent, processes} for the process tree of `pid`: resident memory now,
    CPU (user + system) of the processes alive at both ends of a `secs` window, as a percent of one core."""
    a = tree(ps_table(), pid)
    time.sleep(secs)
    b = tree(ps_table(), pid)
    t0 = {r[0]: r[3] for r in a}
    cpu = sum(r[3] - t0[r[0]] for r in b if r[0] in t0)
    names = {}
    for r in a:
        names[r[4]] = names.get(r[4], 0) + r[2]
    write(out, {"pid": pid, "total_mb": round(sum(r[2] for r in a) / 1024), "processes": len(a),
                "by_name": {k: round(v / 1024) for k, v in sorted(names.items(), key=lambda x: -x[1])},
                "cpu_percent": round(100 * cpu / secs, 2), "secs": secs})


def series(dirs):
    """One line per row over several run directories: the figures in order, and whether each passed."""
    runs = [collect(d) for d in dirs]
    for i, r in enumerate(runs[0]["rows"]):
        vals = [fmt(x["rows"][i]["ideil"]) for x in runs]
        oks = "".join({True: "+", False: "-", None: "?"}[x["rows"][i]["pass"]] for x in runs)
        print("%-4s %-70s %-7s %s  [%s]" % (r["metric"], r["figure"][:70], r["mode"], " ".join(vals), oks))


def main(argv):
    """Command line: collect, gate, series or --selftest."""
    if argv[1:2] == ["--selftest"]:
        return selftest()
    if argv[1:2] == ["tree"] and len(argv) == 5:
        sample_tree(int(argv[2]), float(argv[3]), argv[4])
        return 0
    if len(argv) < 3 or argv[1] not in ("collect", "gate", "series"):
        print(__doc__.split("\n\n")[1])
        return 2
    if argv[1] == "series":
        series(argv[2:])
        return 0
    d = argv[2]
    res = collect(d)
    write(os.path.join(d, "parity.json"), res)
    write(os.path.join(d, "PARITY.md"), markdown(res))
    if argv[1] == "collect":
        print(markdown(res))
        return 0
    f = gate(res)
    for x in f:
        print("parity gate: FAIL %s" % x)
    n = sum(1 for r in res["rows"] if r["mode"] == "fail")
    k = sum(1 for r in res["rows"] if r["mode"] == "not run")
    u = sum(1 for r in res["rows"] if r["mode"] == "refused")
    print("parity: %s (%d failing rows checked, %d reported, %d not selected, %d NOT RUN)" % (
        "FAIL" if f else "PASS", n, len(res["rows"]) - n - k - u, k, u))
    for part, why in sorted((res["meta"].get("refused") or {}).items()):
        print("parity: NOT RUN part %s: %s" % (part, why))
    return 1 if f else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
