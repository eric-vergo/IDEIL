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
import stat
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, make_copy, recovery_path  # noqa: E402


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
        """QA9-609: after Restore from Recovery Copy and Save, the copy is gone. (The copy is of
        another workspace root, so the start does not restore it by itself and the file's open
        offers it.)"""
        env = {"IDEIL_RECOVERY": "on", "IDEIL_HOME": os.path.join(self.tmp, "home")}
        copy = recovery_path(self.path, env)
        os.makedirs(os.path.dirname(copy))
        with open(copy, "wb") as f:
            f.write(make_copy("file", os.path.realpath(self.path), "/elsewhere", "def a := 2\n"))
        a = self.open(env)
        a.wait_for(r"Recovery copy from a crash")
        a.send_keys("<F1>Restore from Recovery Copy<Enter>")
        a.wait_for(r"Restored R\.lean")
        a.send_keys("<C-s>")
        a.wait_for(r"Saved")
        a.wait_until(lambda x: not os.path.exists(copy), "the copy removed", 5)
        with open(self.path) as f:
            self.assertEqual(f.read(), "def a := 2\n")

    def check_settings_on_signal(self, sig):
        """A setting toggled just before `sig` (well inside the 2 s debounce) is in the config."""
        cfg = os.path.join(self.tmp, "config")
        a = self.open({"IDEIL_CONFIG": cfg})
        a.send_keys("<F1>Toggle Math Preview<Enter>")
        a.wait_for(r"[Mm]ath preview")
        a.signal(sig)
        self.wait_dead(a)
        self.assertTrue(os.path.exists(cfg), "the config was written")
        with open(cfg) as f:
            self.assertIn("mathPreview = off", f.read())
        self.assertEqual(a.proc.wait() if a.proc.isalive() else a.proc.exitstatus, 128 + sig)

    def test_settings_written_on_sigterm(self):
        """QA9-608: SIGTERM writes the changed settings before the app ends."""
        self.check_settings_on_signal(signal.SIGTERM)

    def test_settings_written_on_sighup(self):
        """QA9-608: SIGHUP writes the changed settings before the app ends."""
        self.check_settings_on_signal(signal.SIGHUP)

    def check_worker_ends(self, end, env=None):
        """The supervised engine's worker is gone within 5 s of `end(app)` ending the app."""
        a = self.open(dict({"IDEIL_ENGINE": "supervised"}, **(env or {})))
        a.wait_until(lambda x: any(c.startswith("ideil-engine") for _, c in x.descendants()),
                     "the worker started", 20)
        kids = [p for p, _ in a.descendants()]
        end(a)
        self.wait_dead(a)
        deadline = time.time() + 5
        while any(alive(p) for p in kids) and time.time() < deadline:
            time.sleep(0.1)
        self.assertEqual([p for p in kids if alive(p)], [], "children left: %s" % kids)

    def test_no_child_after_quit(self):
        """QA9-604: a normal quit leaves no child."""
        self.check_worker_ends(lambda a: a.send_keys("<C-q>"))

    def test_no_child_after_sigterm(self):
        """QA9-604: SIGTERM leaves no child."""
        self.check_worker_ends(lambda a: a.signal(signal.SIGTERM))

    def test_no_child_after_sighup(self):
        """QA9-604: SIGHUP leaves no child."""
        self.check_worker_ends(lambda a: a.signal(signal.SIGHUP))

    def test_no_child_after_sigint(self):
        """QA9-604: SIGINT leaves no child."""
        self.check_worker_ends(lambda a: a.signal(signal.SIGINT))

    def test_worker_ends_after_sigkill(self):
        """QA9-604: after `kill -9` of the app the worker sees its input close and exits."""
        self.check_worker_ends(lambda a: a.signal(signal.SIGKILL))

    def test_no_child_after_quit_slow_elan(self):
        """QA9-604 (a): a loose file while elan never answers (a fake `lean` that sleeps first
        on PATH, no ELAN_TOOLCHAIN): the worker never waits on elan, and nothing outlives a quit."""
        fake = os.path.join(self.tmp, "fakebin")
        os.makedirs(fake)
        lean = os.path.join(fake, "lean")
        with open(lean, "w") as f:
            f.write("#!/bin/sh\nsleep 60\n")
        os.chmod(lean, os.stat(lean).st_mode | stat.S_IEXEC)
        env = {"ELAN_TOOLCHAIN": None, "LEAN_SYSROOT": None,
               "PATH": fake + os.pathsep + os.environ.get("PATH", "")}
        self.check_worker_ends(lambda a: a.send_keys("<C-q>"), env)


if __name__ == "__main__":
    unittest.main()
