# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Research probe (round 7, S1 scale test): the terminal `ideil` on one file of a large project.

    python3 docs/research/round7/s1/tui_pnt.py <project dir> <file> <query> [cols rows]

Through tests/pty/harness_py.py (supervised engine, the project's Lake workspace): the time to the
first screen, to the first engine progress (`⟳`) and to idle (`✓`); then the echo latency of 20
keystrokes typed at the end of the first line while the engine re-elaborates (the time from sending
a key to the screen showing it); then Find in Files for <query>: the time to the first result row
and to the final count. Prints one `name value` line per measurement and the screen at each stage.
Run by hand. Python because it drives the real `ideil` through tests/pty/harness_py.py (pexpect
and pyte) from outside the process under test, and there is no Lean equivalent.
"""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "tests", "pty"))
from harness_py import App  # noqa: E402


def status(app):
    """The last non-blank screen row (the status bar)."""
    rows = [r for r in app.text().split("\n") if r.strip()]
    return rows[-1] if rows else ""


def dump(app, title):
    """Print the screen under the heading `title`."""
    print("=" * 10, title)
    for r in app.text().split("\n"):
        if r.strip():
            print("  |" + r.rstrip())
    sys.stdout.flush()


def until(app, pred, timeout):
    """Seconds until pred(app) holds, polling every 10 ms; None after `timeout` seconds."""
    t0 = time.monotonic()
    while time.monotonic() - t0 < timeout:
        app.pump()
        if pred(app):
            return time.monotonic() - t0
        time.sleep(0.01)
    return None


def main():
    """Open the file, measure the stages above and print them."""
    proj, f, query = sys.argv[1], sys.argv[2], sys.argv[3]
    cols, rows = (int(sys.argv[4]), int(sys.argv[5])) if len(sys.argv) > 5 else (160, 45)
    t0 = time.monotonic()
    app = App([proj, os.path.join(proj, f)], cols, rows, env={"IDEIL_ENGINE": "supervised"})
    first = until(app, lambda a: os.path.basename(f) in a.text(), 60)
    print("first_screen_s", None if first is None else round(time.monotonic() - t0, 2))
    busy = until(app, lambda a: "⟳" in status(a), 120)
    print("first_progress_s", None if busy is None else round(time.monotonic() - t0, 2))
    idle = until(app, lambda a: "✓" in status(a), 1800)
    print("idle_s", None if idle is None else round(time.monotonic() - t0, 2))
    dump(app, "idle")
    # keystrokes at the end of line 1 (a comment or `module`): each triggers a re-elaboration
    app.send_keys("<C-Home><End>")
    time.sleep(0.5)
    lat = []
    for i in range(20):
        before = app.text().count("q")
        t = time.monotonic()
        app.send_keys("q")
        d = until(app, lambda a, b=before: a.text().count("q") > b, 5)
        lat.append(None if d is None else round(d * 1000, 1))
        time.sleep(0.15)
    ok = sorted(x for x in lat if x is not None)
    print("echo_ms", lat)
    if ok:
        print("echo_median_ms", ok[len(ok) // 2], "max_ms", ok[-1])
    dump(app, "after typing")
    app.send_keys("<C-z>" * 20)
    time.sleep(0.5)
    app.send_keys("<A-F>")
    time.sleep(0.5)
    app.send_keys(query)
    t = time.monotonic()
    app.send_keys("<Enter>")
    hit = until(app, lambda a: query in "\n".join(a.text().split("\n")[2:]) and "result" in a.text(), 60)
    print("search_first_s", None if hit is None else round(hit, 2))
    done = until(app, lambda a: "running" not in a.text() and "searching" not in a.text().lower(), 60)
    print("search_done_s", None if done is None else round(time.monotonic() - t, 2))
    dump(app, "search")
    app.close()


if __name__ == "__main__":
    main()
