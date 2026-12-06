# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""End-to-end editor tests over a pseudo-terminal.

The editor core runs with the engine off, so the status bar is deterministic: typing, saving and
reopening, navigation in a 5000-line file, resize and full redraw, the panes of a narrowing
terminal, the unsaved-changes quit confirmation, undo and redo, the key reference from the palette,
and the infoview with bracketed paste.

    python3 -m unittest discover -s tests/pty -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import signal
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, ROOT  # noqa: E402

FIXTURES = os.path.join(ROOT, "tests", "fixtures")
TEST_TIMEOUT = 60
TEXT_COL = 6  # 5-column gutter + 1 marker column


class _Timeout(Exception):
    pass


def _alarm(_sig, _frame):
    """SIGALRM handler: abort a test that has run longer than TEST_TIMEOUT seconds."""
    raise _Timeout("test exceeded %d s" % TEST_TIMEOUT)


class EditorTest(unittest.TestCase):
    def setUp(self):
        """Create the temporary directory and arm a TEST_TIMEOUT-second alarm for the test."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-pty-")
        self.apps = []
        signal.signal(signal.SIGALRM, _alarm)
        signal.alarm(TEST_TIMEOUT)

    def tearDown(self):
        """Disarm the alarm, dump each app's screen (named after the test), close the apps and
        remove the temporary directory.
        """
        signal.alarm(0)
        for a in self.apps:
            a.dump(self.id().split(".")[-1])
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def app(self, path, cols=80, rows=24, **kw):
        """Start the app on `path` at `cols` x `rows` cells with the engine off (unless `env` sets
        one) and wait for the title bar.
        """
        # editor-core tests: no engine, so the status bar is deterministic
        # (engine integration is covered by test_engine_ui.py)
        env = dict(kw.pop("env", None) or {})
        env.setdefault("IDEIL_ENGINE", "off")
        a = App(path, cols, rows, env=env, **kw)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def text_rows(self, a, n):
        """The text of the first `n` screen rows with the gutter and trailing blanks removed."""
        return [a.row(i)[TEXT_COL:].rstrip() for i in range(n)]

    def test_new_file_type_save_reopen(self):
        """Typing into a new file, saving with Ctrl-S, quitting and reopening shows the same text,
        with line numbers.
        """
        path = os.path.join(self.tmp, "new.lean")
        a = self.app(path)
        a.send_keys("def a := 1<Enter>def b := 2<Enter>-- héllo ∀")
        a.wait_for(r"Ln 3, Col 11")
        self.assertIn("*", a.row(23))
        a.send_keys("<C-s>")
        a.wait_for(r"Saved")
        App.assert_file(path, "def a := 1\ndef b := 2\n-- héllo ∀\n")
        self.assertNotIn("new.lean*", a.row(23))
        a.send_keys("<C-q>")
        self.assertEqual(a.wait_exit(), 0)

        b = self.app(path)
        b.wait_for(r"def b := 2")
        self.assertEqual(self.text_rows(b, 3), ["def a := 1", "def b := 2", "-- héllo ∀"])
        self.assertTrue(b.row(0).startswith("   1"))
        self.assertTrue(b.row(2).startswith("   3"))
        self.assertEqual(b.row(3).strip(), "")

    def test_big_file_navigation(self):
        """PgDn, Ctrl-End and Ctrl-Home move through the 5000-line fixture to the expected lines and
        columns.
        """
        a = self.app(os.path.join(FIXTURES, "big5k.lean"))
        a.wait_for(r"-- line 1\b")
        a.send_keys("<PgDn>" * 10)
        a.wait_for(r"Ln 221, Col 1 ")  # 1 + 10 pages of 22 rows
        a.send_keys("<C-End>")
        t = a.wait_for(r"Ln 5001, Col 23")
        self.assertIn("def last", t)
        rows = [a.row(i) for i in range(22)]
        last = [r for r in rows if "def last" in r]
        self.assertEqual(len(last), 1)
        self.assertTrue(last[0].startswith(" 5001  def last : Nat := 5000"))
        a.send_keys("<C-Home>")
        a.wait_for(r"Ln 1, Col 1 ")
        self.assertTrue(a.row(0).startswith("    1  -- line 1"))

    def test_narrow_terminal_panes(self):
        """A narrowing terminal shows fewer panes instead of cutting one off at its edge: the side
        bar goes below 100 columns, the infoview gives way down to its 20 columns before the editor
        goes under 30, and with the infoview at its minimum the editor has what is left.
        """
        cfg = os.path.join(self.tmp, "config")

        def infoview_col(x):
            """The infoview's border column on row 0 (its title follows it), or None."""
            i = x.row(0).find("\u2502 Infoview")
            return None if i < 0 else i

        def at(a, cols, side, info_w):
            """Resize to `cols` and wait for the side bar to be shown or not and the infoview
            `info_w` columns wide (0: hidden), its border on the screen's last columns."""
            a.resize(cols, 20)
            a.wait_until(lambda x: (x.row(0).lstrip().startswith("\u25b8") == side) and
                         (infoview_col(x) == (cols - info_w if info_w else None)),
                         "%d columns: side bar %s, infoview %d" % (cols, side, info_w))
        with open(cfg, "w") as f:
            f.write("sidebar = on\ninfoview = on\nsidebarWidth = 28\ninfoWidth = 40\n")
        a = self.app(os.path.join(FIXTURES, "ok.lean"), cols=120, rows=20,
                     env={"IDEIL_CONFIG": cfg})
        at(a, 120, True, 40)
        at(a, 99, False, 40)
        at(a, 60, False, 30)
        at(a, 57, False, 27)
        at(a, 56, False, 0)
        with open(cfg, "w") as f:
            f.write("sidebar = off\ninfoview = on\ninfoWidth = 20\n")
        b = self.app(os.path.join(FIXTURES, "ok.lean"), cols=45, rows=20,
                     env={"IDEIL_CONFIG": cfg})
        at(b, 45, False, 20)
        self.assertTrue(b.row(1).startswith("   2    constructor"))

    def test_resize_and_redraw(self):
        """After a resize the app repaints at the new size, and Ctrl-L restores a wiped screen
        identical to a fresh instance's.
        """
        path = os.path.join(FIXTURES, "big5k.lean")
        a = self.app(path, cols=120, rows=40)
        a.wait_for(r"-- line 38")
        a.resize(80, 24)
        # pyte shifts rows up on shrink; wait for the app's repaint at the new size
        a.wait_until(lambda x: x.row(0).startswith("    1  -- line 1")
                     and x.row(23).startswith("IDEiL  "), "repaint at 80x24")
        # wipe the terminal model; only a full redraw (Ctrl-L) can restore it
        a.stream.feed(b"\x1b[2J")
        self.assertEqual(a.text().strip(), "")
        a.send_keys("<C-l>")
        a.wait_until(lambda x: x.row(21).startswith("   22  -- line 22")
                     and x.row(23).startswith("IDEiL  "), "Ctrl-L redraw")
        # compare against a fresh instance started at 80x24
        fresh = self.app(path, cols=80, rows=24)
        fresh.wait_for(r"-- line 22")
        self.assertEqual(a.text(), fresh.text())
        self.assertTrue(a.row(23).startswith("IDEiL  "))
        self.assertNotIn("line 23", a.text())

    def test_dirty_quit_confirm(self):
        """Ctrl-Q on a dirty buffer asks for confirmation; Esc cancels, a second Ctrl-Q discards and
        exits without writing the file.
        """
        path = os.path.join(self.tmp, "q.lean")
        a = self.app(path)
        a.send_keys("x")
        a.wait_for(r"q\.lean\*")
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in .*\. Ctrl-S saves all, Tab then Enter discards, Esc cancels")
        a.send_keys("<Esc>")
        a.wait_for_not(r"Unsaved changes")
        a.send_keys("y")
        a.wait_for(r"xy")
        self.assertTrue(a.proc.isalive())
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes")
        a.send_keys("<C-q>")
        time.sleep(0.3)
        self.assertTrue(a.proc.isalive(), "a second Ctrl-Q does not answer the quit question")
        a.send_keys("<Tab><Enter>")
        self.assertEqual(a.wait_exit(), 0)
        self.assertFalse(os.path.exists(path))

    def test_undo_redo(self):
        """Consecutive typing is one undo step and a cursor movement starts a new one; Ctrl-Z and
        Ctrl-Y walk through the steps.
        """
        path = os.path.join(self.tmp, "u.lean")
        a = self.app(path)
        # Consecutive typing is one undo step; a movement starts a new one
        a.send_keys("abc<Left>d")
        a.wait_for(r"Col 4")
        self.assertEqual(self.text_rows(a, 1), ["abdc"])
        a.send_keys("<C-z>")
        a.wait_for(r"Col 3")
        self.assertEqual(self.text_rows(a, 1), ["abc"])
        a.send_keys("<C-z>")
        a.wait_for(r"Ln 1, Col 1 ")
        self.assertEqual(self.text_rows(a, 1), [""])
        a.send_keys("<C-y>")
        a.wait_for(r"Col 4")
        self.assertEqual(self.text_rows(a, 1), ["abc"])
        a.send_keys("<C-y>")
        a.wait_for(r"abdc")
        self.assertEqual(self.text_rows(a, 1), ["abdc"])

    def test_help_overlay(self):
        """The palette (F1) opens, its key-reference entry shows the key list, and Esc and a second
        F1 close the overlays.
        """
        # F1 opens the palette; the key reference is its "Help: Key Reference" entry
        a = self.app(os.path.join(FIXTURES, "ok.lean"))
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys("key ref<Enter>")
        a.wait_for(r"IDEiL keys")
        a.wait_for(r"Ctrl-S +File: Save")
        a.send_keys("<Esc>")
        a.wait_for_not(r"IDEiL keys")
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys("<F1>")
        a.wait_for_not(r"IDEiL commands")

    def test_goals_pane_and_paste(self):
        """F9 toggles the infoview, and a bracketed paste inserts both lines with the cursor at the
        end.
        """
        path = os.path.join(self.tmp, "p.lean")
        a = self.app(path)
        a.send_keys("<F9>")
        a.wait_for(r"│ Infoview")
        self.assertIn("No goals", a.text())
        a.send_keys("\x1b[200~theorem t :\r\n  True := trivial\x1b[201~")
        a.wait_for(r"Ln 2, Col 18")
        self.assertEqual(self.text_rows(a, 2)[1][:16], "  True := trivia")
        a.send_keys("<F9>")
        a.wait_for_not(r"Infoview")
        self.assertEqual(self.text_rows(a, 2), ["theorem t :", "  True := trivial"])


if __name__ == "__main__":
    unittest.main()
