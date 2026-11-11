# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Terminal tests of two layout details with the VS Code chrome on.

The untitled tab of a new split group has no directory in its breadcrumbs, and the panel header hint
at 80 columns stops before the ` ⤢ ×` buttons.

    python3 -m unittest discover -s tests/pty -p test_f2r4.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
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
        """Create a temporary workspace holding a one-line `ok.lean` (the app's working directory is
        elsewhere).
        """
        # a workspace under the temp dir: the app's cwd (this repo) is another directory
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-f2r4-"))
        self.path = os.path.join(self.tmp, "ok.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=120, rows=30):
        """Start the app on `ok.lean` at `cols` x `rows` cells with the engine off and the chrome
        on, and wait for the editor.
        """
        a = App(self.path, cols, rows, env={"IDEIL_ENGINE": "off", "IDEIL_CHROME": "on"})
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        """Run the command-palette entry `title`: open the palette (F1), type the title, wait for it
        to show and press Enter on `a`.
        """
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys(title)
        a.wait_for(title)
        a.send_keys("<Enter>")

    def test_qa7_207_split_untitled_crumbs(self):
        """Split Editor Right opens an untitled tab whose breadcrumbs show the bare name, with no
        directory path.
        """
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
        """At 80 columns the scratchpad panel header ends with the elided hint then ` ⤢ ×`, not cut
        inside the hint.
        """
        a = self.open(cols=80, rows=24)
        self.palette(a, "Lean: Scratchpad")
        a.wait_for(r"\[Scratchpad\]")
        header = [r for r in a.text().split("\n") if "[Scratchpad]" in r][0]
        self.assertTrue(header.rstrip().endswith("⤢ ×"), header)
        self.assertNotIn("(Ente ⤢", header)
        self.assertIn("… ⤢ ×", header)
