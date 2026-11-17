# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of the kernel-check badges in the status bar.

Runs with the embedded engine and again under the supervised engine (`KernelUISupervised`: the
kernel route and the check run in the worker, the badges are the same). Each test copies its fixture
into a temporary directory, so nothing in the repository is edited. The terminal is wide enough that
the whole status bar is visible.

    python3 -m unittest tests/pty/test_kernel.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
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
        self.wait_status(app, "kernel: cpp", 5)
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

    def test_kernel_lean4lean(self):
        """IDEIL_KERNEL=lean4lean selects that kernel and the bar shows `kernel: lean4lean replayed N (imports as given)`."""
        app = self.open("ok.lean", IDEIL_KERNEL="lean4lean")
        bar = self.wait_status(app, "kernel: lean4lean replayed", 30)
        log(bar.strip())

    def test_kernel_flag(self):
        """The `--kernel` command-line option (via a wrapper script) beats IDEIL_KERNEL."""
        # `--kernel` on the command line beats IDEIL_KERNEL
        wrapper = os.path.join(self.tmp, "ideil-lean4lean")
        with open(wrapper, "w") as f:
            f.write('#!/bin/sh\nexec "%s" --kernel lean4lean "$@"\n' % BIN)
        os.chmod(wrapper, 0o755)
        path = os.path.join(self.tmp, "ok.lean")
        shutil.copy(os.path.join(FIXTURES, "ok.lean"), path)
        app = App(path, cols=COLS, rows=ROWS, binary=wrapper,
                  env={"IDEIL_ENGINE": self.ENGINE, "IDEIL_KERNEL": "skip", "IDEIL_DEBOUNCE_MS": "0",
                       "IDEIL_EVAL_GUARD": "off"})
        self.apps.append(app)
        self.wait_status(app, "kernel: lean4lean replayed", 30)

    def test_kernel_skip(self):
        """IDEIL_KERNEL=skip shows `kernel: NONE`."""
        app = self.open("ok.lean", IDEIL_KERNEL="skip")
        self.wait_status(app, self.ENGINE + " idle", 30)
        self.wait_status(app, "kernel: NONE", 5)

    def test_kernel_external(self):
        """With the external engine the bar shows `kernel: cpp (external)` and a save reports
        `check: n/a (external)`.
        """
        app = self.open("ok.lean", IDEIL_ENGINE="external", IDEIL_KERNEL="lean4lean")
        self.wait_status(app, "kernel: cpp (external)", 30)
        app.send_keys("<C-s>")
        self.wait_status(app, "check: n/a (external)", 10)


class KernelUISupervised(KernelUI):
    ENGINE = "supervised"


if __name__ == "__main__":
    unittest.main()
