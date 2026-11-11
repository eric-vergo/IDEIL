"""Round 4 F-2 (QA-2 fix pass) regressions in the terminal: the untitled tab of a new split
group has no directory in its breadcrumbs (QA7-207), and the panel header hint at 80 columns
stops before ` ⤢ ×` (QA7-205). (The reader's `[Open in Web View]` row, QA7-204, went with the
reader in round 5 B7.)

    python3 -m unittest discover -s tests/pty -p test_f2r4.py -v
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


class F2R4Test(unittest.TestCase):
    def setUp(self):
        # a workspace under the temp dir: the app's cwd (this repo) is another directory
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-f2r4-"))
        self.path = os.path.join(self.tmp, "ok.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=120, rows=30):
        a = App(self.path, cols, rows, env={"IDEIL_ENGINE": "off", "IDEIL_CHROME": "on"})
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys(title)
        a.wait_for(title)
        a.send_keys("<Enter>")

    def test_qa7_207_split_untitled_crumbs(self):
        a = self.open()
        self.palette(a, "Split Editor Right")
        a.wait_for(r"untitled-1\.lean")
        text = a.text()
        self.assertNotIn("Users ›", text)
        self.assertNotIn("IDEiL › untitled", text)
        # the breadcrumbs row of the focused (right) group shows the bare name
        rows = [r for r in text.split("\n") if "untitled-1.lean" in r and "›" not in r.split("untitled-1.lean")[0].split("│")[-1]]
        self.assertTrue(rows, text)

    def test_qa7_205_hint_before_buttons_80_cols(self):
        a = self.open(cols=80, rows=24)
        self.palette(a, "Lean: Scratchpad")
        a.wait_for(r"\[Scratchpad\]")
        header = [r for r in a.text().split("\n") if "[Scratchpad]" in r][0]
        self.assertTrue(header.rstrip().endswith("⤢ ×"), header)
        self.assertNotIn("(Ente ⤢", header)
        self.assertIn("… ⤢ ×", header)
