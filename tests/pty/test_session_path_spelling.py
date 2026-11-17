# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal test that a session is found again when its folder is reached by another path spelling.

A.lean and B.lean open under `/tmp/<dir>/proj` and Ctrl-Q saves the session; relaunching on A.lean
spelled `/private/tmp/<dir>/proj/A.lean` gets B's tab back (one session file, keyed on the real
path). Skipped unless /tmp resolves to /private/tmp (macOS).

    python3 -m unittest discover -s tests/pty -p test_session_path_spelling.py -v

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


@unittest.skipUnless(os.path.realpath("/tmp") == "/private/tmp", "needs /tmp -> /private/tmp (macOS)")
class FVSessionSpellingTest(unittest.TestCase):
    def setUp(self):
        """Create `/tmp/<dir>/proj` with A.lean and B.lean and the session directory path."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-fv-", dir="/tmp")
        self.proj = os.path.join(self.tmp, "proj")
        os.makedirs(self.proj)
        with open(os.path.join(self.proj, "A.lean"), "w") as f:
            f.write("def a := 1\n")
        with open(os.path.join(self.proj, "B.lean"), "w") as f:
            f.write("def b := 2\n")
        self.sessions = os.path.join(self.tmp, "sessions")
        self.apps = []

    def tearDown(self):
        """Dump each app's screen, close it and remove the temporary directory."""
        for a in self.apps:
            a.dump("fvr4-%s" % self.id().split(".")[-1])
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, paths):
        """Start the app on `paths` with the engine off and the temporary session directory; does
        not wait for the editor.
        """
        a = App(paths, 100, 30, env={"IDEIL_ENGINE": "off", "IDEIL_SESSION": self.sessions})
        self.apps.append(a)
        return a

    def test_qa7_501_other_spelling_restores_the_tabs(self):
        """Quitting with two tabs saves one session file, and launching on the same file under the
        `/private` spelling restores both tabs without a second session file.
        """
        a = self.open([os.path.join(self.proj, "A.lean"), os.path.join(self.proj, "B.lean")])
        a.wait_for(r"A\.lean  B\.lean")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        files = os.listdir(self.sessions)
        self.assertEqual(len(files), 1, files)
        private = "/private" + self.proj
        b = self.open([os.path.join(private, "A.lean")])
        b.wait_for(r"A\.lean  B\.lean", timeout=10)
        b.send_keys("<C-q>")
        b.wait_exit(10)
        # still one session file: both spellings share it
        self.assertEqual(sorted(os.listdir(self.sessions)), files)


if __name__ == "__main__":
    unittest.main()
