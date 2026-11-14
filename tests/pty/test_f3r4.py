# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests driven by real SGR mouse input: menus, dialogs and the Open Folder prompt.

Covers the Close Tab placeholder staying writable after Open Folder, a menu taller than the screen
scrolling (View at 120x24), the status bar's panel menu opening the menu tree when the command bar
is hidden (80x24), `[Save]` on the Close Tab dialog saving and closing the tab, and the Open Folder
prompt starting at the workspace root.

    python3 -m unittest discover -s tests/pty -p test_f3r4.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import re
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402


class F3R4Test(unittest.TestCase):
    def setUp(self):
        """Create a temporary workspace with `Main.lean` and `B.lean` (the app's working directory
        is elsewhere).
        """
        # a workspace under the temp dir: the app's cwd (this repo) is another directory
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-f3r4-"))
        self.path = os.path.join(self.tmp, "Main.lean")
        with open(self.path, "w") as f:
            f.write("def a : Nat := 1\n")
        with open(os.path.join(self.tmp, "B.lean"), "w") as f:
            f.write("def b : Nat := 2\n")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, paths=None, cols=120, rows=40):
        """Start the app on `paths` (default Main.lean) at `cols` x `rows` cells with the engine off
        and the default command bar, and wait for the editor.
        """
        # the real default: the command bar at 100+ columns (unenv IDEIL_COMMAND_BAR), plain bar
        a = App(paths or self.path, cols, rows, env={"IDEIL_ENGINE": "off", "IDEIL_COMMAND_BAR": None})
        self.apps.append(a)
        a.wait_start(r"Ln 1, Col 1")
        time.sleep(0.3)
        return a

    @staticmethod
    def click(a, col, row, button="left"):
        """1-based cell, SGR 1006 press + release."""
        b = {"left": 0, "right": 2}[button]
        a.proc.send(("\x1b[<%d;%d;%dM\x1b[<%d;%d;%dm" % (b, col, row, b, col, row)).encode())
        time.sleep(0.35)

    @staticmethod
    def wheel(a, col, row, down=True, n=1):
        """Send `n` SGR mouse wheel events (down or up) at the 1-based cell (`col`, `row`) and let
        the app settle.
        """
        for _ in range(n):
            a.proc.send(("\x1b[<%d;%d;%dM" % (65 if down else 64, col, row)).encode())
            time.sleep(0.05)
        time.sleep(0.3)

    @staticmethod
    def cell_of(a, needle):
        """1-based (col, row) of the first occurrence of `needle` on screen."""
        for i, r in enumerate(a.text().split("\n")):
            if needle in r:
                return r.index(needle) + 1, i + 1
        raise AssertionError("%r not on screen:\n%s" % (needle, a.text()))

    def menu_item(self, a, menu, item):
        """Open ≡ ▸ menu ▸ item by mouse (the bar's ≡ at (7, 1))."""
        self.click(a, 7, 1)
        a.wait_for(r"Terminal")
        c, r = self.cell_of(a, " " + menu + " ")
        self.click(a, c + 1, r)
        c, r = self.cell_of(a, item)
        return c, r

    def test_qa7_301_placeholder_writable_after_open_folder(self):
        """After Close Tab (leaving an untitled tab) and Open Folder by mouse, the prompt starts at
        the workspace root, the workspace is set and the tab is writable.
        """
        a = self.open()
        c, r = self.menu_item(a, "File", "Close Tab")
        self.click(a, c, r)
        a.wait_for(r"untitled\.lean")
        c, r = self.menu_item(a, "File", "Open Folder…")
        self.click(a, c, r)
        a.wait_for(r"\[Open this folder\]")
        # QA7-310: the prompt starts at the workspace root, not the process cwd (this repo)
        top = a.text().split("\n")[0]
        self.assertIn("> " + self.tmp + "/", top)
        self.assertNotIn("Github", top)
        c, r = self.cell_of(a, "[Open this folder]")
        self.click(a, c, r)
        a.wait_for(r"Workspace: " + os.path.basename(self.tmp))
        status = a.text().split("\n")[-1]
        self.assertNotIn("read-only", status)
        self.assertNotIn("outside it", a.text())
        a.send_keys("y")
        a.wait_for(r"untitled\.lean\*|Ln 1, Col 2")
        self.assertIn("y", a.text().split("\n")[1])

    def test_qa7_302_view_menu_scrolls_at_24_rows(self):
        """At 24 rows the View menu shows scroll arrows and a `more` count, and the mouse wheel
        brings its last item into view where a click runs it.
        """
        a = self.open(rows=24)
        self.click(a, 7, 1)
        a.wait_for(r"Terminal")
        c, r = self.cell_of(a, " View ")
        self.click(a, c + 1, r)
        a.wait_for(r"Toggle Sidebar")
        rows = a.text().split("\n")
        self.assertIn("▲", rows[0])
        self.assertIn("more", rows[23])
        self.assertIn("▼", rows[23])
        self.assertNotIn("Redraw Screen", a.text())
        # the wheel brings the tail into view: step until the `▼ … more` mark is gone, however
        # many entries the menu has (bounded)
        for _ in range(40):
            if not re.search(r"▼ \d+ more", a.text().split("\n")[23]):
                break
            self.wheel(a, 25, 10, down=True, n=1)
        self.assertNotRegex(a.text().split("\n")[23], r"▼ \d+ more")
        a.wait_for(r"Redraw Screen")
        rows = a.text().split("\n")
        self.assertIn("▲", rows[0])
        self.assertIn("more", rows[0])
        c, r = self.cell_of(a, "Redraw Screen")
        self.assertEqual(r, 23)  # the last body row (the ▼ row below it)
        self.click(a, c, r)
        a.wait_for_not(r"Redraw Screen")
        self.assertIn("def a : Nat := 1", a.text())

    def test_qa7_303_status_menu_opens_the_tree_without_the_bar(self):
        """At 80 columns, with no command bar, a right click on the status bar opens a panel menu
        from which the menu tree (File, Close Tab) is reachable.
        """
        a = self.open(cols=80, rows=24)
        self.assertNotIn("≡", a.text().split("\n")[0])
        self.click(a, 10, 24, "right")
        a.wait_for(r"Key Reference")
        c, r = self.cell_of(a, " Menu ")
        self.assertLess(r, self.cell_of(a, "Problems")[1])
        self.click(a, c + 1, r)
        a.wait_for(r"Blueprint")
        c, r = self.cell_of(a, " File ")
        self.click(a, c + 1, r)
        a.wait_for(r"Open Folder…")
        c, r = self.cell_of(a, "Close Tab")
        self.click(a, c, r)
        a.wait_for(r"untitled\.lean")

    def test_qa7_305_close_dialog_save_closes_the_tab(self):
        """`[Save]` on the Close Tab dialog of a modified tab writes the file and closes the tab."""
        a = self.open([self.path, os.path.join(self.tmp, "B.lean")])
        a.send_keys("x")
        a.wait_for(r"Main\.lean\*")
        c, r = self.menu_item(a, "File", "Close Tab")
        self.click(a, c, r)
        a.wait_for(r"Close Tab")
        c, r = self.cell_of(a, "[Save]")
        self.click(a, c + 1, r)
        a.wait_for(r"Saved .*Main\.lean")
        a.wait_until(lambda app: "B.lean —" in app.text().split("\n")[0] and "Main.lean" not in app.text().split("\n")[1], "the tab closed")
        self.assertNotIn("Main.lean ", a.text().split("\n")[-1])  # the status names B.lean
        with open(self.path) as f:
            self.assertEqual(f.read(), "xdef a : Nat := 1\n")
