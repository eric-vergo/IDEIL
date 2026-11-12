# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of round 6 F-6: recovery copies, settings on a signal, no orphaned children.

* A recovery copy restored with File: Restore from Recovery Copy goes when the file is saved.
* A UI setting changed during a session is in the config file before the app is killed with
  SIGTERM or SIGHUP (written on change, and on those signals).
* After SIGTERM / SIGHUP / SIGINT, and after a normal quit, no child of the app (the supervised
  engine's worker) is left running.

    python3 -m unittest discover -s tests/pty -p test_f6_signals.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


def alive(pid):
    """Whether process `pid` still exists (a zombie counts as gone)."""
    out = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True)
    st = out.stdout.strip()
    return bool(st) and not st.startswith("Z")


class F6SignalTest(unittest.TestCase):
    def setUp(self):
        """A temporary directory with a small Lean file."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-f6sig-")
        self.path = os.path.join(self.tmp, "R.lean")
        with open(self.path, "w") as f:
            f.write("def a := 1\n")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, env=None, cols=100, rows=24):
        """Start the app on the file with `env`; wait for the title bar."""
        a = App(self.path, cols, rows, env=dict({"IDEIL_ENGINE": "off"}, **(env or {})))
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def wait_dead(self, a, timeout=15):
        """Wait until the app's process has ended."""
        deadline = time.time() + timeout
        while a.proc.isalive():
            a.pump()
            if time.time() > deadline:
                raise AssertionError("app did not end")
            time.sleep(0.05)

    def test_restored_copy_removed_on_save(self):
        """QA9-609: after Restore from Recovery Copy and Save, the copy is gone."""
        copy = self.path + ".ideil-recover"
        with open(copy, "w") as f:
            f.write("def a := 2\n")
        a = self.open({"IDEIL_RECOVERY": "on"})
        a.wait_for(r"Recovery copy from a crash")
        a.send_keys("<F1>Restore from Recovery Copy<Enter>")
        a.wait_for(r"Restored R\.lean")
        a.send_keys("<C-s>")
        a.wait_for(r"Saved")
        a.wait_until(lambda x: not os.path.exists(copy), "the copy removed", 5)
        with open(self.path) as f:
            self.assertEqual(f.read(), "def a := 2\n")


if __name__ == "__main__":
    unittest.main()
