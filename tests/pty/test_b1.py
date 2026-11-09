"""Round 4 B1: blueprint build / serve / stop / cancel in the terminal, on a fake toolchain
(tests/fixtures/blueprint/mkproj.sh: a Lake project with BlueprintMain.lean whose `lean-toolchain`
resolves, through ELAN_HOME, to a fake `lake` that prints progress, an error line, sleeps on the first
build, writes the site and serves at http://127.0.0.1:8123/ with a python3 grandchild).

    python3 -m unittest discover -s tests/pty -p test_b1.py -v

The embedded engine is on (the build hooks live in the engine bridge; `IDEIL_ENGINE=off` has none);
the fake `lake setup-file` fails, so the engine runs without a search path (a project warning).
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


def orphans(tag):
    r = subprocess.run(["pgrep", "-f", tag], capture_output=True, text=True)
    return r.stdout.split()


def ps(pids):
    if not pids:
        return ""
    return subprocess.run(["ps", "-o", "pid,ppid,stat,command", "-p", ",".join(pids)], capture_output=True, text=True).stdout


class B1BlueprintTest(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-b1-"))
        subprocess.run(["bash", MKPROJ, self.tmp], check=True, capture_output=True)
        self.proj = os.path.join(self.tmp, "proj")
        self.tag = "ideil-b1-" + os.path.basename(self.tmp)
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            a.close()
        for p in orphans(self.tag):
            subprocess.run(["kill", "-9", p])
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, cols=160, rows=40):
        prefix = subprocess.run(["lean", "--print-prefix"], capture_output=True, text=True).stdout.strip()
        env = {"IDEIL_ENGINE": "embedded", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"), "IDEIL_B1_TAG": self.tag}
        if prefix:
            env["PATH"] = os.path.join(prefix, "bin") + os.pathsep + os.environ.get("PATH", "")
        a = App(os.path.join(self.proj, "A.lean"), cols, rows, env=env)  # 160 cols: the check label leaves room for `| blueprint :8123`
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1")
        return a

    def palette(self, a, title):
        a.send_keys("<F1>")
        a.wait_for(r"IDEIL commands")
        a.send_keys(title)
        a.wait_for(title.replace("(", r"\(").replace(")", r"\)"))
        time.sleep(0.15)
        a.send_keys("<Enter>")

    def test_build_cancel_serve_open_stop(self):
        a = self.open()
        # the workspace has a blueprint: the plain status bar says so
        a.wait_for(r"\| blueprint", timeout=15)
        # 1. Build: the Build tab shows `vbp build: running`, the progress and the error line
        self.palette(a, "Blueprint: Build")
        a.wait_for(r"vbp build: running")
        a.wait_for(r"Blueprint: starting html-multi build")
        a.wait_for(r"error: blueprint/Chapter\.lean:3:1")
        self.assertIn("[Cancel]", a.text())
        # the fake build sleeps (`.slow` removed by it): cancel ends it with exit 130 and `cancelled`
        a.wait_until(lambda x: not os.path.exists(os.path.join(self.proj, ".slow")), ".slow consumed")
        self.palette(a, "Build: Cancel")
        a.wait_for(r"cancelled", timeout=15)
        a.wait_for(r"vbp build: exit 130")
        self.assertNotIn("[Cancel]", a.text())
        a.wait_until(lambda x: not orphans(self.tag), "the cancelled build's grandchild gone", timeout=5)
        self.assertFalse(os.path.exists(os.path.join(self.proj, "_out")))
        # 2. Build and Serve: the URL lands in the status bar
        self.palette(a, "Blueprint: Build and Serve")
        a.wait_for(r"\| blueprint :8123", timeout=15)
        a.wait_for(r"vbp serve: serving :8123")
        a.wait_until(lambda x: orphans(self.tag), "the fake preview server (python3 grandchild)")
        # 3. Open in Browser goes to IDEIL_OPEN_URL
        self.palette(a, "Blueprint: Open in Browser")
        a.wait_for(r"Opening http://127\.0\.0\.1:8123/ in the browser")
        opened = os.path.join(self.tmp, "opened.txt")
        a.wait_until(lambda x: os.path.exists(opened) and "http://127.0.0.1:8123/" in open(opened).read(), "opened.txt")
        # (Open in Web View is `guiOnly`: not in the terminal palette; its browser fallback is a stub test)
        # 4. Open: the site exists (written by the serve run) → B2 reads it (no manifest in the fake)
        self.palette(a, "Blueprint: Open")
        a.wait_for(r"Blueprint: No blueprint manifest at .*_out/site/html-multi")
        # 5. Stop Server: the item loses its port, the grandchild is gone, the panel says cancelled
        self.palette(a, "Blueprint: Stop Server")
        a.wait_for_not(r"\| blueprint :8123", timeout=15)  # (the panel keeps its `Preview URL` line)
        a.wait_for(r"\| blueprint ")
        a.wait_until(lambda x: not orphans(self.tag), "no fake server left", timeout=15)
        # 6. Build: Cancel with nothing running
        self.palette(a, "Build: Cancel")
        a.wait_for(r"No build running")
        # 7. quit: no descendant survives
        a.send_keys("<C-q>")
        a.wait_exit(15)
        self.assertEqual(orphans(self.tag), [], ps(orphans(self.tag)))

    def test_open_builds_first_and_quit_kills_server(self):
        a = self.open()
        a.wait_for(r"\| blueprint", timeout=15)
        os.remove(os.path.join(self.proj, ".slow"))  # a fast build this time
        # Open with no site: the build runs first, then B2 reads the site (the fake one has no
        # manifest: the reader says so instead of opening)
        self.palette(a, "Blueprint: Open")
        a.wait_for(r"vbp build")
        a.wait_for(r"Blueprint: No blueprint manifest at .*_out/site/html-multi", timeout=20)
        self.assertTrue(os.path.exists(os.path.join(self.proj, "_out", "site", "html-multi", "index.html")))
        # serve, then quit with the server up: onQuit cancels it (no orphan python3 / lake)
        self.palette(a, "Blueprint: Build and Serve")
        a.wait_for(r"\| blueprint :8123", timeout=15)
        a.wait_until(lambda x: orphans(self.tag), "the fake preview server")
        a.send_keys("<C-q>")
        a.wait_exit(15)
        deadline = time.time() + 5
        while orphans(self.tag) and time.time() < deadline:
            time.sleep(0.1)
        self.assertEqual(orphans(self.tag), [], ps(orphans(self.tag)))


if __name__ == "__main__":
    unittest.main()
