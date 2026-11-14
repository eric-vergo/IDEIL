# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of a project on another toolchain than IDEiL's (the external engine's routes).

    python3 -m unittest tests/pty/test_other_toolchains.py -v

* A copy of tests/fixtures/oldtc (Lean 4.34.1, plain `lean --server`): the status bar names the route
  and the toolchain (`[v4.34.1 · Lean server]`), the kernel and check items name the toolchain, and the
  message on the first open says what works and what needs a project on Lean 4.35.0 or lean-beam.
* A Lake project with no `lean-toolchain` under a scratch elan home with no default toolchain: no
  engine starts, the status bar says why (`no toolchain`) and the message says what to do. The scratch
  home links IDEiL's own toolchain (the app runs on it); elan's real home is only read. The suite
  pins `ELAN_TOOLCHAIN` for loose files (harness_py), which elan honours first: this test unsets it.

A test whose toolchain is not installed is skipped and names it.

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import signal
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts"))
from harness_py import App, ROOT  # noqa: E402
import home_isolate  # noqa: E402

OLDTC = os.path.join(ROOT, "tests", "fixtures", "oldtc")
OLD = "leanprover/lean4:v4.34.1"
TEST_TIMEOUT = 120
COLS, ROWS = 160, 24
MSG_ROW, STATUS_ROW = ROWS - 2, ROWS - 1


class _Timeout(Exception):
    pass


def _alarm(_sig, _frame):
    """SIGALRM handler: abort a test that has run longer than TEST_TIMEOUT seconds."""
    raise _Timeout("test exceeded %d s" % TEST_TIMEOUT)


class TestOtherToolchains(unittest.TestCase):
    def setUp(self):
        """A per-test temporary directory under /tmp (outside the checkout, whose own lean-toolchain
        elan would take for a folder below it) and a TEST_TIMEOUT-second alarm."""
        self.apps = []
        self.tmp = tempfile.mkdtemp(prefix="ideil-othertc-", dir="/tmp")
        signal.signal(signal.SIGALRM, _alarm)
        signal.alarm(TEST_TIMEOUT)

    def tearDown(self):
        """Disarm the alarm, dump and close each started app and remove the temporary directory (its
        links into elan's toolchains are removed, never followed)."""
        signal.alarm(0)
        for a in self.apps:
            a.dump("othertc-" + self.id().split(".")[-1])
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def app(self, path, env=None):
        """Start the app on `path` with the external engine at COLS x ROWS and wait for its title."""
        e = {"IDEIL_ENGINE": "external", "IDEIL_DEBOUNCE_MS": "0"}
        e.update(env or {})
        a = App(path, COLS, ROWS, env=e)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def test_older_toolchain_route_and_banner(self):
        """Lean 4.34.1: the route and the toolchain in the status bar, the kernel and check items, and
        the banner on the first open."""
        if not home_isolate.toolchain_dir(OLD):
            self.skipTest("%s not installed" % OLD)
        root = shutil.copytree(OLDTC, os.path.join(self.tmp, "oldtc"),
                               ignore=shutil.ignore_patterns(".lake"))
        a = self.app(os.path.join(root, "Oldtc", "Outline.lean"))
        a.wait_until(lambda x: "[v4.34.1 · Lean server]" in x.row(STATUS_ROW), "route tag", 60)
        a.wait_until(lambda x: "kernel: cpp (Lean v4.34.1)" in x.row(STATUS_ROW), "kernel item", 30)
        a.wait_until(lambda x: "check: n/a (Lean v4.34.1)" in x.row(STATUS_ROW), "check item", 30)
        # the message line wraps a long message over the rows above it
        a.wait_until(lambda x: "Lean v4.34.1 project: IDEiL runs its Lean server" in x.text(),
                     "banner", 30)

    def test_no_toolchain_starts_nothing(self):
        """No lean-toolchain and no default in elan: no engine, the reason in the status bar and on
        the message line."""
        own = home_isolate.toolchain_dir(home_isolate.toolchain_name())
        if not own:
            self.skipTest("%s not installed" % home_isolate.toolchain_name())
        home = os.path.join(self.tmp, "elan")
        os.makedirs(os.path.join(home, "toolchains"))
        os.symlink(own, os.path.join(home, "toolchains", os.path.basename(own)))
        with open(os.path.join(home, "settings.toml"), "w") as f:
            f.write('version = "12"\n')
        proj = os.path.join(self.tmp, "p")
        os.makedirs(os.path.join(proj, "P"))
        with open(os.path.join(proj, "lakefile.toml"), "w") as f:
            f.write('name = "p"\n\n[[lean_lib]]\nname = "P"\n')
        with open(os.path.join(proj, "P", "A.lean"), "w") as f:
            f.write("def a : Nat := 1\n")
        # the suite pins ELAN_TOOLCHAIN for loose files (harness_py); elan's own choice here
        a = self.app(os.path.join(proj, "P", "A.lean"), env={"ELAN_HOME": home, "ELAN_TOOLCHAIN": None})
        a.wait_until(lambda x: "engine: - (no toolchain)" in x.row(STATUS_ROW), "no engine", 30)
        a.wait_until(lambda x: "No lean-toolchain file, and elan has no default" in x.row(MSG_ROW),
                     "the reason", 30)


if __name__ == "__main__":
    unittest.main()
