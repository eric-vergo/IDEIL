# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of round 6 F-6: a loose file elaborates without asking elan.

A file outside any Lean project (no `lean-toolchain` governs it) used to wait for ever when elan's
`lean --print-prefix` was slow or offline: every engine looked up IDEiL's own toolchain through
elan's proxy on PATH (default channel: the network). Here a fake `lean` and `elan` that sleep for
a minute come first on PATH and ELAN_TOOLCHAIN is unset, as offline: each engine still reports
the file's error within seconds (IDEiL's own toolchain is found in elan's directory). With no
such directory either (an empty ELAN_HOME), the status line says within seconds that the
toolchain was not found instead of a spinner.

    python3 -m unittest discover -s tests/pty -p test_f6_offline.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import stat
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

COLS, ROWS = 100, 24


class LooseOfflineTest(unittest.TestCase):
    def setUp(self):
        """A loose file with a type error, and a bin directory of slow fakes for lean and elan."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-f6off-")
        self.fake = os.path.join(self.tmp, "fakebin")
        os.makedirs(self.fake)
        for name in ("lean", "elan", "lake"):
            p = os.path.join(self.fake, name)
            with open(p, "w") as f:
                f.write("#!/bin/sh\nsleep 60\n")
            os.chmod(p, os.stat(p).st_mode | stat.S_IEXEC)
        self.path = os.path.join(self.tmp, "Loose.lean")
        with open(self.path, "w") as f:
            f.write('def x : Nat := "not a number"\n')
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, engine, **env):
        """Start the app on the loose file with `engine`, the slow fakes first on PATH and no
        ELAN_TOOLCHAIN pin, plus `env`; wait for the title bar."""
        e = {"IDEIL_ENGINE": engine, "IDEIL_DEBOUNCE_MS": "0", "IDEIL_EVAL_GUARD": "off",
             "ELAN_TOOLCHAIN": None, "LEAN_SYSROOT": None,
             "PATH": self.fake + os.pathsep + os.environ.get("PATH", "")}
        e.update(env)
        a = App(self.path, COLS, ROWS, env=e)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def check_elaborates(self, engine):
        """The type error's marker shows within 30 s although `lean` on PATH never answers."""
        a = self.open(engine)
        t0 = time.time()
        a.wait_until(lambda x: x.cell(0, 5).data == "E", "%s: the error marker" % engine, 30)
        sys.stderr.write("    [%s: loose file diagnosed in %.1f s]\n" % (engine, time.time() - t0))

    def test_embedded_loose_file_offline(self):
        """QA9-603: the embedded engine on a loose file, elan unreachable."""
        self.check_elaborates("embedded")

    def test_supervised_loose_file_offline(self):
        """QA9-603: the supervised engine (its worker) on a loose file, elan unreachable."""
        self.check_elaborates("supervised")

    def test_external_loose_file_offline(self):
        """QA9-603: the external engine runs IDEiL's own toolchain's lean, not elan's proxy."""
        self.check_elaborates("external")

    def test_no_toolchain_says_so(self):
        """QA9-603: no toolchain directory and a `lean` that never answers: a message names the
        missing toolchain within seconds (the lookup is bounded at 2 s)."""
        empty = os.path.join(self.tmp, "elan-empty")
        os.makedirs(empty)
        a = self.open("embedded", ELAN_HOME=empty)
        t0 = time.time()
        a.wait_for(r"toolchain .*was not found|not found .*toolchain", 20)
        self.assertLess(time.time() - t0, 15)


if __name__ == "__main__":
    unittest.main()
