# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of the settings folder's bounded reader, on the theme file.

Each case starts the real `ideil` with `IDEIL_THEME` naming a theme file under a scratch folder in
`/tmp` (never the user's own `~/.config/ideil/theme.conf`) that the reader must refuse: a FIFO, a
symbolic link to `/dev/zero`, a 60 MB file, 200 kB of binary bytes, a file holding one 0xFF byte.
Each must reach the first screen in about the time a launch without a theme file takes, with
bounded memory, and the message line must say once why the file was not read; the default theme is
used. A symbolic link to a regular theme file is still read (its ignored line is reported).

    python3 -m unittest discover -s tests/pty -p test_settings_files.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, load_bound  # noqa: E402

# The longest a refused file may delay the first screen beyond a launch without a theme file (s),
# and the most resident memory a launch may reach (MB). A launch is about 0.4 s and 60 MB.
EXTRA_S = 2.0
MAX_RSS_MB = 400


def rss_mb(pid):
    """The resident memory of process `pid` in MB (0 when it cannot be read)."""
    try:
        out = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True,
                             text=True, timeout=5).stdout.strip()
        return int(out or 0) // 1024
    except (subprocess.SubprocessError, ValueError):
        return 0


class BoundedThemeReadTest(unittest.TestCase):
    """A theme file the bounded reader refuses never stalls or bloats the launch."""

    def setUp(self):
        """A scratch folder under /tmp with the edited file and one folder per case."""
        self.root = tempfile.mkdtemp(prefix="ideil-settings-", dir="/tmp")
        self.file = os.path.join(self.root, "te.lean")
        with open(self.file, "w") as f:
            f.write("theorem t : True := trivial\n")

    def tearDown(self):
        """Remove the scratch folder."""
        shutil.rmtree(self.root, ignore_errors=True)

    def case_dir(self, name):
        """A fresh folder for case `name`; the theme file in it is `theme.conf`."""
        d = os.path.join(self.root, name)
        os.makedirs(d)
        return d, os.path.join(d, "theme.conf")

    def launch(self, theme):
        """Start `ideil` (160x30) on the edited file with `IDEIL_THEME=theme`; the seconds until
        the first screen, the peak resident memory (MB) and the screen."""
        t0 = time.time()
        app = App(self.file, cols=160, rows=30, env={"IDEIL_THEME": theme})
        peak, seen = 0, False
        try:
            while time.time() - t0 < 20:
                peak = max(peak, rss_mb(app.proc.pid))
                if "theorem t" in app.text():
                    seen = True
                    break
                if peak > 2000:
                    break
                time.sleep(0.05)
            took = time.time() - t0
            time.sleep(0.5)
            peak = max(peak, rss_mb(app.proc.pid))
            screen = app.text()
        finally:
            app.close()
        self.assertTrue(seen, "no first screen (peak %d MB):\n%s" % (peak, app.text()))
        return took, peak, screen

    def test_refused_files(self):
        """FIFO, link to /dev/zero, 60 MB, 200 kB of binary, one 0xFF byte: first screen in
        normal time, bounded memory, the reason on the message line."""
        _, missing = self.case_dir("none")
        base, base_rss, _ = self.launch(missing)
        cases = {}
        _, p = self.case_dir("fifo")
        os.mkfifo(p)
        cases["fifo"] = (p, r"theme\.conf not read: it is not a regular file")
        _, p = self.case_dir("zero")
        os.symlink("/dev/zero", p)
        cases["zero"] = (p, r"theme\.conf not read: it is not a regular file")
        _, p = self.case_dir("huge")
        with open(p, "w") as f:
            f.write("name = Huge\n")
            line = "# " + "x" * 98 + "\n"
            f.write(line * (60 * 1024 * 1024 // len(line)))
        cases["huge"] = (p, r"theme\.conf not read: it is larger than 4 MiB")
        _, p = self.case_dir("binary")
        with open(p, "wb") as f:
            f.write(random.Random(7).randbytes(200 * 1024))
        cases["binary"] = (p, r"theme\.conf not read: it is not UTF-8 text")
        _, p = self.case_dir("badbyte")
        with open(p, "wb") as f:
            f.write(b"\xff")
        cases["badbyte"] = (p, r"theme\.conf not read: it is not UTF-8 text \(invalid byte at "
                               r"offset 0\)")
        report = ["no theme file: first screen %.2f s, peak %d MB" % (base, base_rss)]
        for name, (p, msg) in cases.items():
            took, peak, screen = self.launch(p)
            report.append("%-8s first screen %.2f s, peak %d MB" % (name, took, peak))
            with self.subTest(case=name):
                self.assertRegex(screen, msg)
                self.assertRegex(screen, "the default theme is used")
                load_bound(self, took <= base + EXTRA_S, "\n".join(report))
                self.assertLessEqual(peak, MAX_RSS_MB, "\n".join(report))
                self.assertEqual(len(re.findall(r"theme\.conf not read", screen)), 1)
        print("\n" + "\n".join(report))

    def test_link_to_a_regular_file_is_read(self):
        """A theme file kept as a link to a regular file elsewhere is read (its ignored line says
        so); nothing says it was refused."""
        d, p = self.case_dir("link")
        real = os.path.join(d, "real-theme.conf")
        with open(real, "w") as f:
            f.write("name = Linked\nnot a theme line\n")
        os.symlink(real, p)
        _, _, screen = self.launch(p)
        self.assertRegex(screen, r"theme\.conf: 1 line ignored \(first: line 2\)")
        self.assertNotRegex(screen, "not read")


if __name__ == "__main__":
    unittest.main()
