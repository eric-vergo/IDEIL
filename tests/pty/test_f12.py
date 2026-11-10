"""Round 5 F-12: the terminal fixes of the QA-1 + QA-2 pass (docs/status/WP5-F12.md).

* QA8-106: with `IDEIL_ENGINE=off` the blueprint is still detected (`| blueprint` in the status bar) and
  Blueprint: Open serves the site (the engine-off bridge keeps the build and blueprint parts).
* QA8-105: with `IDEIL_VIEWER=off` the message names that reason, then the browser opens the served URL.

    python3 -m unittest discover -s tests/pty -p test_f12.py -v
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
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_engine_off_blueprint_open_viewer_off(self):
        env = {"IDEIL_ENGINE": "off", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"), "IDEIL_VIEWER": "off"}
        a = App(os.path.join(self.proj, "A.lean"), 160, 40, env=env)
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        a.wait_for(r"\| blueprint", timeout=15)  # QA8-106: detected without an engine
        a.send_keys("<F1>")
        a.wait_for(r"IDEIL commands")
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
