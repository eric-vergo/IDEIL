"""Round 4 final fix round (pass F) regressions in the terminal: the Open Folder prompt resolves a
typed relative path against the listed folder (QA7-404), a Lean -> Markdown -> Lean tab switch
keeps the supervised worker (QA7-405, its pid unchanged; with IDEIL_MATHLIB_DIR also on a Mathlib
file), the `≡` menu's picks are in the palette's recently used list (QA7-401), Rename Symbol on a
keyword says so (QA7-407).

    python3 -m unittest discover -s tests/pty -p test_fr4.py -v
"""

import os
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

MATHLIB_DIR = os.environ.get("IDEIL_MATHLIB_DIR", "")
MATHLIB_FILE = os.path.join(MATHLIB_DIR, "PreflightMathlib.lean") if MATHLIB_DIR else ""
CTRL_PGDN, CTRL_PGUP = "\x1b[6;5~", "\x1b[5;5~"


def log(msg):
    sys.stderr.write("    [%s]\n" % msg)


class FR4Test(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-fr4-"))
        for d in ("sA", "sB"):
            os.makedirs(os.path.join(self.tmp, d))
        self.path = os.path.join(self.tmp, "sA", "Main.lean")
        with open(self.path, "w") as f:
            f.write("theorem t : 1 = 1 := rfl\n\ndef a : Nat := 1\n")
        self.md = os.path.join(self.tmp, "sA", "Notes.md")
        with open(self.md, "w") as f:
            f.write("# Notes\n\ntext\n")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, paths, engine="off", cols=120, rows=40, extra=None):
        env = {"IDEIL_ENGINE": engine, "IDEIL_COMMAND_BAR": None}
        env.update(extra or {})
        a = App(paths, cols, rows, env=env)
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1", timeout=20)
        time.sleep(0.3)
        return a

    @staticmethod
    def click(a, col, row):
        a.proc.send(("\x1b[<0;%d;%dM\x1b[<0;%d;%dm" % (col, row, col, row)).encode())
        time.sleep(0.35)

    @staticmethod
    def cell_of(a, needle):
        for i, r in enumerate(a.text().split("\n")):
            if needle in r:
                return r.index(needle) + 1, i + 1
        raise AssertionError("%r not on screen:\n%s" % (needle, a.text()))

    def menu_item(self, a, menu, item):
        self.click(a, 7, 1)
        a.wait_for(r"Terminal")
        c, r = self.cell_of(a, " " + menu + " ")
        self.click(a, c + 1, r)
        a.wait_for(item)
        c, r = self.cell_of(a, item)
        self.click(a, c, r)

    def test_qa7_404_relative_path_in_open_folder(self):
        a = self.open(self.path)
        self.menu_item(a, "File", "Open Folder…")
        a.wait_for(r"\[Open this folder\]")
        a.send_keys("../sB/")
        a.wait_for(r"> " + self.tmp + "/sB/")
        a.send_keys("<Enter>")
        a.wait_for(r"Workspace: sB")

    def test_qa7_401_menu_tree_pick_in_mru(self):
        a = self.open(self.path)
        self.menu_item(a, "View", "Toggle Sidebar")
        time.sleep(0.3)
        a.send_keys("<F1>")
        a.wait_for(r"recently used")
        rows = [r for r in a.text().split("\n") if "Toggle Sidebar" in r]
        self.assertTrue(rows and "recently used" in rows[0], a.text())

    def test_qa7_407_rename_on_keyword(self):
        a = self.open(self.path)
        a.send_keys("<F2>")
        a.wait_for(r"Nothing to rename here")

    def _switch_keeps_worker(self, lean, md, timeout):
        a = self.open([lean, md], engine=None, extra={"IDEIL_DEBOUNCE_MS": "0"})
        status = lambda: a.text().split("\n")[-1]
        a.wait_until(lambda x: "supervised ✓" in status(), "engine idle", timeout)
        workers = lambda: sorted(p for p, c in a.descendants() if c == "ideil-engine")
        first = workers()
        self.assertEqual(len(first), 1, first)
        seen = set(first)
        for _ in range(2):
            a.proc.send(CTRL_PGDN.encode())
            a.wait_for(r"engine: -")
            time.sleep(1.0)
            seen |= set(workers())
            a.proc.send(CTRL_PGUP.encode())
            a.wait_until(lambda x: "supervised ✓" in status(), "engine idle again", timeout)
            t0 = time.time()
            while time.time() - t0 < 3:
                seen |= set(workers())
                time.sleep(0.25)
        rss = a.proc_rss() // 1024
        log("worker pids %r over two Lean -> Markdown -> Lean switches; app RSS %d MB" % (sorted(seen), rss))
        self.assertEqual(seen, set(first), "worker replaced: %r" % sorted(seen))
        return a

    def test_qa7_405_switch_keeps_supervised_worker(self):
        self._switch_keeps_worker(self.path, self.md, 60)

    @unittest.skipUnless(os.path.exists(MATHLIB_FILE), "IDEIL_MATHLIB_DIR/PreflightMathlib.lean not available")
    def test_qa7_405_switch_keeps_mathlib_worker(self):
        md = os.path.join(self.tmp, "QaSoak.md")
        with open(md, "w") as f:
            f.write("# soak\n")
        self._switch_keeps_worker(MATHLIB_FILE, md, 240)


if __name__ == "__main__":
    unittest.main()
