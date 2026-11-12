# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""QA-3 driver: the terminal `ideil` opening the documentation (Help: Documentation).

    python3 -I docs/qa/round7/tools/qa3_tui_docs.py <ideil-binary> <workdir>

Two runs through tests/pty/harness_py.py: with the viewer off (the browser fallback; IDEIL_OPEN_URL
points at a logger, so no browser starts) and with a fake viewer (IDEIL_VIEWER=force,
IDEIL_GUI_BIN = a logger script), then F1 / the palette with "Help: Documentation". Prints the
status and message rows and what each logger received. Run by hand, never by a suite. Python
because it drives the real `ideil` from outside the process through the pty harness (pexpect and
pyte), and there is no Lean equivalent.
"""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "tests", "pty"))
from harness_py import App  # noqa: E402

BIN, W = sys.argv[1], sys.argv[2]


def logger(name):
    """Write an executable script `name` in the work directory that appends its arguments to
    `name`.log, and return (script path, log path)."""
    s = os.path.join(W, name)
    log = s + ".log"
    with open(s, "w") as f:
        f.write("#!/bin/sh\necho \"$@\" >> '%s'\n" % log)
    os.chmod(s, 0o755)
    open(log, "w").close()
    return s, log


def run(title, env, log):
    """Start `ideil` on a small file with `env`, run Help: Documentation from the palette, print
    the last rows of the screen and the logger's contents."""
    p = os.path.join(W, "a.lean")
    open(p, "w").write("def x := 1\n")
    app = App(p, 110, 24, env=dict({"IDEIL_ENGINE": "off"}, **env), binary=BIN)
    time.sleep(1.0)
    app.send_keys("<F1>")  # F1: the command palette
    time.sleep(0.6)
    app.send_keys("Help: Documentation")
    time.sleep(0.6)
    app.send_keys("<Enter>")
    time.sleep(3.0)
    print("=" * 10, title)
    for r in app.text().split("\n")[-4:]:
        if r.strip():
            print("  >" + r.rstrip())
    print("  log:", open(log).read().strip() or "(nothing)")
    app.close()


os.makedirs(W, exist_ok=True)
open_s, open_log = logger("openurl")
view_s, view_log = logger("viewer")
run("viewer off: browser fallback", {"IDEIL_VIEWER": "off", "IDEIL_OPEN_URL": open_s}, open_log)
run("fake viewer", {"IDEIL_VIEWER": "force", "IDEIL_GUI_BIN": view_s, "IDEIL_OPEN_URL": open_s}, view_log)
