# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of what the terminal UI's children hold, and of a build when the UI is killed.

* The supervised engine's worker holds nothing of the terminal UI's beyond its own three standard
  streams: not the user's terminal (the UI keeps a copy of its stderr while the screen is raw) and
  not a descriptor the UI was started with that is not close-on-exec (the harness hands it one, as
  a system library's file would be).
* The same for a build's grandchild (a blueprint build on the fake toolchain of
  tests/fixtures/blueprint/mkproj.sh, whose `lake` starts a sleeping python3).
* When the UI is killed with SIGKILL during that build, no process of the build's process group
  is left a second later (the group is found by its number, never by a name).

    python3 -m unittest discover -s tests/pty -p test_child_fds.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test and read the children's descriptors with lsof.
"""

import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, ROOT  # noqa: E402

MKPROJ = os.path.join(ROOT, "tests", "fixtures", "blueprint", "mkproj.sh")
EXTRA_FD = 40  # the descriptor the UI is started with, open and not close-on-exec


def open_files(pid):
    """[(fd, name)] of process `pid`'s numbered descriptors, from `lsof -F fn`; [] when it is gone."""
    out = subprocess.run(["lsof", "-nP", "-a", "-p", str(pid), "-F", "fn"], capture_output=True,
                         text=True).stdout
    rows, fd = [], None
    for line in out.splitlines():
        if line.startswith("f"):
            fd = line[1:]
        elif line.startswith("n") and fd is not None:
            if fd.isdigit():
                rows.append((int(fd), line[1:]))
            fd = None
    return rows


def group_pids(pgid):
    """The pids of the processes in process group `pgid`."""
    out = subprocess.run(["ps", "-A", "-o", "pid=,pgid="], capture_output=True, text=True).stdout
    return [int(p) for p, g in (r.split() for r in out.splitlines() if len(r.split()) == 2)
            if int(g) == pgid]


def pgid_of(pid):
    """The process group of `pid` (None when it is gone)."""
    out = subprocess.run(["ps", "-o", "pgid=", "-p", str(pid)], capture_output=True, text=True)
    return int(out.stdout) if out.stdout.strip() else None


class ChildFdsTest(unittest.TestCase):
    def setUp(self):
        """A scratch folder with a marker file the UI is handed as an extra descriptor."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-childfds-"))
        self.marker = os.path.join(self.tmp, "marker-held-by-the-ui")
        with open(self.marker, "w") as f:
            f.write("marker\n")
        self.apps, self.groups = [], []

    def tearDown(self):
        """Close every app, end what is left of the build groups this test saw, remove the folder."""
        for a in self.apps:
            a.close()
        for g in self.groups:
            for p in group_pids(g):
                try:
                    os.kill(p, signal.SIGKILL)
                except OSError:
                    pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def hand_fd(self):
        """In the child before exec: the marker open as EXTRA_FD, inheritable."""
        fd = os.open(self.marker, os.O_RDONLY)
        os.dup2(fd, EXTRA_FD, inheritable=True)
        os.close(fd)

    def start(self, path, env):
        """The UI on `path` with `env` and the marker descriptor; its own descriptors checked."""
        a = App(path, 160, 40, env=env, preexec=self.hand_fd)
        self.apps.append(a)
        a.wait_start(r"Ln 1, Col 1")
        mine = dict(open_files(a.pid))
        self.assertEqual(mine.get(EXTRA_FD), self.marker, "the UI holds the marker: %s" % mine)
        self.tty = mine.get(0)
        self.assertTrue(self.tty and self.tty.startswith("/dev/tty"), mine)
        return a

    def assert_holds_nothing_of_the_ui(self, pid, what):
        """`pid` holds neither the UI's terminal nor the marker, at any descriptor."""
        files = open_files(pid)
        self.assertTrue(files, "%s %d is gone" % (what, pid))
        bad = [(fd, n) for fd, n in files if n in (self.tty, self.marker)]
        self.assertEqual(bad, [], "%s %d holds the UI's descriptors: %s" % (what, pid, files))

    def test_worker_holds_nothing_of_the_ui(self):
        """The supervised worker has neither the UI's terminal nor the marker descriptor."""
        path = os.path.join(self.tmp, "W.lean")
        with open(path, "w") as f:
            f.write("def w := 1\n")
        a = self.start(path, {"IDEIL_ENGINE": "supervised"})
        a.wait_until(lambda x: x.engine_workers(), "the worker started", 30)
        for w in a.engine_workers():
            self.assert_holds_nothing_of_the_ui(w, "the worker")

    def test_build_grandchild_and_kill(self):
        """A build's grandchild holds nothing of the UI's, and SIGKILL of the UI ends the build's
        whole process group within a second."""
        subprocess.run(["bash", MKPROJ, self.tmp], check=True, capture_output=True)
        proj = os.path.join(self.tmp, "proj")
        env = {"IDEIL_ENGINE": "embedded", "ELAN_HOME": os.path.join(self.tmp, "elan"),
               "IDEIL_OPEN_URL": os.path.join(self.tmp, "open.sh"),
               "IDEIL_FAKE_SERVER_TAG": "ideil-childfds-" + os.path.basename(self.tmp)}
        prefix = os.environ.get("IDEIL_SUITE_TOOLCHAIN_DIR", "")
        if prefix:
            env["PATH"] = os.path.join(prefix, "bin") + os.pathsep + os.environ.get("PATH", "")
        a = self.start(os.path.join(proj, "A.lean"), env)
        a.wait_for(r"\| blueprint", timeout=15)
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys("Blueprint: Build")
        a.wait_for(r"Blueprint: Build")
        time.sleep(0.15)
        a.send_keys("<Enter>")
        a.wait_until(lambda x: not os.path.exists(os.path.join(proj, ".slow")), ".slow consumed", 30)
        # the fake lake (a shell) and its sleeping python3, found below the UI by parent links
        a.wait_until(lambda x: any(c.startswith("python") or c == "Python" for _, c in x.descendants()),
                     "the build's grandchild", 15)
        kids = a.descendants()
        grand = [p for p, c in kids if c.startswith("python") or c == "Python"]
        lake = [p for p, c in kids if c in ("sh", "bash", "lake")]
        self.assertTrue(grand and lake, kids)
        for g in grand:
            self.assert_holds_nothing_of_the_ui(g, "the build's grandchild")
        group = pgid_of(lake[0])
        self.assertIsNotNone(group)
        self.groups.append(group)
        self.assertNotEqual(group, pgid_of(a.pid), "the build runs in a group of its own")
        members = group_pids(group)
        self.assertGreaterEqual(len(members), 3, "placeholder, lake and its python3: %s" % members)
        os.kill(a.pid, signal.SIGKILL)
        t0 = time.time()
        while group_pids(group) and time.time() < t0 + 1.0:
            time.sleep(0.02)
        left = group_pids(group)
        self.assertEqual(left, [], "left %.2f s after the kill: %s" % (time.time() - t0, left))


if __name__ == "__main__":
    unittest.main()
