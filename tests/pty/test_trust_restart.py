# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Workspace trust is asked again at every engine restart, end to end in the terminal UI.

A trusted Lake project is open and elaborated (its file's `#eval` writes a marker). While the app runs,
the project's folder is renamed and a symbolic link to an untrusted folder takes its place, so the open
path now leads to another project whose file's `#eval` writes another marker. Neither the file reloaded
from disk nor Restart Engine may elaborate that project: the trust of the path, made canonical at that
moment, is the untrusted folder's, as it would be at a fresh open, so the tab goes to restricted mode at
the restart and the prompt names the new folder. The same with each engine that runs a project's code:
the supervised worker (a new process) and the built-in engine (in IDEiL's own process).

Each test starts the real `ideil` under the pty harness with a scratch trust file that records only the
first folder. Python because the tests drive the app from outside as a black box through a
pseudo-terminal (harness_py.py); Lean has no pty test stack here.
"""

import os
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


def make_project(path, marks, tag):
    """A Lake project at `path` whose lakefile and `A.lean` write `<marks>/lakefile-<tag>` and
    `<marks>/eval-<tag>` when they are elaborated."""
    os.makedirs(path)
    with open(os.path.join(path, "lakefile.lean"), "w") as f:
        f.write('import Lake\nopen Lake DSL\n#eval (IO.FS.writeFile "%s/lakefile-%s" "x" : IO Unit)\n'
                'package p\n' % (marks, tag))
    with open(os.path.join(path, "lean-toolchain"), "w") as f:
        f.write("leanprover/lean4:v4.35.0\n")
    with open(os.path.join(path, "A.lean"), "w") as f:
        f.write('#eval (do IO.FS.writeFile "%s/eval-%s" "x"; pure "ran %s" : IO String)\n'
                % (marks, tag, tag))


class TrustAtRestartTest(unittest.TestCase):
    """Restart Engine after a trusted folder was replaced by a link to an untrusted one."""

    def setUp(self):
        """`good` (trusted) and `evil` (not trusted), each a marker project; no app yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-trust-restart-"))
        self.marks = os.path.join(self.tmp, "marks")
        os.makedirs(self.marks)
        self.proj = os.path.join(self.tmp, "proj")
        self.evil = os.path.join(self.tmp, "evil")
        make_project(self.proj, self.marks, "good")
        make_project(self.evil, self.marks, "evil")
        self.trust = os.path.join(self.tmp, "trust")
        with open(self.trust, "w") as f:
            f.write(self.proj + "\n")
        self.app = None

    def tearDown(self):
        """Close the app and remove the folders."""
        if self.app is not None:
            self.app.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def swap_then_restart(self, engine):
        """Open `proj/A.lean` with `engine`, wait for its marker, swap the folder for a link to
        `evil`, run Restart Engine, and check that `evil` ran nothing and the tab is restricted."""
        self.app = a = App([self.proj, os.path.join(self.proj, "A.lean")], 160, 30,
                           env={"IDEIL_TRUST": self.trust, "IDEIL_ENGINE": engine,
                                "IDEIL_HOME": os.path.join(self.tmp, "home")})
        a.wait_start(r"IDEiL")
        a.wait_until(lambda _app: os.path.exists(os.path.join(self.marks, "eval-good")),
                     "the trusted project's #eval", timeout=180)
        os.rename(self.proj, self.proj + "-old")
        os.symlink(self.evil, self.proj)
        time.sleep(3)
        a.send_keys("<F1>")
        time.sleep(0.5)
        a.send_keys("Restart Engine")
        time.sleep(0.5)
        a.send_keys("<Enter>")
        # the prompt names the folder the link leads to, as a fresh open would
        a.wait_for(r"Trust evil\?", timeout=30)
        time.sleep(8)
        ran = sorted(m for m in os.listdir(self.marks) if m.endswith("evil"))
        self.assertEqual(ran, [], "the untrusted folder's code ran at the restart")
        with open(self.trust) as f:
            self.assertEqual(f.read(), self.proj + "\n", "the trust file changed")
        # the tab has no engine now, and says why (the file's text, evil's, is shown as read)
        self.assertIn("engine: - (restricted)", a.text())

    def test_supervised_restart_rechecks_trust(self):
        """The supervised engine: no new worker elaborates the untrusted folder."""
        self.swap_then_restart("supervised")

    def test_embedded_restart_rechecks_trust(self):
        """The built-in engine: IDEiL's own process does not elaborate the untrusted folder."""
        self.swap_then_restart("embedded")


if __name__ == "__main__":
    unittest.main()
