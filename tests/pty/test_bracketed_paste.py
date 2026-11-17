# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of bracketed pastes: a very large one stays fast, one that pauses stays one.

    python3 -m unittest discover -s tests/pty -p test_bracketed_paste.py -v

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
from harness_py import App, PASTE_START, PASTE_END  # noqa: E402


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
        # A 2.1 MB bracketed paste (40 000 lines) must not freeze the TUI (no quadratic decoder
        # pending list or Buffer.insertText); target under 2 s.
        # The limit is on the app's own CPU time, not on wall time: on a loaded machine the wall
        # time is the scheduler's (the pty holds a few kB, so the writer and the app take turns
        # thousands of times; 106 s with 72 busy processes on 24 cores, for the same work). The
        # supervised engine elaborates in its worker, a child process, so the app's CPU time is
        # the paste's work alone.
        a = self.open(IDEIL_ENGINE="supervised")
        a.wait_for(r"supervised idle", 60)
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

    def test_paste_with_a_pause_stays_one_paste(self):
        """A bracketed paste whose writer pauses in the middle, longer than the app's read timeout,
        is still one paste: its second half is pasted, not typed (typed, `\\beta ` becomes `β ` and
        `(` gets its `)`), and the saved file holds the pasted text exactly.
        """
        # Under load the writer of a 2 MB paste stalled for more than the 50 ms read timeout; the
        # timeout ended the paste and its rest arrived as typed keys (minutes of CPU, altered text).
        a = self.open(IDEIL_ENGINE="off")
        first, second = "x1 := \\alpha (\n", "y2 := \\beta (\n"
        a.proc.send((PASTE_START + first).encode("utf-8"))
        time.sleep(0.6)
        a.proc.send((second + PASTE_END).encode("utf-8"))
        a.wait_for(r"Ln 3, Col 1", 30)
        a.send_keys("<C-s>")
        a.wait_for(r"Saved", 30)
        with open(self.path, encoding="utf-8") as f:
            self.assertEqual(f.read(), first + second + "def a : Nat := 1\n")


if __name__ == "__main__":
    unittest.main()
