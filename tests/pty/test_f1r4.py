"""Round 4 F-1 (QA-1 fix pass) regressions in the terminal: the path prompt's typed folder
(QA7-103) and Open File with no folder (QA7-113).

    python3 -m unittest discover -s tests/pty -p test_f1r4.py -v
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, BIN  # noqa: E402


class F1R4Test(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-f1r4-"))
        os.makedirs(os.path.join(self.tmp, "proj"))
        self.path = os.path.join(self.tmp, "ok.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, path, cols=120, rows=30):
        a = App(path, cols, rows, env={"IDEIL_ENGINE": "off"})
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        a.send_keys("<F1>")
        a.wait_for(r"IDEIL commands")
        a.send_keys(title)
        a.wait_for(title)
        a.send_keys("<Enter>")

    def test_qa7_103_typed_folder_checked(self):
        # QA7-103 (P2): a non-existent typed folder became the workspace (and a recent project);
        # an absolute path typed after the prefilled one gave `/private/tmp//tmp/rok`
        a = self.open(self.path)
        self.palette(a, "Open Folder")
        a.wait_for(r"Open folder \(a click or Tab")
        a.send_keys("nosuchdir<Enter>")
        a.wait_for(r"No such folder: .*nosuchdir")
        self.assertIn("Open folder", a.text())  # the prompt stays open
        # an absolute path after what is there starts again at `/`
        a.send_keys("/" + os.path.join(self.tmp, "proj") + "<Enter>")
        a.wait_for(r"Workspace: proj")

    def test_qa7_113_open_file_no_folder(self):
        # QA7-113 (P3): Open File with no folder open set no root; now the file's folder is the root
        # started in `/` (as from Finder): no folder
        a = App(["-c", "cd / && exec '%s'" % BIN], 120, 30, env={"IDEIL_ENGINE": "off"}, binary="/bin/bash")
        self.apps.append(a)
        a.wait_for(r"Welcome")
        self.palette(a, "Open File")
        a.wait_for(r"Open file \(a click or Tab")
        a.send_keys("/" + self.path + "<Enter>")
        a.wait_for(r"Workspace: ideil-f1r4-")
        a.wait_for(r"ok\.lean")


if __name__ == "__main__":
    unittest.main()
