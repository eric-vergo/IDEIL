"""Kernel-check badges over a PTY (WP-07), embedded engine; E4b runs every case again under
the supervised engine (`KernelUISupervised`: the route and the check run in the worker, the
badges are the same).

    python3 -m unittest tests/pty/test_kernel.py -v

Each test copies its fixture into a temp dir, so nothing in the repo is edited.
The terminal is wide enough that the whole status bar is visible.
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
    sys.stderr.write("    [%s]\n" % msg)


class KernelUI(unittest.TestCase):
    ENGINE = "embedded"

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="ideil-kernel-")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            try:
                a.close()
            except Exception:
                pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, fixture, **env):
        path = os.path.join(self.tmp, fixture)
        shutil.copy(os.path.join(FIXTURES, fixture), path)
        e = {"IDEIL_ENGINE": self.ENGINE, "IDEIL_DEBOUNCE_MS": "0", "IDEIL_EVAL_GUARD": "off"}
        e.update(env)
        app = App(path, cols=COLS, rows=ROWS, env=e)
        self.apps.append(app)
        return app

    def status(self, app):
        return app.row(STATUS_ROW)

    def wait_status(self, app, needle, timeout):
        app.wait_until(lambda a: needle in self.status(a), "status %r" % needle, timeout=timeout)
        return self.status(app)

    def test_save_ok_verified(self):
        app = self.open("ok.lean")
        self.wait_status(app, self.ENGINE + " ✓", 30)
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
        app = self.open("sorry.lean")
        self.wait_status(app, self.ENGINE + " ✓", 30)
        app.send_keys("<C-s>")
        bar = self.wait_status(app, "check: declined", 15)
        self.assertIn("sorryAx", bar)

    def test_kernel_lean4lean(self):
        app = self.open("ok.lean", IDEIL_KERNEL="lean4lean")
        bar = self.wait_status(app, "kernel: lean4lean ✓", 30)
        log(bar.strip())

    def test_kernel_flag(self):
        # `--kernel` on the command line beats IDEIL_KERNEL
        wrapper = os.path.join(self.tmp, "ideil-l4l")
        with open(wrapper, "w") as f:
            f.write('#!/bin/sh\nexec "%s" --kernel lean4lean "$@"\n' % BIN)
        os.chmod(wrapper, 0o755)
        path = os.path.join(self.tmp, "ok.lean")
        shutil.copy(os.path.join(FIXTURES, "ok.lean"), path)
        app = App(path, cols=COLS, rows=ROWS, binary=wrapper,
                  env={"IDEIL_ENGINE": self.ENGINE, "IDEIL_KERNEL": "skip", "IDEIL_DEBOUNCE_MS": "0",
                       "IDEIL_EVAL_GUARD": "off"})
        self.apps.append(app)
        self.wait_status(app, "kernel: lean4lean ✓", 30)

    def test_kernel_skip(self):
        app = self.open("ok.lean", IDEIL_KERNEL="skip")
        self.wait_status(app, self.ENGINE + " ✓", 30)
        self.wait_status(app, "kernel: NONE", 5)

    def test_kernel_external(self):
        app = self.open("ok.lean", IDEIL_ENGINE="external", IDEIL_KERNEL="lean4lean")
        self.wait_status(app, "kernel: cpp (external)", 30)
        app.send_keys("<C-s>")
        self.wait_status(app, "check: n/a (external)", 10)


class KernelUISupervised(KernelUI):
    ENGINE = "supervised"


if __name__ == "__main__":
    unittest.main()
