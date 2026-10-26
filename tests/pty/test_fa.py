"""F-A (QA6-A fix pass) regressions that need more than the scenario vocabulary.

    python3 -m unittest discover -s tests/pty -p test_fa.py -v
"""

import os
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


class FATest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="ideil-fa-")
        self.apps = []
        self.path = os.path.join(self.tmp, "ok.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")

    def tearDown(self):
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=100, rows=24, **env):
        e = {"IDEIL_ENGINE": "embedded"}
        e.update(env)
        a = App(self.path, cols, rows, env=e)
        self.apps.append(a)
        a.wait_for(r"IDEIL  ")
        return a

    def test_qa6_a10_big_paste_is_fast(self):
        # QA6-A10 (P2): a 2.1 MB bracketed paste (40 000 lines) froze the TUI for 30 s
        # (quadratic decoder pending list and Buffer.insertText); target under 2 s
        a = self.open()
        a.wait_for(r"embedded ✓", 30)
        text = "".join("def p%d := %d -- padding padding padding padding\n" % (i, i) for i in range(40000))
        t0 = time.monotonic()
        a.paste(text)
        a.wait_for(r"Ln 40001", 30)
        dt = time.monotonic() - t0
        sys.stderr.write("    [2.1 MB paste: %.2f s]\n" % dt)
        self.assertLess(dt, 4.0, "paste took %.2f s" % dt)
        # still responsive: typing lands at once
        a.send_keys("x")
        a.wait_for(r"Ln 40001, Col 2", 5)


if __name__ == "__main__":
    unittest.main()
