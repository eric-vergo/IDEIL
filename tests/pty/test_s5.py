"""Round 6 S5: resident blueprint builds in the terminal, on a fake toolchain
(tests/fixtures/blueprint/mkproj.sh with IDEIL_MKPROJ_RESIDENT=1: the project's VersoBlueprint has
`vbp build --resident`, and the fake `lake` then runs a session that serves one build per stdin line,
logging `request <line>` to IDEIL_FAKE_LAKE_LOG).

    python3 -m unittest discover -s tests/pty -p test_s5.py -v

Blueprint: Build starts one session (`lake exe vbp build --verbose --reproducible --resident`); a
later build of a changed chapter is a `build` request to the same process, Rebuild (force) a
`build --full` request; the trace names the mode; quitting ends the session.
The one-shot path (no `--resident` in the project's VersoBlueprint) is test_b1.py / test_f12.py.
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
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-s5-"))
        subprocess.run(["bash", MKPROJ, self.tmp], check=True, capture_output=True,
                       env=dict(os.environ, IDEIL_MKPROJ_RESIDENT="1"))
        self.proj = os.path.join(self.tmp, "proj")
        self.log = os.path.join(self.tmp, "lake.log")
        self.trace = os.path.join(self.tmp, "trace.txt")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            a.close()
        pidf = os.path.join(self.proj, ".resident.pid")
        if os.path.exists(pidf):
            subprocess.run(["kill", "-9", open(pidf).read().strip()])
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self):
        prefix = subprocess.run(["lean", "--print-prefix"], capture_output=True, text=True).stdout.strip()
        env = {"IDEIL_ENGINE": "embedded", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"), "IDEIL_FAKE_LAKE_LOG": self.log,
               "IDEIL_BLUEPRINT_TRACE": self.trace}
        if prefix:
            env["PATH"] = os.path.join(prefix, "bin") + os.pathsep + os.environ.get("PATH", "")
        a = App(os.path.join(self.proj, "A.lean"), 160, 40, env=env)
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys(title)
        a.wait_for(title.replace("(", r"\(").replace(")", r"\)"))
        a.send_keys("<Enter>")

    def lines(self, path, prefix):
        if not os.path.exists(path):
            return []
        return [l for l in open(path).read().splitlines() if l.startswith(prefix)]

    def test_resident_session(self):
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
