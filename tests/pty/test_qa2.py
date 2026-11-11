"""WP-13 (QA round 2) regressions that need more than the scenario vocabulary:
QA1-12 (shrink and grow within one tick) and the per-process stderr log.

    python3 -m unittest discover -s tests/pty -p test_qa2.py -v
"""

import os
import shutil
import signal
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


class QA2Test(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="ideil-qa2-")
        self.apps = []
        self.path = os.path.join(self.tmp, "r.lean")
        with open(self.path, "w") as f:
            f.write("".join("def d%d : Nat := %d\n" % (i, i) for i in range(40)))

    def tearDown(self):
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=90, rows=30, **env):
        e = {"IDEIL_ENGINE": "off"}
        e.update(env)
        a = App(self.path, cols, rows, env=e)
        self.apps.append(a)
        a.wait_for(r"IDEiL  ")
        return a

    def test_shrink_grow_one_tick_repaints(self):
        """QA1-12: a shrink and a grow back to the same size inside one 100 ms tick left the
        cut-off rows (and the status bar) blank until Ctrl-L. SIGWINCH now forces a repaint."""
        a = self.open()
        a.wait_until(lambda x: "IDEiL  " in x.row(29), "status bar", 5)
        a.resize(50, 10)
        a.resize(90, 30)  # same tick: the app sees no size change
        a.wait_until(lambda x: "IDEiL  " in x.row(29), "status bar after shrink+grow", 3)
        a.wait_until(lambda x: "def d20 " in x.text(), "rows below the shrunk height", 3)

    def test_stderr_log_per_process(self):
        """stderr goes to $TMPDIR/ideil-stderr-<pid>.log while raw (was a fixed
        /tmp/ideil-stderr.log shared by all instances); an empty log is removed on exit."""
        a = self.open(TMPDIR=self.tmp)
        log = os.path.join(self.tmp, "ideil-stderr-%d.log" % a.pid)
        self.assertTrue(os.path.exists(log), "no per-process log at %s" % log)
        self.assertFalse(os.path.islink(log))
        a.send_keys("<C-q>")
        a.wait_exit()
        self.assertFalse(os.path.exists(log), "empty log left behind")

    def test_stderr_log_removed_after_sigterm(self):
        b = self.open(TMPDIR=self.tmp + "/")  # trailing slash: no "//" in the name
        log = os.path.join(self.tmp, "ideil-stderr-%d.log" % b.pid)
        self.assertTrue(os.path.exists(log))
        b.signal(signal.SIGTERM)
        deadline = time.time() + 10
        while b.proc.isalive() and time.time() < deadline:
            b.pump()
            time.sleep(0.05)
        self.assertFalse(os.path.exists(log), "empty log left behind after SIGTERM")


if __name__ == "__main__":
    unittest.main()
