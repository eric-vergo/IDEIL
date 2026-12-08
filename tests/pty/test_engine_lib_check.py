# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The check of the engine library before a terminal test or an engine lane starts workers on it
(`home_isolate.engine_lib_why`, `harness_py.engine_lib_stale`): a library older than its sources is
refused with the message that says so; a current one lets the app run; another failure of Lake says
that it is another failure; Lake is never run where it would clone a package, and runs offline.
A stand-in `lake` (a shell script in a scratch folder) answers with a chosen exit code."""

import os
import shutil
import stat
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness_py  # noqa: E402
import home_isolate  # noqa: E402  (on the path through harness_py's import)

FAKE_LAKE = """#!/bin/sh
# a stand-in for the toolchain's lake: records its arguments and GIT_ALLOW_PROTOCOL, exits as told
printf '%s|%s\\n' "$*" "${GIT_ALLOW_PROTOCOL:-}" >> "$FAKE_LAKE_LOG"
echo "error: a line Lake printed"
exit "${FAKE_LAKE_CODE:-0}"
"""


class EngineLibCheckTest(unittest.TestCase):
    """`engine_lib_why` against a stand-in `lake`, and the harness's refusal."""

    def setUp(self):
        """A scratch checkout with a manifest naming one git package, present, and the stand-in."""
        self.dir = tempfile.mkdtemp(prefix="ideil-engine-lib-")
        self.root = os.path.join(self.dir, "checkout")
        os.makedirs(os.path.join(self.root, ".lake", "packages", "pkg"))
        with open(os.path.join(self.root, "lake-manifest.json"), "w", encoding="utf-8") as f:
            f.write('{"version": "1.3.0", "packagesDir": ".lake/packages", "packages": '
                    '[{"type": "git", "name": "«pkg»", "url": "https://example.com/pkg.git"}]}')
        self.lake = os.path.join(self.dir, "lake")
        with open(self.lake, "w", encoding="utf-8") as f:
            f.write(FAKE_LAKE)
        os.chmod(self.lake, os.stat(self.lake).st_mode | stat.S_IXUSR)
        self.log = os.path.join(self.dir, "lake.log")
        self.saved = {k: os.environ.get(k) for k in ("FAKE_LAKE_LOG", "FAKE_LAKE_CODE")}
        os.environ["FAKE_LAKE_LOG"] = self.log
        self.saved_lib = list(harness_py._ENGINE_LIB)

    def tearDown(self):
        """Put the environment and the harness's kept answer back; remove the scratch folder."""
        for k, v in self.saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        harness_py._ENGINE_LIB[:] = self.saved_lib
        shutil.rmtree(self.dir, ignore_errors=True)

    def why(self, code):
        """The check's answer when the stand-in exits with `code`."""
        os.environ["FAKE_LAKE_CODE"] = str(code)
        return home_isolate.engine_lib_why(self.root, self.lake)

    def calls(self):
        """The stand-in's recorded calls."""
        if not os.path.exists(self.log):
            return []
        with open(self.log, encoding="utf-8") as f:
            return f.read().splitlines()

    def test_current_library_passes(self):
        """Exit 0: no reason; Lake was asked about the library alone, offline."""
        self.assertIsNone(self.why(0))
        self.assertEqual(self.calls(), ["build --no-build ideil-engine-lib|file"])

    def test_stale_library_is_refused_with_the_message(self):
        """Exit 3 (needs a rebuild): the message names the library and the command to build it."""
        why = self.why(3)
        self.assertIn("older than its sources", why)
        self.assertIn("lake build ideil-engine-lib", why)

    def test_another_failure_of_lake_says_so(self):
        """Another exit code is not read as a needed rebuild: the message says which failure."""
        why = self.why(1)
        self.assertIn("was not checked", why)
        self.assertIn("exit code 1, not the exit code 3 of a needed rebuild", why)
        self.assertIn("a line Lake printed", why)
        self.assertNotIn("older than its sources", why)

    def test_a_missing_package_runs_no_lake(self):
        """A package of the manifest without its folder: Lake would clone it, so it is not run."""
        os.rmdir(os.path.join(self.root, ".lake", "packages", "pkg"))
        why = self.why(0)
        self.assertIn("would clone", why)
        self.assertIn("pkg", why)
        self.assertEqual(self.calls(), [])

    def test_harness_refuses_a_stale_library(self):
        """The terminal harness refuses to start the checkout's app on a stale library."""
        os.environ.pop("GUI_DRIVE_STALE_OK", None)
        harness_py._ENGINE_LIB[:] = [self.why(3)]
        with self.assertRaises(RuntimeError) as cm:
            harness_py.App(os.path.join(harness_py.ROOT, "tests", "fixtures", "ok.lean"))
        self.assertIn("older than its sources", str(cm.exception))

    def test_harness_runs_on_a_current_library(self):
        """On a current library the app starts and shows its first screen."""
        harness_py._ENGINE_LIB[:] = [self.why(0)]
        app = harness_py.App(os.path.join(harness_py.ROOT, "tests", "fixtures", "ok.lean"))
        try:
            app.wait_start(r"ok\.lean")
        finally:
            app.close()


if __name__ == "__main__":
    unittest.main()
