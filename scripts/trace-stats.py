#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The frame trace's reader: an IDEiL GUI stderr log with IDEIL_GUI_TRACE=1 (format v1: `ft`, `ftc`, `ftk`, `fwh`,
`fi`, `ft-clock`, `ft-pace` lines, defined in IdeilGui/FrameTrace.lean) turned into the parity metrics'
figures (docs/measurements/vscode-parity.md): M1 live-resize pacing and layout stability, M2 scrolling (distance per
wheel event, frames per second while moving, monotone offsets), M3 input to swap, the frame work, and the display
link's pace.

    python3 -I scripts/trace-stats.py [--refresh HZ] [--json] [--from NS] [--to NS] <log>...
    (--refresh: the display's rate for the one-refresh shares; default the pace the trace recorded, else 120)
    python3 -I scripts/trace-stats.py --selftest

Definitions (all from the trace's own stamps; nothing is inferred from wall clocks outside it; the first
frame, the launch's, is left out). The stamps are taken on the CPU: a "swap" stamp (ftc.s) is when the
backend's present call returned, which says when a frame was scheduled and submitted, not when the window
server showed it. Whether the frame acquired a drawable at all is `drawable` below; a hidden window
acquires none, so nothing of a hidden run is shown:
  frame work      ftc.w - ft.t0: the step's start to the end of the frame's drawing work (before the swap).
  swap            ftc.s - ftc.w.
  drawable        the main frames whose ftc line says whether the present acquired a drawable (ftc.d):
                  acquired (d=1), not acquired (d=0), unknown (no d: a trace from a build without the flag).
                  Acquired means a drawable was taken and its present queued, not that it was shown.
  presented       the screen's answer, apart from `drawable`: a drawable's presented handler reports, for
                  the frame numbered ftp.n, when it reached the screen (ftp.t, the trace clock; 0: not shown).
                  shown: the main frames with an answer t > 0; not shown: the others (no drawable, no answer
                  yet, or t = 0); call to screen: ftp.t - ftc.s of the shown frames, in ms.
  interval        between consecutive frames' swaps (main: ftc.s; live: ft.te), in a burst (gaps < 100 ms).
  one refresh     an interval below 1.5 refresh periods (the frame made the next refresh).
  rate            frames per second over a burst: (n - 1) / (last swap - first swap); bursts of 10+ frames.
  input to swap   ftc v=1 (the poll at the frame's end): a main frame N with drained window input (ftc.in > 0)
                  got it from the poll at the end of the frame before, N-1 (the window takes events only inside
                  that poll). The event arrived after N-1's step began (before it, the idle wait would have woken
                  on it: a wake, ft.tw, is then that arrival) and before N-1's poll began (ftc.q). So: upper =
                  ftc.s(N) - ft.t0(N-1), exact when N-1 was woken; woken = ftc.s(N) - ft.tw(N-1) for those;
                  lower = ftc.s(N) - ftc.q(N-1); and the callback to the swap alone.
                  ftc v=2 (the poll at the start of the frame's step, ftc.q; the poll before it ftc.qp): frame
                  N's input came from its own poll (ftc.in >= ftc.q; input left by an earlier poll that drew
                  nothing is not counted). It arrived after the previous poll began and before this one: upper
                  = ftc.s - ftc.qp, exact when the idle wait woke on it after that poll (ft.tw > ftc.qp):
                  woken = ftc.s - ft.tw; lower = ftc.s - ftc.q. For scripted input (ev > 0, ni = 0): step start
                  to swap (script events enter at the step's start, so that is work and swap only).
  wake to poll    for a frame whose step followed an idle wait that an event ended (ft.tw > 0): the wake to
                  the start of the poll that dispatched the event (ftc.q of that frame: in v1 the poll at its
                  end, after its drawing and the pace's wait; in v2 the poll at its start). Every queued
                  event, a web page's scroll among them, waits this long before AppKit dispatches it.
                  woken_without_input: such frames drawn with no event (v1: the input came a frame later).
  wheel           per wheel frame: lines moved (the change of the scroll position from the previous frame, in
                  rows: ft.lp, a pane's or list's position, when the trace scrolled one, else ft.sp over the
                  cell height when the trace has it, else ft.sl) per wheel event the
                  reducer got; distance in points = lines x the cell height; frames per second while
                  scrolling = rate over the bursts of frames whose position changed; monotone = every change in a
                  gesture (frames less than 300 ms apart) has the same sign, where only changes within 200 ms
                  of a frame with wheel events count; fwh: the window's raw scroll events. Travel: the change of the position
                  from the frame before the first wheel event to the last frame, in points, plus the change
                  of the carried remainder (ft.wrem); posted = the window's scroll events (fwh), delivered = wheel
                  events the reducer got (wv); steps = the reducer's sizes summed (a size of 0, a scripted
                  step, is 1); travel per step = travel / the scroll offsets' sum (or / steps without fwh):
                  50 for notches, 10 for precise deltas (0.1 a point, as the native view scales them).
  link            the pace's source (ft-pace: link or timer) and the display link's ticks (ftk). on tick
                  (scheduling, not display): of the pairs of main frames in a burst whose second frame drew
                  input (ft.ev > 0), the share where the second frame's present call returned within the
                  tick interval that the first frame's wait ended on (ftc.k < ftc.s < ftc.k + ftc.r) and the
                  second wait ended on the next tick (its ftc.k one period later, within a quarter; ftc.k is
                  the link's tick time projected from its phase); a wait the link did not end (k = 0) is a
                  miss; off tick: the pairs not on tick; none without ticks (the timer). wait after refresh: for each wait the
                  link ended, the time from that refresh (ftc.k) to the wait's end (ftc.p): the wait ends at the
                  refresh, not later in it. quiet: the ticks after the last frame's swap, and the time from
                  the last tick to the trace's last stamp (an idle wait's return, fi.t): the link stopped.
  resize          live frames: rate and one-refresh share; the editor text x (tx), where document column 0 is
                  drawn (content_x = tx - sc x the cell width: what moves on screen), side bar width (side),
                  infoview width (info), scrollCol (sc) over the drag, and the window widths at which side
                  changed (the Explorer-width question).
Python, not Lean: a test tool that reads logs from outside the app (like tests/gui/resize_probe.py), run without a
build; none of it ships.
"""
import json
import statistics
import sys


def parse(lines):
    """The trace's records: a list of (tag, dict) in log order; non-trace lines are skipped."""
    out = []
    for ln in lines:
        parts = ln.split()
        if not parts or parts[0] not in ("ft", "ftc", "ftk", "fwh", "fi", "ft-clock", "ft-pace", "ftp"):
            continue
        d = {}
        for w in parts[1:]:
            k, sep, v = w.partition("=")
            if sep:
                d[k] = v
        out.append((parts[0], d))
    return out


def num(d, k, default=0):
    """Field `k` of `d` as an int (floats truncated), `default` when missing or not a number."""
    try:
        return int(float(d.get(k, default)))
    except ValueError:
        return default


def frames(recs):
    """Main and live frames, each a dict: the ft fields, `c` its ftc (main) and `fwh` its drained scroll events."""
    out, ftc, wheel = [], None, []
    for tag, d in recs:
        if tag == "fwh":
            wheel.append(d)
        elif tag == "ftc":
            ftc = d
        elif tag == "ft":
            f = dict(d)
            if d.get("k") == "main" and ftc is not None:
                f["c"] = ftc
                nw = num(ftc, "nw")
                f["fwh"], wheel = wheel[:nw], wheel[nw:]
                ftc = None
            out.append(f)
    return out


def pct(xs, p):
    """The p-th percentile (nearest rank) of xs; None when empty."""
    if not xs:
        return None
    s = sorted(xs)
    return s[min(len(s) - 1, max(0, int(round(p / 100 * len(s) + 0.5)) - 1))]


def summary(xs, scale=1e6):
    """median, p95, max, n of xs (ns) in ms."""
    if not xs:
        return {"n": 0}
    return {"n": len(xs), "median": round(statistics.median(xs) / scale, 2), "p95": round(pct(xs, 95) / scale, 2),
            "max": round(max(xs) / scale, 2)}


def bursts(ts, gap=100e6, least=10):
    """Runs of times less than `gap` apart, at least `least` long."""
    runs, cur = [], []
    for t in ts:
        if cur and t - cur[-1] >= gap:
            runs.append(cur)
            cur = []
        cur.append(t)
    runs.append(cur)
    return [r for r in runs if len(r) >= least]


def pacing(ts, refresh):
    """Rate and one-refresh share over the bursts of swap times `ts`."""
    period = 1e9 / refresh
    rs = bursts(ts)
    if not rs:
        return {"bursts": 0}
    n = sum(len(r) for r in rs)
    span = sum(r[-1] - r[0] for r in rs)
    iv = [b - a for r in rs for a, b in zip(r, r[1:])]
    return {"bursts": len(rs), "frames": n, "rate": round((n - len(rs)) / (span / 1e9), 1) if span else None,
            "one_refresh": round(100 * sum(1 for x in iv if x < 1.5 * period) / len(iv), 1),
            "interval_ms": summary(iv)}


def link(recs, main):
    """The display link's figures (see the module docstring): source, ticks, on-refresh share, the wait's end
    after its refresh, quiet after."""
    src = next((d.get("src") for tag, d in recs if tag == "ft-pace"), None)
    ticks = [num(d, "t") for tag, d in recs if tag == "ftk"]
    fs = [f for f in main if "c" in f]
    cs = [f["c"] for f in fs]
    on = n = 0
    for fb, a, b in zip(fs[1:], cs, cs[1:]):
        if num(b, "s") - num(a, "s") >= 100e6 or not num(fb, "ev"):  # a pause, or a frame no input asked for
            continue
        ka, kb, period = num(a, "k"), num(b, "k"), num(b, "r")
        n += 1
        on += bool(ka and kb and ka < num(b, "s") < ka + period and abs(kb - ka - period) < period / 4)
    late = [num(c, "p") - num(c, "k") for c in cs if num(c, "k")]
    last = num(cs[-1], "s") if cs else 0
    end = max([num(d, "t") for tag, d in recs if tag in ("fi", "ftk")] + [last])
    return {"source": src, "ticks": len(ticks), "pairs": n, "off_tick": n - on if n and ticks else None,
            "on_tick": round(100 * on / n, 1) if n and ticks else None, "wait_after_refresh": summary(late),
            "ticks_after_last_frame": sum(1 for t in ticks if t > last),
            "quiet_ms": round((end - max(ticks + [last])) / 1e6, 1) if ticks else None}


def drawable(main):
    """The drawable figure (see the module docstring): of the main frames with an ftc line, how many
    acquired a drawable (ftc.d = 1), how many did not (0), and how many do not say."""
    ds = [f["c"].get("d") for f in main if "c" in f]
    return {"frames": len(ds), "acquired": ds.count("1"), "not_acquired": ds.count("0"),
            "unknown": sum(1 for d in ds if d not in ("0", "1"))}


def presented(recs, main):
    """The screen's answer (see the module docstring): of the main frames with an ftc line, how many the
    screen showed (an `ftp` line with t > 0 for its number), how many it did not (no answer, or t = 0), and the
    time from the present call's return (ftc.s) to the screen (ms) of those shown."""
    at = {d.get("n"): num(d, "t") for tag, d in recs if tag == "ftp"}
    cs = [f["c"] for f in main if "c" in f]
    shown = [(at[c.get("n")] - num(c, "s")) / 1e6 for c in cs if at.get(c.get("n"))]
    return {"frames": len(cs), "shown": len(shown), "not_shown": len(cs) - len(shown), "call_to_screen": summary(shown, 1)}


def input_latency(fs):
    """M3: input to swap over the main frames (see the module docstring)."""
    upper, lower, woken, cb, scripted, prev = [], [], [], [], [], None
    wake_poll, woken_bare = [], 0
    for f in fs:
        c = f.get("c")
        if not c:
            continue
        s, cin, v2 = num(c, "s"), num(c, "in"), num(c, "v") >= 2
        tw = num(f, "tw")
        if tw and (not v2 or tw > num(c, "qp")):
            wake_poll.append(num(c, "q") - tw)
            if not num(f, "ev"):
                woken_bare += 1
        if v2:
            if cin and cin >= num(c, "q"):
                cb.append(s - cin)
                upper.append(s - (num(c, "qp") or num(c, "q")))
                lower.append(s - num(c, "q"))
                if tw and tw > num(c, "qp"):
                    woken.append(s - tw)
            elif num(f, "ev") and not num(c, "ni"):
                scripted.append(s - num(f, "t0"))
            prev = f
            continue
        if cin and prev is not None:
            # the input came in the previous frame's poll: it arrived after that frame's step began (earlier,
            # the idle wait would have woken on it) and before its poll began
            cb.append(s - cin)
            upper.append(s - num(prev, "t0"))
            lower.append(s - (num(prev["c"], "q") or cin))
            if num(prev, "tw"):
                woken.append(s - num(prev, "tw"))
        elif num(f, "ev") and not num(c, "ni"):
            scripted.append(s - num(f, "t0"))
        prev = f
    return {"input_to_swap_upper": summary(upper), "input_to_swap_lower": summary(lower),
            "input_to_swap_woken": summary(woken), "callback_to_swap": summary(cb),
            "scripted_step_to_swap": summary(scripted), "wake_to_poll": summary(wake_poll),
            "woken_without_input": woken_bare}


def position(f, lh, pane=False):
    """The scroll position in rows. `pane` (the trace scrolled a pane or list, `has_pane`): ft.lp
    (hundredths of a point; `-` before the first wheel event, where the panes start at their top: 0)
    over the row height. Otherwise the editor's: ft.sp over the row height when the trace has it (pixel
    scrolling), else the first shown line ft.sl."""
    if pane and lh:
        lp = f.get("lp", "-")
        return float(lp) / 100 / lh if lp not in ("-", "") else 0.0
    sp = f.get("sp", "-")
    if sp not in ("-", "") and lh:
        return float(sp) / 100 / lh
    return num(f, "sl")


def has_pane(fs):
    """Whether the trace's wheel scrolled a pane or list (some main frame has an ft.lp position)."""
    return any(f.get("lp", "-") not in ("-", "") for f in fs if f.get("k") == "main")


def wheel(fs, refresh):
    """M2: distance per wheel event, frames per second while scrolling, monotone gestures, raw events."""
    per_event, moving, signs, gestures, raw, last_t, prev = [], [], [], [], [], 0, None
    lh, wheel_t = None, None
    rem = lambda f: float(f.get("wrem", "-")) if f.get("wrem", "-") not in ("-", "") else 0.0
    start, last, steps, delivered = None, None, 0.0, 0
    pane = has_pane(fs)
    for f in fs:
        if f.get("k") != "main":
            continue
        t = num(f.get("c", {}), "s") or num(f, "te")
        cell = f.get("cell", "-")
        if "x" in cell and lh is None:
            lh = int(cell.split("x")[1]) / 100
        sl = position(f, lh, pane)
        evs = [w for w in f.get("wv", "-").split(",") if w != "-"]
        raw += [float(w.get("dy", 0)) for w in f.get("fwh", [])]
        if evs:
            wheel_t = t
            delivered += len(evs)
            steps += sum((abs(int(w)) or 100) / 100 for w in evs)
            if start is None:
                start = prevf if prev is not None else f
        if start is not None:
            last = f
        prevf = f
        if prev is not None:
            dl = sl - prev
            if evs:
                per_event.append(dl / len(evs))
            if dl and wheel_t is not None and t - wheel_t < 200e6:
                moving.append(t)
                if last_t and t - last_t >= 300e6 and signs:
                    gestures.append(signs)
                    signs = []
                signs.append(1 if dl > 0 else -1)
                last_t = t
        prev = sl
    if signs:
        gestures.append(signs)
    travel = None
    if start is not None and lh:
        travel = round((position(last, lh, pane) - position(start, lh, pane)) * lh + rem(last) - rem(start), 2)
    dy_sum = sum(abs(x) for x in raw)
    per_step = round(travel / dy_sum, 2) if travel is not None and dy_sum else (
        round(travel / steps, 2) if travel is not None and steps else None)
    return {"posted": len(raw), "delivered": delivered, "steps": round(steps, 2), "scroll_dy_sum": round(dy_sum, 4),
            "travel_pt": travel, "travel_per_step": per_step,"lines_per_event": sorted(set(round(x, 2) for x in per_event)), "events": len(per_event),
            "line_height_pt": lh, "points_per_event": sorted(set(round(x * lh, 1) for x in per_event)) if lh else None,
            "moving": pacing(moving, refresh), "gestures": len(gestures),
            "monotone": all(len(set(g)) == 1 for g in gestures), "scroll_events": len(raw), "pane": pane,
            "scroll_dy": sorted(set(raw))[:20]}


def resize(fs, refresh):
    """M1: the live frames' pacing and what moved during the drag."""
    lv = [f for f in fs if f.get("k") == "live"]
    if not lv:
        return {"live_frames": 0}
    widths = [int(f["win"].split("x")[0]) for f in lv if "x" in f.get("win", "")]
    side_changes, last, last_ed = [], None, "-"
    for f in lv:
        # the editor groups' width (`gw`, Code-OSS's editor part); a trace without it: the editor card's
        s, gw = num(f, "side"), f.get("gw", "-")
        ed = gw if gw != "-" else f.get("ed", "-").split(":")[-1]
        if last is not None and s != last:
            side_changes.append({"win": f.get("win"), "side": [last, s], "editor_w": [last_ed, ed]})
        last, last_ed = s, ed
    for f in lv:  # where document column 0 is drawn: the text's x less the scrolled-off columns
        cw = int(f["cell"].split("x")[0]) if "x" in f.get("cell", "") else 0
        f["content_x"] = str(round(num(f, "tx") - num(f, "sc") * cw / 100))
    rng = lambda k: [min(num(f, k) for f in lv), max(num(f, k) for f in lv)]
    track, next_w = [], None  # the first frame at or below each multiple of 100 points of window width
    for f in lv:
        w = int(f.get("win", "0x0").split("x")[0] or 0) if "x" in f.get("win", "") else 0
        if next_w is None or w <= next_w:
            track.append({k: f.get(k) for k in ("win", "tx", "content_x", "ed", "side", "info", "sc", "cc")})
            next_w = (w - 1) // 100 * 100
    return {"live_frames": len(lv), "pacing": pacing([num(f, "te") for f in lv], refresh),
            "win_w": [min(widths), max(widths)] if widths else None, "tx": rng("tx"), "content_x": rng("content_x"), "side": rng("side"),
            "info": rng("info"), "sc": rng("sc"), "sl": rng("sl"), "side_changes": side_changes[:40], "track": track,
            "frame_ms": summary([num(f, "te") - num(f, "t0") for f in lv])}


def stats(recs, refresh=None, t_from=0, t_to=None):
    """Every figure of a parsed trace, as a dict (frames between t_from and t_to by their step start). The
    refresh is `refresh` Hz, else the pace the trace recorded (ftc v=2 `r`, the median), else 120."""
    fs = [f for f in frames(recs) if num(f, "t0") >= t_from and (t_to is None or num(f, "t0") <= t_to)]
    paces = [num(d, "r") for tag, d in recs if tag == "ftc" and num(d, "r")]
    if refresh is None:
        refresh = round(1e9 / statistics.median(paces), 1) if paces else 120
    # the first frame is the launch's (M4), not a steady frame
    fs = [f for f in fs if not (f.get("k") == "main" and f.get("n") == "1")]
    main = [f for f in fs if f.get("k") == "main"]
    clocks = {d.get("src"): num(d, "t") for tag, d in recs if tag == "ft-clock"}
    work = [num(f["c"], "w") - num(f, "t0") for f in main if "c" in f]
    return {"refresh_hz": refresh, "paced_hz": round(1e9 / statistics.median(paces), 1) if paces else None,
            "frames": {"main": len(main), "live": len(fs) - len(main),
                       "main_without_input": sum(1 for f in main if not num(f, "ev"))},
            "clock_lean_minus_c_ms": round((clocks["lean"] - clocks["c"]) / 1e6, 2) if len(clocks) == 2 else None,
            "work": summary(work), "swap": summary([num(f["c"], "s") - num(f["c"], "w") for f in main if "c" in f]),
            "main_pacing": pacing([num(f["c"], "s") for f in main if "c" in f], refresh),
            "latency": input_latency(main), "wheel": wheel(fs, refresh), "resize": resize(fs, refresh),
            "drawable": drawable(main), "presented": presented(recs, main), "link": link(recs, main)}


def selftest():
    """A synthetic trace with known answers; exit 1 on a wrong figure."""
    ms = 1_000_000
    log = ["ft-clock v=1 src=c t=1000", "ft-clock v=1 src=lean t=2001000"]
    t = 100 * ms
    for i in range(12):  # 12 main frames 8.33 ms apart, a wheel event from frame 4 on, 3 lines each
        b = t + i * 8_333_333
        ev = 1 if i >= 4 else 0
        cin = b - 2 * ms if i == 6 else 0
        if i == 6:
            log.append(f"fwh v=1 t={cin} dx=0 dy=-1.0000")
        log.append(f"ftc v=1 n={i + 1} b={b + ms} w={b + 3 * ms} s={b + 4 * ms} p={b + 8 * ms} in={cin} "
                   f"ni={1 if cin else 0} nw={1 if cin else 0} q={b + 7 * ms}")
        log.append(f"ft v=1 n={i + 2} k=main t0={b} tw={b if i == 5 else 0} tl={b + ms} te={b + 8 * ms} "
                   f"win=1000x700 grid=100x30 cell=722x1800 tx=298 ed=248:700 side=196 info=0 "
                   f"sl={max(0, i - 3) * 3} sc=0 cl=0 cc=0 ev={ev} wv={'+0' if ev else '-'} wh=- wrem=-")
    for i in range(10):  # 10 live frames; the side bar narrows at the 7th
        log.append(f"ft v=1 n={20 + i} k=live t0={t + 500 * ms + i * 8_333_333} tw=0 tl=0 "
                   f"te={t + 501 * ms + i * 8_333_333} win={1500 - 100 * i}x900 grid=1x1 cell=722x1800 tx=298 "
                   f"ed=248:1000 side={196 if i < 6 else 170} info=0 sl=0 sc=0 cl=0 cc=0 ev=0 wv=- wh=- wrem=- "
                   f"sp=0 lp=- gw=998")
    r = stats(parse(log))
    want = [(r["clock_lean_minus_c_ms"], 2.0), (r["work"]["median"], 3.0), (r["swap"]["median"], 1.0),
            (r["main_pacing"]["one_refresh"], 100.0), (r["wheel"]["lines_per_event"], [3.0]),
            (r["wheel"]["points_per_event"], [54.0]), (r["wheel"]["monotone"], True),
            (r["wheel"]["travel_pt"], 432.0), (r["wheel"]["steps"], 8.0), (r["wheel"]["delivered"], 8),
            (r["latency"]["input_to_swap_upper"]["median"], 12.33), (r["latency"]["input_to_swap_woken"]["n"], 1),
            (r["latency"]["input_to_swap_lower"]["median"], 5.33), (r["latency"]["callback_to_swap"]["median"], 6.0),
            (r["resize"]["live_frames"], 10), (r["resize"]["side"], [170, 196]),
            (r["resize"]["side_changes"][0]["win"], "900x900"), (r["frames"]["main_without_input"], 4),
            (r["resize"]["side_changes"][0]["editor_w"], ["998", "998"])]
    # ftc v=2: the poll at the step's start; 6 frames 8.33 ms apart, a woken one (frame 2) with its input
    log2 = []
    for i in range(6):
        b = t + i * 8_333_333
        q, qp = b + 100_000, (b - 8_233_333 if i else 0)
        tw = b if i == 2 else 0
        cin = b + 200_000 if i in (2, 4) else 0
        log2.append(f"ftc v=2 n={i + 1} b={b + ms} w={b + 3 * ms} s={b + 4 * ms} p={b + 8_333_333} in={cin} "
                    f"ni={1 if cin else 0} nw=0 q={q} qp={qp} r=8333333")
        log2.append(f"ft v=1 n={i + 2} k=main t0={b} tw={tw} tl={b + ms} te={b + 8 * ms} win=1000x700 "
                    f"grid=100x30 cell=722x1800 tx=298 ed=248:700 side=196 info=0 sl=0 sc=0 cl=0 cc=0 "
                    f"ev={1 if cin else 0} wv=- wh=- wrem=-")
    r2 = stats(parse(log2))
    want += [(r2["refresh_hz"], 120.0), (r2["latency"]["input_to_swap_woken"]["median"], 4.0),
             (r2["latency"]["input_to_swap_lower"]["median"], 3.9),
             (r2["latency"]["input_to_swap_upper"]["median"], 12.23),
             (r2["latency"]["wake_to_poll"]["median"], 0.1), (r2["latency"]["woken_without_input"], 0),
             (r["latency"]["woken_without_input"], 0)]
    # pixel scrolling: 6 frames, a 50 point notch each from the second on; sl moves by whole rows of 18
    # points, sp (hundredths of a point) by the 50 points
    log3 = []
    for i in range(6):
        b = t + i * 8_333_333
        sp = max(0, i) * 5000
        log3.append(f"ft v=1 n={i + 2} k=main t0={b} tw=0 tl={b + ms} te={b + 8 * ms} win=1000x700 "
                    f"grid=100x30 cell=722x1800 tx=298 ed=248:700 side=196 info=0 sl={sp // 1800} sc=0 cl=0 "
                    f"cc=0 ev={1 if i else 0} wv={'+100' if i else '-'} wh=- wrem=+0.00 sp={sp}")
    r3 = stats(parse(log3))
    want += [(r3["wheel"]["travel_pt"], 250.0), (r3["wheel"]["travel_per_step"], 50.0),
             (r3["wheel"]["monotone"], True)]
    # a pane scrolled by points: the editor's sp stays, lp (the tree's position) moves 50 points a
    # notch, `-` before the first wheel event
    log4 = []
    for i in range(6):
        b = t + i * 8_333_333
        lp = str(i * 5000) if i else "-"
        log4.append(f"ft v=1 n={i + 2} k=main t0={b} tw=0 tl={b + ms} te={b + 8 * ms} win=1000x700 "
                    f"grid=100x30 cell=722x1800 tx=298 ed=248:700 side=196 info=0 sl=0 sc=0 cl=0 "
                    f"cc=0 ev={1 if i else 0} wv={'+100' if i else '-'} wh=- wrem=+0.00 sp=0 lp={lp}")
    r4 = stats(parse(log4))
    want += [(r4["wheel"]["travel_pt"], 250.0), (r4["wheel"]["travel_per_step"], 50.0),
             (r4["wheel"]["pane"], True), (r3["wheel"]["pane"], False)]
    # the display link: ticks 16.67 ms apart; 6 frames on consecutive ticks, the 5th presented late (after the
    # next tick), the 6th's wait not ended by a tick; 3 ticks after the last frame, then 1.5 s of idle waits
    log5, per = ["ft-pace v=1 src=link"], 16_666_667
    for i in range(10):
        log5.append(f"ftk v=1 t={t + i * per} p={per}")
    for i in range(6):
        k = t + (i + 1) * per if i < 5 else 0
        sw = t + i * per + (per + ms if i == 4 else 3 * ms)
        log5.append(f"ftc v=2 n={i + 1} b={sw - 2 * ms} w={sw - ms} s={sw} p={max(sw + ms, k + ms // 20)} in=0 ni=0 nw=0 q=0 qp=0 "
                    f"r={per} k={k} d={0 if i == 2 else 1}")
        log5.append(f"ft v=1 n={i + 2} k=main t0={sw - 3 * ms} tw=0 tl={sw - 2 * ms} te={sw + ms} win=1000x700 "
                    f"grid=100x30 cell=722x1800 tx=298 ed=248:700 side=196 info=0 sl=0 sc=0 cl=0 cc=0 ev=1 "
                    f"wv=- wh=- wrem=-")
        # the screen's answer for this frame, which comes later from another thread: frames 1, 2, 4 and 6
        # reached the screen 8 ms after their present call returned; the 3rd acquired no drawable (no line), the
        # 5th's drawable was not shown (t=0)
        if i != 2:
            log5.append(f"ftp v=1 n={i + 1} t={0 if i == 4 else sw + 8 * ms}")
    log5.append(f"fi v=1 t={t + 9 * per + 1500 * ms} ms=200 woke=0")
    s5 = stats(parse(log5))
    r5 = s5["link"]
    # the drawable flag: the 3rd frame acquired none; the trace of v=2 above carries no flag
    want += [(s5["drawable"], {"frames": 6, "acquired": 5, "not_acquired": 1, "unknown": 0}),
             (stats(parse(log2))["drawable"], {"frames": 6, "acquired": 0, "not_acquired": 0, "unknown": 6})]
    # the screen's answer, apart from the drawable: 4 frames shown, 8 ms after their present call returned
    want += [(s5["presented"], {"frames": 6, "shown": 4, "not_shown": 2,
                                "call_to_screen": {"n": 4, "median": 8.0, "p95": 8.0, "max": 8.0}}),
             (stats(parse(log2))["presented"]["shown"], 0)]
    want += [(r5["source"], "link"), (r5["ticks"], 10), (r5["pairs"], 5), (r5["off_tick"], 2), (r5["on_tick"], 60.0),
             (r5["ticks_after_last_frame"], 4), (r5["quiet_ms"], 1500.0),
             (r5["wait_after_refresh"], {"n": 5, "median": 0.05, "p95": 2.0, "max": 2.0})]
    bad = [(i, got, exp) for i, (got, exp) in enumerate(want) if got != exp]
    print("trace-stats selftest:", "PASS" if not bad else f"FAIL {bad}")
    return 0 if not bad else 1


def main(argv):
    """Command line: the figures of each log, as JSON (--json) or indented text."""
    if "--selftest" in argv:
        return selftest()
    refresh, as_json, t_from, t_to, paths, i = None, False, 0, None, [], 0
    while i < len(argv):
        a = argv[i]
        if a == "--refresh":
            refresh, i = float(argv[i + 1]), i + 1
        elif a == "--from":
            t_from, i = int(argv[i + 1]), i + 1
        elif a == "--to":
            t_to, i = int(argv[i + 1]), i + 1
        elif a == "--json":
            as_json = True
        else:
            paths.append(a)
        i += 1
    if not paths:
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 2
    for p in paths:
        with open(p, errors="replace") as fh:
            r = stats(parse(fh), refresh, t_from, t_to)
        print(json.dumps({"log": p, **r}, indent=None if as_json else 1))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
