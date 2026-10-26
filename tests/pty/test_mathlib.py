"""Real Mathlib project over a PTY (WP-15), run once per engine.

Skipped unless IDEIL_MATHLIB_DIR points at a built Mathlib project that has the check
files of scripts/mathlib-check.sh (which creates them):

    bash scripts/mathlib-check.sh --reuse-preflight      # once
    IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib python3 -m unittest tests/pty/test_mathlib.py -v

Opens Check/Basic.lean, waits for the engine label `✓` (180 s), asserts the goal of the
unsolved `by` in the goals pane and that no import or unknown-identifier error is shown.
The engines run one after the other (never two Mathlib-importing embedded instances).
"""

import os
import re
import signal
import sys
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

MATHLIB_DIR = os.environ.get("IDEIL_MATHLIB_DIR", "")
BASIC = os.path.join(MATHLIB_DIR, "Check", "Basic.lean") if MATHLIB_DIR else ""
IDLE_TIMEOUT = 180
TEST_TIMEOUT = IDLE_TIMEOUT + 60
COLS, ROWS = 120, 40
MSG_ROW, STATUS_ROW = ROWS - 2, ROWS - 1
GOAL_LINE, GOAL_COL = 11, 3
BAD = re.compile(r"[Uu]nknown (identifier|module|package)|object file .* does not exist|"
                 r"could not resolve import|lake setup-file (failed|timed out)")
ENGINES = [e.strip() for e in os.environ.get("IDEIL_TEST_ENGINES", "embedded,external").split(",")
           if e.strip()]
SKIP = (not MATHLIB_DIR and "IDEIL_MATHLIB_DIR not set") or \
       (not os.path.exists(BASIC) and "no %s (run scripts/mathlib-check.sh)" % BASIC) or ""


class _Timeout(Exception):
    pass


def _alarm(_sig, _frame):
    raise _Timeout("test exceeded %d s" % TEST_TIMEOUT)


def log(msg):
    sys.stderr.write("    [%s]\n" % msg)


@unittest.skipIf(SKIP, SKIP)
class _Mathlib:
    ENGINE = None

    def setUp(self):
        self.apps = []
        signal.signal(signal.SIGALRM, _alarm)
        signal.alarm(TEST_TIMEOUT)

    def tearDown(self):
        signal.alarm(0)
        for a in self.apps:
            a.dump("%s-%s" % (self.ENGINE, self.id().split(".")[-1]))
            a.close()

    def test_basic_goals(self):
        t0 = time.time()
        a = App(BASIC, COLS, ROWS, env={"IDEIL_ENGINE": self.ENGINE, "IDEIL_DEBOUNCE_MS": "0"})
        self.apps.append(a)
        a.wait_for(r"IDEIL  ", timeout=20)
        a.wait_until(lambda x: (self.ENGINE + " ✓") in x.row(STATUS_ROW), "engine idle", IDLE_TIMEOUT)
        log("%s: open Check/Basic.lean to idle %.2f s, app RSS %d MB"
            % (self.ENGINE, time.time() - t0, a.proc_rss() // 1024))
        self.assertIsNone(BAD.search(a.text()), a.text())
        a.send_keys("<F9>" + "<Down>" * (GOAL_LINE - 1) + "<Home>")  # Home = first non-blank (WP2-P2b), i.e. GOAL_COL
        a.wait_for(r"Ln %d, Col %d " % (GOAL_LINE, GOAL_COL))
        t = a.wait_for(r"⊢ a = b", timeout=30)
        self.assertIn("h₁ : a ≤ b", t)
        self.assertIn("inst✝ : PartialOrder α", t)
        self.assertIsNone(BAD.search(t), t)


for _e in ENGINES:
    _cls = type("TestMathlib_" + _e, (_Mathlib, unittest.TestCase), {"ENGINE": _e})
    globals()[_cls.__name__] = _cls
del _cls

if __name__ == "__main__":
    unittest.main()
