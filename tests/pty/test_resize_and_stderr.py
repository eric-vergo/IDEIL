# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests that need more than the scenario step language: resize timing and the stderr log.

Covers a shrink and a grow back inside one tick, and the per-process stderr log file: a fresh file
in the private per-user folder, never in a shared folder and never an existing file; the files a
killed instance left are removed at a later start once they are a day old.

    python3 -m unittest discover -s tests/pty -p test_resize_and_stderr.py -v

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


class QA2Test(unittest.TestCase):
    def setUp(self):
        """Create a temporary directory holding a 40-line Lean file."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-resize-stderr-")
        self.apps = []
        self.path = os.path.join(self.tmp, "r.lean")
        with open(self.path, "w") as f:
            f.write("".join("def d%d : Nat := %d\n" % (i, i) for i in range(40)))

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=90, rows=30, **env):
        """Start the app on the file with the engine off and extra environment `env`, at `cols` x
        `rows` cells, and wait for the title bar.
        """
        e = {"IDEIL_ENGINE": "off"}
        e.update(env)
        a = App(self.path, cols, rows, env=e)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def test_shrink_grow_one_tick_repaints(self):
        """A shrink and a grow back to the same size inside one 100 ms tick must not leave the
        cut-off rows (and the status bar) blank until Ctrl-L: SIGWINCH forces a repaint."""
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
        """The per-process stderr log exists while the app runs (TMPDIR with a trailing slash gives
        no `//`) and an empty log is removed after SIGTERM.
        """
        b = self.open(TMPDIR=self.tmp + "/")  # trailing slash: no "//" in the name
        log = os.path.join(self.tmp, "ideil-stderr-%d.log" % b.pid)
        self.assertTrue(os.path.exists(log))
        b.signal(signal.SIGTERM)
        deadline = time.time() + 10
        while b.proc.isalive() and time.time() < deadline:
            b.pump()
            time.sleep(0.05)
        self.assertFalse(os.path.exists(log), "empty log left behind after SIGTERM")

    def test_stderr_log_never_in_a_shared_folder(self):
        """With TMPDIR a folder others may write (mode 1777, as /tmp) holding hard links named as the
        logs of the next processes, pointing at a file of the user's: the log goes to the private
        per-user folder instead, nothing new appears in the shared one and the linked file is
        unchanged."""
        shared = os.path.join(self.tmp, "shared")
        os.mkdir(shared)
        os.chmod(shared, 0o1777)
        victim = os.path.join(self.tmp, "victim.txt")
        with open(victim, "w") as f:
            f.write("mine\n")
        nxt = os.getpid()
        for p in range(nxt, nxt + 400):
            os.link(victim, os.path.join(shared, "ideil-stderr-%d.log" % p))
        before = sorted(os.listdir(shared))
        a = self.open(TMPDIR=shared, IDEIL_GUI_TRACE="1")
        a.send_keys("<C-End><C-Home>")
        time.sleep(0.5)
        a.send_keys("<C-q>")
        a.wait_exit()
        with open(victim) as f:
            self.assertEqual(f.read(), "mine\n", "the linked file was written")
        self.assertEqual(sorted(os.listdir(shared)), before, "a log appeared in the shared folder")

    def test_stderr_log_never_an_existing_file(self):
        """In a private TMPDIR whose `ideil-stderr-<pid>.log` names are taken (hard links to a file of
        the user's) for the next processes, the app creates a fresh `-<pid>-1.log` and never writes
        the existing file."""
        victim = os.path.join(self.tmp, "victim.txt")
        with open(victim, "w") as f:
            f.write("mine\n")
        priv = os.path.join(self.tmp, "priv")
        os.mkdir(priv, 0o700)
        nxt = os.getpid()
        for p in range(nxt, nxt + 400):
            os.link(victim, os.path.join(priv, "ideil-stderr-%d.log" % p))
        a = self.open(TMPDIR=priv)
        if not nxt <= a.pid < nxt + 400:
            self.skipTest("the app's pid %d is outside the planted names" % a.pid)
        self.assertTrue(os.path.exists(os.path.join(priv, "ideil-stderr-%d-1.log" % a.pid)),
                        "no fresh log beside the taken name")
        a.send_keys("<C-q>")
        a.wait_exit()
        with open(victim) as f:
            self.assertEqual(f.read(), "mine\n", "the existing file was written")

    def test_stale_files_of_gone_processes_removed_at_start(self):
        """At start the app removes the files of one process that a killed instance left in its TMPDIR
        (`ideil-stderr-<pid>.log`, `ideil-gui-geometry-<pid>.txt`; Ideil.UI.Launch.cleanStale) when they
        are a day old and their process is gone; it keeps a younger one, one of a live process and a
        file of any other name."""
        priv = os.path.join(self.tmp, "priv")
        os.mkdir(priv, 0o700)
        gone = subprocess.Popen(["/usr/bin/true"])
        gone.wait()
        old = time.time() - 2 * 86400
        names = {"stale": "ideil-stderr-%d.log" % gone.pid, "stale-gui": "ideil-gui-geometry-%d.txt" % gone.pid,
                 "young": "ideil-stderr-%d-1.log" % gone.pid, "live": "ideil-stderr-%d.log" % os.getpid(),
                 "other": "notes-%d.log" % gone.pid}
        for k, n in names.items():
            path = os.path.join(priv, n)
            open(path, "w").close()
            if k != "young":
                os.utime(path, (old, old))
        a = self.open(TMPDIR=priv)
        left = set(os.listdir(priv))
        a.send_keys("<C-q>")
        a.wait_exit()
        self.assertNotIn(names["stale"], left, "a day-old log of a gone process was kept")
        self.assertNotIn(names["stale-gui"], left, "a day-old file of a gone process was kept")
        for k in ("young", "live", "other"):
            self.assertIn(names[k], left, "the %s file was removed" % k)


if __name__ == "__main__":
    unittest.main()
