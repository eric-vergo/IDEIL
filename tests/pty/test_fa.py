# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal test that a very large bracketed paste stays fast.

    python3 -m unittest discover -s tests/pty -p test_fa.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


class FATest(unittest.TestCase):
    def setUp(self):
        """Create a temporary directory holding a one-line `ok.lean`."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-fa-")
        self.apps = []
        self.path = os.path.join(self.tmp, "ok.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=100, rows=24, **env):
        """Start the app on `ok.lean` at `cols` x `rows` cells with the embedded engine plus any
        extra environment, and wait for the title bar.
        """
        e = {"IDEIL_ENGINE": "embedded"}
        e.update(env)
        a = App(self.path, cols, rows, env=e)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    @staticmethod
    def cpu_seconds(pid):
        """CPU time (s) of process `pid` alone, from `ps -o time=` (`[hh:]mm:ss.cc`)."""
        r = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True,
                           text=True).stdout.strip()
        secs = 0.0
        for x in r.split(":") if r else []:
            secs = secs * 60 + float(x)
        return secs

    def test_qa6_a10_big_paste_is_fast(self):
        """A 2.1 MB bracketed paste (40 000 lines) lands within a few seconds and the editor stays
        responsive.
        """
        # QA6-A10 (P2): a 2.1 MB bracketed paste (40 000 lines) froze the TUI for 30 s
        # (quadratic decoder pending list and Buffer.insertText); target under 2 s.
        # The limit is on the app's own CPU time, not on wall time: on a loaded machine the wall
        # time is the scheduler's (the pty holds a few kB, so the writer and the app take turns
        # thousands of times; 106 s with 72 busy processes on 24 cores, for the same work). The
        # supervised engine elaborates in its worker, a child process, so the app's CPU time is
        # the paste's work alone.
        a = self.open(IDEIL_ENGINE="supervised")
        a.wait_for(r"supervised ✓", 60)
        text = "".join("def p%d := %d -- padding padding padding padding\n" % (i, i) for i in range(40000))
        c0, t0 = self.cpu_seconds(a.pid), time.monotonic()
        a.paste(text)
        a.wait_for(r"Ln 40001", 300)
        cpu, dt = self.cpu_seconds(a.pid) - c0, time.monotonic() - t0
        sys.stderr.write("    [2.1 MB paste: %.2f s CPU, %.2f s wall]\n" % (cpu, dt))
        self.assertLess(cpu, 4.0, "paste took %.2f s of CPU" % cpu)
        # still responsive: typing lands at once
        a.send_keys("x")
        a.wait_for(r"Ln 40001, Col 2", 5)


if __name__ == "__main__":
    unittest.main()
