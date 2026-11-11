# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Terminal tests of the blueprint commands with the engine off and with the viewer disabled.

With `IDEIL_ENGINE=off` the blueprint is still detected (`| blueprint` in the status bar) and
Blueprint: Open serves the site, because the engine-off bridge keeps the build and blueprint parts.
With `IDEIL_VIEWER=off` the message names that reason and then the browser opener receives the
served URL.

    python3 -m unittest discover -s tests/pty -p test_f12.py -v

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
from harness_py import App, ROOT  # noqa: E402

MKPROJ = os.path.join(ROOT, "tests", "fixtures", "blueprint", "mkproj.sh")


class F12EngineOffBlueprintTest(unittest.TestCase):
    def setUp(self):
        """Build a temporary fake blueprint project with a built site newer than its sources."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-f12-"))
        subprocess.run(["bash", MKPROJ, self.tmp], check=True, capture_output=True)
        self.proj = os.path.join(self.tmp, "proj")
        os.remove(os.path.join(self.proj, ".slow"))
        shutil.copytree(os.path.join(ROOT, "tests", "fixtures", "blueprint", "_out"), os.path.join(self.proj, "_out"))
        for d, _, fs in os.walk(os.path.join(self.proj, "_out")):  # a site newer than its sources (B9)
            for f in fs:
                os.utime(os.path.join(d, f))
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_engine_off_blueprint_open_viewer_off(self):
        """With the engine off the blueprint is detected, and Blueprint: Open says the viewer is
        disabled and hands the served URL to the browser opener.
        """
        env = {"IDEIL_ENGINE": "off", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"), "IDEIL_VIEWER": "off"}
        a = App(os.path.join(self.proj, "A.lean"), 160, 40, env=env)
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        a.wait_for(r"\| blueprint", timeout=15)  # QA8-106: detected without an engine
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys("Blueprint: Open")
        a.wait_for(r"Blueprint: Open")
        time.sleep(0.15)
        a.send_keys("<Enter>")
        a.wait_for(r"Viewer disabled \(IDEIL_VIEWER=off\); opening in the browser", timeout=15)  # QA8-105
        self.assertNotIn("No Verso blueprint", a.text())
        opened = os.path.join(self.tmp, "opened.txt")
        a.wait_until(lambda x: os.path.exists(opened), "the browser opener ran")
        self.assertRegex(open(opened).read(), r"^http://127\.0\.0\.1:\d+/")


if __name__ == "__main__":
    unittest.main()
