# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Terminal tests of four interface behaviours, one of them with the supervised worker.

The Open Folder prompt resolves a typed relative path against the listed folder. A Lean, Markdown,
Lean tab switch keeps the supervised worker (its pid is unchanged; with IDEIL_MATHLIB_DIR set, also
on a Mathlib file). The menu bar's picks appear in the palette's recently used list. Rename Symbol
on a keyword says there is nothing to rename.

    python3 -m unittest discover -s tests/pty -p test_fr4.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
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
    """Write `msg` to stderr as an indented bracketed note."""
    sys.stderr.write("    [%s]\n" % msg)


class FR4Test(unittest.TestCase):
    def setUp(self):
        """Create a temporary workspace with folders `sA` and `sB`, a Lean file and a Markdown file
        in `sA`.
        """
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
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, paths, engine="off", cols=120, rows=40, extra=None):
        """Start the app on `paths` with the given engine mode (None: the default) and extra
        environment, at `cols` x `rows` cells, and wait for the editor.
        """
        env = {"IDEIL_ENGINE": engine, "IDEIL_COMMAND_BAR": None}
        env.update(extra or {})
        a = App(paths, cols, rows, env=env)
        self.apps.append(a)
        a.wait_for(r"Ln 1, Col 1", timeout=20)
        time.sleep(0.3)
        return a

    @staticmethod
    def click(a, col, row):
        """Send an SGR left click at the 1-based cell (`col`, `row`) and let the app settle."""
        a.proc.send(("\x1b[<0;%d;%dM\x1b[<0;%d;%dm" % (col, row, col, row)).encode())
        time.sleep(0.35)

    @staticmethod
    def cell_of(a, needle):
        """The 1-based (column, row) of the first occurrence of `needle` on the screen; raises
        AssertionError if absent.
        """
        for i, r in enumerate(a.text().split("\n")):
            if needle in r:
                return r.index(needle) + 1, i + 1
        raise AssertionError("%r not on screen:\n%s" % (needle, a.text()))

    def menu_item(self, a, menu, item):
        """Open the menu bar's `menu` by mouse and click its entry `item`."""
        self.click(a, 7, 1)
        a.wait_for(r"Terminal")
        c, r = self.cell_of(a, " " + menu + " ")
        self.click(a, c + 1, r)
        a.wait_for(item)
        c, r = self.cell_of(a, item)
        self.click(a, c, r)

    def test_qa7_404_relative_path_in_open_folder(self):
        """A relative path typed in the Open Folder prompt (`../sB/`) is resolved against the listed
        folder and opens that workspace.
        """
        a = self.open(self.path)
        self.menu_item(a, "File", "Open Folder…")
        a.wait_for(r"\[Open this folder\]")
        a.send_keys("../sB/")
        a.wait_for(r"> " + self.tmp + "/sB/")
        a.send_keys("<Enter>")
        a.wait_for(r"Workspace: sB")

    def test_qa7_401_menu_tree_pick_in_mru(self):
        """An item picked through the menu bar is marked `recently used` when the palette is next
        opened.
        """
        a = self.open(self.path)
        self.menu_item(a, "View", "Toggle Sidebar")
        time.sleep(0.3)
        a.send_keys("<F1>")
        a.wait_for(r"recently used")
        rows = [r for r in a.text().split("\n") if "Toggle Sidebar" in r]
        self.assertTrue(rows and "recently used" in rows[0], a.text())

    def test_qa7_407_rename_on_keyword(self):
        """F2 (Rename Symbol) with the cursor on a keyword reports `Nothing to rename here`."""
        a = self.open(self.path)
        a.send_keys("<F2>")
        a.wait_for(r"Nothing to rename here")

    def _switch_keeps_worker(self, lean, md, timeout):
        """Open `lean` and `md` with the supervised engine and switch tabs with Ctrl-PgDn/Ctrl-PgUp
        twice, asserting the one `ideil-engine` worker pid never changes; `timeout` bounds the wait
        for the engine to be idle. Returns the app.
        """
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
        """Switching between a Lean and a Markdown tab keeps the same supervised worker."""
        self._switch_keeps_worker(self.path, self.md, 60)

    @unittest.skipUnless(os.path.exists(MATHLIB_FILE), "IDEIL_MATHLIB_DIR/PreflightMathlib.lean not available")
    def test_qa7_405_switch_keeps_mathlib_worker(self):
        """The same tab switch keeps the worker on a Mathlib file (needs IDEIL_MATHLIB_DIR with
        PreflightMathlib.lean; otherwise skipped).
        """
        md = os.path.join(self.tmp, "QaSoak.md")
        with open(md, "w") as f:
            f.write("# soak\n")
        self._switch_keeps_worker(MATHLIB_FILE, md, 240)


if __name__ == "__main__":
    unittest.main()
