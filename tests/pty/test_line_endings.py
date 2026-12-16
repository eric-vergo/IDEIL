# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of the end-of-line sequence: one per document, LF or CRLF, as in VS Code.

    python3 -m unittest discover -s tests/pty -p test_line_endings.py -v

The real `ideil` binary opens files with CRLF, mixed and lone CR line ends; the tests edit them,
undo and redo, change the sequence through the status bar item and the command palette, save,
and compare the bytes on disk. Opening and quitting without an edit leaves the file as it was. A
file with a lone CR, which Lean reads differently than the editor shows it, opens modified and
says why; only a save writes it.

Python because the tests drive the real binary through a pseudo-terminal from outside the process
under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this repository.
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


class LineEndingsTest(unittest.TestCase):
    def setUp(self):
        """Create a private temporary directory for the test's files."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-eol-")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write(self, name, data):
        """Write the bytes `data` to `name` in the temporary directory; return its path."""
        p = os.path.join(self.tmp, name)
        with open(p, "wb") as f:
            f.write(data)
        return p

    @staticmethod
    def read(path):
        """The bytes of the file at `path`."""
        with open(path, "rb") as f:
            return f.read()

    def open(self, path, chrome=True):
        """Start the app on `path` (no engine, 140 x 30 cells, the VS Code status items when
        `chrome`) and wait for the title bar."""
        a = App(path, 140, 30, env={"IDEIL_ENGINE": "off", "IDEIL_CHROME": "on" if chrome else "off"})
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def palette(self, a, title):
        """Run the command-palette entry `title`: open the palette (F1), type the title, wait for
        it and press Enter."""
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys(title)
        a.wait_for(re.escape(title))
        time.sleep(0.15)
        a.send_keys("<Enter>")

    def click_item(self, a, item):
        """Press the status bar item `item` (`LF` or `CRLF`, before the language item)."""
        a.wait_for(re.escape(item) + r"  \{\} ")
        lines = a.text().rstrip("\n").split("\n")
        for r in range(len(lines) - 1, -1, -1):
            m = re.search(re.escape(item) + r"  \{\} ", lines[r])
            if m:
                col, row = m.start() + 1, r + 1
                a.proc.send(("\x1b[<0;%d;%dM\x1b[<0;%d;%dm" % (col, row, col, row)).encode())
                return
        self.fail("no %s item in the status bar" % item)

    def test_crlf_file_edit_undo_redo_save(self):
        """A CRLF file: the bar says CRLF, the cursor columns count no CR, typing, a line break,
        Undo and Redo behave as in an LF file, and the save writes CRLF for every line."""
        p = self.write("crlf.lean", b"def a := 1\r\ndef b := 2\r\ndef c := 3\r\n")
        a = self.open(p)
        a.wait_for(r"CRLF  \{\} ")
        a.send_keys("<End>")
        a.wait_for(r"Ln 1, Col 11")  # `def a := 1` has 10 characters; no CR among them
        a.send_keys("<Down><Home>x<Enter>")
        a.wait_for(r"Ln 3, Col 1")
        a.send_keys("<C-z>")
        a.wait_for(r"Ln 2, Col 2")
        a.send_keys("<C-y>")
        a.wait_for(r"Ln 3, Col 1")
        a.send_keys("<C-s>")
        a.wait_for(r"Saved")
        App.assert_file(p, b"def a := 1\r\nx\r\ndef b := 2\r\ndef c := 3\r\n")

    def test_mixed_file_keeps_each_line_end(self):
        """A file with mixed line ends: opening it and quitting leaves its bytes and time as they
        were; an edit and a save keep the line end of every line; a new line gets the sequence of
        most of them; Change End of Line Sequence converts all of them in one undo step."""
        data = b"-- one\n-- two\r\n-- three\r\n"
        p = self.write("mixed.lean", data)
        t0 = os.stat(p).st_mtime_ns
        a = self.open(p)
        a.wait_for(r"CRLF  \{\} ")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertEqual(self.read(p), data)
        self.assertEqual(os.stat(p).st_mtime_ns, t0)
        a = self.open(p)
        a.wait_for(r"CRLF  \{\} ")
        a.send_keys("x<C-s>")
        a.wait_for(r"Saved")
        App.assert_file(p, b"x-- one\n-- two\r\n-- three\r\n")
        a.send_keys("<End><Enter>y<C-s>")
        a.wait_for(r"Ln 2, Col 2")
        a.wait_until(lambda x: self.read(p) == b"x-- one\r\ny\n-- two\r\n-- three\r\n"
                     or self.read(p) == b"x-- one\ny\r\n-- two\r\n-- three\r\n", "the new line saved", 10)
        kept = self.read(p)
        self.palette(a, "Change End of Line Sequence")
        a.wait_for(r"Select End of Line Sequence")
        a.send_keys("<Up><Enter>")
        a.wait_for(r"mixed\.lean ?[*•]")
        a.send_keys("<C-s>")
        a.wait_until(lambda x: self.read(p) == b"x-- one\ny\n-- two\n-- three\n", "LF everywhere", 10)
        a.send_keys("<C-z><C-s>")
        a.wait_until(lambda x: self.read(p) == kept, "the undone conversion saved", 10)

    def test_lone_cr_is_a_line_end(self):
        """A lone CR is shown as a line end, as in VS Code: the file shows three lines, and a save
        keeps it."""
        p = self.write("cr.lean", b"-- a\r-- b\n-- c\n")
        a = self.open(p)
        a.wait_for(r"  LF  \{\} ")
        a.send_keys("<C-End>")
        a.wait_for(r"Ln 3, Col 5")
        a.send_keys("<Home>x<C-s>")
        a.wait_for(r"Saved")
        App.assert_file(p, b"-- a\r-- b\nx-- c\n")

    def test_lone_cr_file_opens_unmodified_and_says_why(self):
        """A file with a lone CR opens without unsaved changes and says that Lean does not read the CR
        as a line end. A quit asks nothing and leaves the bytes and the time of the file as they
        were."""
        data = b"-- a\r-- b\n-- c\n"
        p = self.write("cr.lean", data)
        t0 = os.stat(p).st_mtime_ns
        a = self.open(p)
        a.wait_for(r"cr\.lean: a carriage return without a line feed is shown as a line end, but "
                   r"Lean does not read it as one")
        self.assertNotRegex(a.text(), r"cr\.lean ?[*•]")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertEqual(self.read(p), data)
        self.assertEqual(os.stat(p).st_mtime_ns, t0)

    def test_status_item_changes_the_sequence(self):
        """A press on the LF item opens the pick; CRLF chosen makes the tab dirty and the bar show
        CRLF; the save writes CRLF; Change End of Line Sequence in the palette changes it back."""
        p = self.write("lf.lean", b"def a := 1\ndef b := 2\n")
        a = self.open(p)
        self.click_item(a, "LF")
        a.wait_for(r"Select End of Line Sequence")
        a.send_keys("<Down><Enter>")
        a.wait_for(r"CRLF  \{\} ")
        a.wait_for(r"End of line: CRLF")
        a.send_keys("<C-s>")
        a.wait_for(r"Saved")
        App.assert_file(p, b"def a := 1\r\ndef b := 2\r\n")
        self.palette(a, "Change End of Line Sequence")
        a.wait_for(r"Select End of Line Sequence")
        a.send_keys("<Up><Enter>")
        a.wait_for(r"End of line: LF")
        a.send_keys("<C-s>")
        a.wait_for(r"Saved \S*lf\.lean")
        App.assert_file(p, b"def a := 1\ndef b := 2\n")


if __name__ == "__main__":
    unittest.main()
