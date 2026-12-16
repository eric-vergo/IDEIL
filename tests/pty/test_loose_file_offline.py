# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
"""Terminal tests: a loose file elaborates without asking elan.

A loose file is checked without asking elan: with a slow stand-in `lean` and `elan` first on PATH,
each engine still reports within seconds. (The stand-ins sleep for a minute and ELAN_TOOLCHAIN is
unset; IDEiL's own toolchain is found in elan's directory.) With no such directory either (an empty ELAN_HOME), the status line
says within seconds that the toolchain was not found instead of a spinner.

    python3 -m unittest discover -s tests/pty -p test_loose_file_offline.py -v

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

    def open(self, engine, cols=COLS, **env):
        """Start the app on the loose file with `engine`, the slow fakes first on PATH and no
        ELAN_TOOLCHAIN pin, plus `env`; wait for the title bar."""
        e = {"IDEIL_ENGINE": engine, "IDEIL_DEBOUNCE_MS": "0", "IDEIL_EVAL_GUARD": "off",
             "ELAN_TOOLCHAIN": None, "LEAN_SYSROOT": None,
             "PATH": self.fake + os.pathsep + os.environ.get("PATH", "")}
        e.update(env)
        a = App(self.path, cols, ROWS, env=e)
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
        """The embedded engine on a loose file, elan unreachable."""
        self.check_elaborates("embedded")

    def test_supervised_loose_file_offline(self):
        """The supervised engine (its worker) on a loose file, elan unreachable."""
        self.check_elaborates("supervised")

    def test_external_loose_file_offline(self):
        """The external engine runs IDEiL's own toolchain's lean, not elan's proxy."""
        self.check_elaborates("external")

    def test_missing_lean_edit_restore_save(self):
        """Without a working Lean, recover an unsaved edit and save it without calling elan."""
        home = os.path.join(self.tmp, "settings")
        elan = os.path.join(self.tmp, "elan")
        launcher = os.path.join(elan, "bin", "lean")
        log = os.path.join(self.tmp, "proxy.log")
        os.makedirs(os.path.dirname(launcher))
        with open(launcher, "w") as f:
            f.write('#!/bin/sh\necho called >> "$ELAN_HOME/../proxy.log"\nexit 1\n')
        os.chmod(launcher, 0o755)
        env = dict(cols=180, IDEIL_HOME=home, IDEIL_RECOVERY="on", ELAN_HOME=elan,
                   PATH=os.path.dirname(launcher) + ":/usr/bin:/bin")
        a = self.open("supervised", **env)
        a.wait_for("elan launcher present")
        a.send_keys("-- restored ")
        a.wait_for(r"Loose\.lean\*")
        a.send_keys("<C-q>")
        self.assertEqual(a.wait_exit(), 0)
        b = self.open("supervised", **env)
        b.wait_for("-- restored def x")
        b.wait_for("no toolchain")
        self.assertNotIn("✓", b.text())
        b.send_keys("<C-s>")
        b.wait_until(lambda x: "Loose.lean*" not in x.text(), "save completed", 10)
        with open(self.path) as f:
            self.assertEqual(f.read(), '-- restored def x : Nat := "not a number"\n')
        self.assertFalse(os.path.exists(log))

    def test_explicit_root_and_direct_installation(self):
        """Honor a direct installation with spaces. Reject an incomplete or mismatched override
        even in a project that names the installed release."""
        root = os.path.join(self.tmp, "Lean with spaces")
        tc = os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"]
        os.symlink(tc, root)
        empty = os.path.join(self.tmp, "empty")
        os.mkdir(empty)
        for override in (None, root):
            a = self.open("embedded", LEAN_SYSROOT=override, ELAN_HOME=empty,
                          PATH=os.path.join(root, "bin") + ":/usr/bin:/bin")
            a.wait_until(lambda x: x.cell(0, 5).data == "E", "error in direct installation", 30)
            a.close()
        with open(os.path.join(self.tmp, "lean-toolchain"), "w") as f:
            f.write(os.environ["ELAN_TOOLCHAIN"] + "\n")
        with open(os.path.join(self.tmp, "lakefile.toml"), "w") as f:
            f.write('name = "Probe"\n')
        wrong = os.path.join(self.tmp, "wrong version")
        os.makedirs(os.path.join(wrong, "lib", "lean"))
        os.symlink(os.path.join(tc, "bin"), os.path.join(wrong, "bin"))
        with open(os.path.join(wrong, "lib", "lean", "Init.olean"), "wb") as f:
            f.write(b"olean\x02\x014.35.0" + bytes(80))
        for bad, reason in ((empty, "missing bin/lean"), (wrong, "is not for Lean")):
            a = self.open("supervised", cols=180, LEAN_SYSROOT=bad)
            a.wait_for(reason)
            self.assertNotIn("✓", a.text())
            a.close()

    def test_no_toolchain_says_so(self):
        """No toolchain directory and no direct installation. The lookup starts no proxy."""
        empty = os.path.join(self.tmp, "elan-empty")
        os.makedirs(empty)
        a = self.open("embedded", ELAN_HOME=empty, PATH=self.fake + ":/usr/bin:/bin")
        t0 = time.time()
        a.wait_for(r"toolchain .*was not found|not found .*toolchain", 20)
        self.assertLess(time.time() - t0, 15)


if __name__ == "__main__":
    unittest.main()
