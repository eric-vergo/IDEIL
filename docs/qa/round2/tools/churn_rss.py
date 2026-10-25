"""Constant-size churn: RSS of ideil while the document size stays fixed (QA round 2).

    python3 docs/qa/round2/tools/churn_rss.py [rounds] [engine] [fixture]

Opens a copy of the fixture (default tests/fixtures/big5k.lean), then repeats: type 40 chars, Backspace 40,
Ctrl-Z/Ctrl-Y a few times, arrows. The document never grows, so RSS must level off once
the undo stack (1000 snapshots) is full. Prints one RSS sample (KB) per round.
"""
import os
import shutil
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tests", "pty"))
from harness_py import App  # noqa: E402

rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 60
engine = sys.argv[2] if len(sys.argv) > 2 else "off"
tmp = tempfile.mkdtemp(prefix="ideil-churn-")
path = os.path.join(tmp, "c.lean")
fixture = sys.argv[3] if len(sys.argv) > 3 else os.path.join(ROOT, "tests", "fixtures", "big5k.lean")
shutil.copy(fixture, path)
a = App(path, 120, 40, env={"IDEIL_ENGINE": engine})
a.wait_for(r"IDEIL  ")
samples = []
try:
    for r in range(rounds):
        for _ in range(10):
            a.send_keys("abcdefghij" * 4 + "<BS>" * 40 + "<C-z><C-y><Down><Right>")
            time.sleep(0.05)
            a.pump()
        time.sleep(0.3)
        a.pump()
        samples.append(a.proc_rss())
        print(r, samples[-1], flush=True)
finally:
    a.close()
    shutil.rmtree(tmp, ignore_errors=True)
third = samples[len(samples) * 2 // 3:]
print("first %d max %d last %d; last third min %d max %d" % (samples[0], max(samples), samples[-1], min(third), max(third)))
