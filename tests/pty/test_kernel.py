# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of the re-check's badge in the status bar (con-leche, the one second checker).

Runs with the embedded engine and again under the supervised engine (`KernelUISupervised`: the
re-check runs in the worker, the badges are the same). Each test copies its fixture
into a temporary directory, so nothing in the repository is edited. The terminal is wide enough that
the whole status bar is visible.

    python3 -m unittest tests/pty/test_kernel.py -v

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
from harness_py import App, BIN, ROOT  # noqa: E402

FIXTURES = os.path.join(ROOT, "tests", "fixtures")
COLS, ROWS = 160, 24
STATUS_ROW = ROWS - 1


def log(msg):
    """Write `msg` to stderr as an indented bracketed note."""
    sys.stderr.write("    [%s]\n" % msg)


class KernelUI(unittest.TestCase):
    ENGINE = "embedded"

    def setUp(self):
        """Create the temporary directory and the list of started apps."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-kernel-")
        self.apps = []

    def tearDown(self):
        """Close every app (ignoring errors) and remove the temporary directory."""
        for a in self.apps:
            try:
                a.close()
            except Exception:
                pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, fixture, **env):
        """Copy `fixture` into the temporary directory and start the app on it with this class's
        engine and extra environment `env`.
        """
        path = os.path.join(self.tmp, fixture)
        shutil.copy(os.path.join(FIXTURES, fixture), path)
        e = {"IDEIL_ENGINE": self.ENGINE, "IDEIL_DEBOUNCE_MS": "0", "IDEIL_EVAL_GUARD": "off"}
        e.update(env)
        app = App(path, cols=COLS, rows=ROWS, env=e)
        self.apps.append(app)
        return app

    def status(self, app):
        """The status bar row of `app` as a string."""
        return app.row(STATUS_ROW)

    def wait_status(self, app, needle, timeout):
        """Wait up to `timeout` seconds until the status bar contains `needle` and return the bar.
        """
        app.wait_until(lambda a: needle in self.status(a), "status %r" % needle, timeout=timeout)
        return self.status(app)

    def test_save_ok_verified(self):
        """A valid file is checked after opening and again after a save, ending at `check: con-leche
        ✓`.
        """
        app = self.open("ok.lean")
        self.wait_status(app, self.ENGINE + " idle", 30)
        # the automatic check after open finishes first; then a save re-checks
        self.wait_status(app, "check: con-leche ✓", 15)
        app.send_keys("<C-s>")
        t0 = time.time()
        # "pending"/"running" may be on screen for less than one poll
        try:
            app.wait_until(lambda a: "con-leche ✓" not in self.status(a), "re-check", timeout=2)
        except AssertionError:
            pass
        bar = self.wait_status(app, "check: con-leche ✓", 15)
        log("save -> badge %.2f s: %s" % (time.time() - t0, bar.strip()))

    def test_save_sorry_declined(self):
        """Saving a file that uses `sorry` says that nothing was re-checked, and why."""
        app = self.open("sorry.lean")
        self.wait_status(app, self.ENGINE + " idle", 30)
        app.send_keys("<C-s>")
        bar = self.wait_status(app, "check: skipped", 15)
        self.assertNotIn("not implemented yet", bar)

    def test_no_kernel_item(self):
        """The bar has no kernel item: Lean's kernel checks the file while it is elaborated and IDEiL
        shows no mark of its own for that; `IDEIL_KERNEL` changes nothing, and the old `--kernel`
        option is refused as an unknown argument.
        """
        app = self.open("ok.lean", IDEIL_KERNEL="skip")
        bar = self.wait_status(app, "check: con-leche ✓", 30)
        self.assertNotIn("kernel:", bar)
        # `--kernel` is no option of the editor: a usage error, nothing opened
        path = os.path.join(self.tmp, "ok.lean")
        r = subprocess.run([BIN, "--kernel", "skip", path], capture_output=True, text=True,
                           timeout=30, env=dict(os.environ, IDEIL_ENGINE=self.ENGINE))
        self.assertEqual(r.returncode, 2, r.stderr)
        self.assertIn("usage:", r.stderr)

    def test_deep_decide_no_answer(self):
        """A `decide +kernel` proof Lean's kernel accepts and con-leche's fuel cannot follow: the bar
        says con-leche gave no answer, and the tab has no tick and no rejection.
        """
        app = self.open("deep_decide.lean", IDEIL_STATUS_BAR="on")
        bar = self.wait_status(app, "check: no answer: fuel exhausted", 120)
        self.assertNotIn("✓", bar)
        self.assertNotIn("rejected", bar)

    def test_kernel_external(self):
        """With the external engine the bar has no kernel item and a save reports
        `check: n/a (external)`.
        """
        app = self.open("ok.lean", IDEIL_ENGINE="external")
        bar = self.wait_status(app, "check: n/a (external)", 30)
        self.assertNotIn("kernel:", bar)
        app.send_keys("<C-s>")
        self.wait_status(app, "check: n/a (external)", 10)


class KernelUISupervised(KernelUI):
    ENGINE = "supervised"


if __name__ == "__main__":
    unittest.main()
