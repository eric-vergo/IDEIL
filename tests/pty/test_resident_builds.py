# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of resident blueprint builds, on a fake toolchain.

The project comes from tests/fixtures/blueprint/mkproj.sh with IDEIL_MKPROJ_RESIDENT=1: its
VersoBlueprint has `vbp build --resident`, and the fake `lake` then runs a session that serves one
build per stdin line, logging `request <line>` to IDEIL_FAKE_LAKE_LOG. Blueprint: Build starts one
session (`lake exe vbp build --verbose --reproducible --resident`); a later build of a changed
chapter is a `build` request to the same process, Rebuild (force) a `build --full` request; the
trace names the mode; quitting ends the session. The one-shot path (no `--resident`) is covered by
test_blueprint_commands.py and test_blueprint_engine_off.py.

    python3 -m unittest discover -s tests/pty -p test_resident_builds.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, ROOT  # noqa: E402

MKPROJ = os.path.join(ROOT, "tests", "fixtures", "blueprint", "mkproj.sh")


class S5ResidentTest(unittest.TestCase):
    def setUp(self):
        """Build a temporary fake resident blueprint project and choose the log and trace file
        paths.
        """
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-resident-"))
        subprocess.run(["bash", MKPROJ, self.tmp], check=True, capture_output=True,
                       env=dict(os.environ, IDEIL_MKPROJ_RESIDENT="1"))
        self.proj = os.path.join(self.tmp, "proj")
        self.log = os.path.join(self.tmp, "lake.log")
        self.trace = os.path.join(self.tmp, "trace.txt")
        self.apps = []

    def tearDown(self):
        """Close every app, kill a resident session left running and remove the temporary directory.
        """
        for a in self.apps:
            a.close()
        pidf = os.path.join(self.proj, ".resident.pid")
        if os.path.exists(pidf):
            subprocess.run(["kill", "-9", open(pidf).read().strip()])
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self):
        """Start the app on the project's A.lean with the fake toolchain first on PATH, the fake
        lake log and the blueprint trace enabled, and wait for the editor.
        """
        prefix = os.environ.get("IDEIL_SUITE_TOOLCHAIN_DIR", "")  # the pinned toolchain (home_isolate)
        env = {"IDEIL_ENGINE": "embedded", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"), "IDEIL_FAKE_LAKE_LOG": self.log,
               "IDEIL_BLUEPRINT_TRACE": self.trace}
        if prefix:
            env["PATH"] = os.path.join(prefix, "bin") + os.pathsep + os.environ.get("PATH", "")
        a = App(os.path.join(self.proj, "A.lean"), 160, 40, env=env)
        self.apps.append(a)
        a.wait_start(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        """Run the command-palette entry `title`: open the palette (F1), type the title, wait for it
        to show and press Enter on `a`.
        """
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys(title)
        a.wait_for(title.replace("(", r"\(").replace(")", r"\)"))
        a.send_keys("<Enter>")

    def lines(self, path, prefix):
        """The lines of the file `path` that start with `prefix` (empty if the file does not exist).
        """
        if not os.path.exists(path):
            return []
        return [l for l in open(path).read().splitlines() if l.startswith(prefix)]

    def test_resident_session(self):
        """The first build starts one resident session, a changed chapter and a forced rebuild are
        requests to that same process, the trace names each mode, and quitting ends the session.
        """
        a = self.open()
        a.wait_for(r"\| blueprint", timeout=15)
        # 1. the first build starts the session and ends at its first `done` line
        self.palette(a, "Blueprint: Build")
        a.wait_for(r"vbp resident: done exit=0 mode=full", timeout=20)
        starts = self.lines(self.log, "lake exe vbp build")
        self.assertEqual(starts, ["lake exe vbp build --verbose --reproducible --resident"], starts)
        a.wait_until(lambda x: any("mode resident (new session)" in l for l in self.lines(self.trace, "build 1 start")),
                     "trace: new session")
        a.wait_until(lambda x: self.lines(self.trace, "build 1 ended: exit 0"), "trace: build 1 ended")
        # 2. a changed chapter: a `build` request to the same process
        with open(os.path.join(self.proj, "blueprint", "Chapter.lean"), "a") as f:
            f.write("-- edited\n")
        self.palette(a, "Blueprint: Build")
        a.wait_for(r"vbp resident: done exit=0 mode=chapters", timeout=20)
        self.assertEqual(self.lines(self.log, "request"), ["request build"])
        self.assertEqual(len(self.lines(self.log, "lake exe vbp build")), 1)
        a.wait_until(lambda x: any(l.endswith("mode resident") or " mode resident @" in l
                                   for l in self.lines(self.trace, "build 2 start")), "trace: resident")
        # 3. Rebuild (force): `build --full`, same process
        self.palette(a, "Blueprint: Rebuild (force)")
        a.wait_until(lambda x: self.lines(self.log, "request build --full"), "request build --full", timeout=20)
        a.wait_until(lambda x: self.lines(self.trace, "build 3 ended: exit 0"), "trace: build 3 ended", timeout=20)
        self.assertEqual(len(self.lines(self.log, "lake exe vbp build")), 1)
        # 4. quit: the session ends with the app
        pid = open(os.path.join(self.proj, ".resident.pid")).read().strip()
        alive = lambda: subprocess.run(["kill", "-0", pid], capture_output=True).returncode == 0
        self.assertTrue(alive())
        a.send_keys("<C-q>")
        a.wait_exit(15)
        a.wait_until(lambda x: not alive(), "the session ended", timeout=10)


if __name__ == "__main__":
    unittest.main()
