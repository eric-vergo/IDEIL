# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""How soon a build outside IDEiL takes the double tick away, by where the rebuilt import lives.

IDEiL looks again at the build products a check imported in two parts: the workspace's own
(every 2 s) and those under `.lake/packages` (on an interval that grows with the measured time of
their own rounds; for all of Mathlib 15 to 20 s on an idle machine). These tests use a small
workspace `W` whose package `Dep` lives under `.lake/packages`, and hold the packages' interval
long with the test build's floor (`IDEIL_INPUTS_PACKAGES_FLOOR_MS`), as for a project with many
packages:

* **A rebuilt module of the workspace** (`lake build` in a terminal): the tab leaves the double
  tick within the 2 s of the workspace's own part and one round, although the packages' interval is
  40 s.
* **A rebuilt package module** is not looked at on the 2 s interval: the tab keeps its double tick
  for 8 s; the terminal's focus report (the usual flow: `lake build` in a terminal, then back to
  IDEiL) asks about every input at once, and the tick goes within a round. A save does the same:
  the changed import's error shows long before the packages' interval.
* **The packages' own interval**: with a floor of 12 s, a rebuilt package module takes the tick
  away within that interval and a round, with no event at all.
* **A file of a package opened inside `.lake/packages`** (here through a link to a folder of the
  workspace): the package's own modules are on the 2 s interval, not the packages' one.
* **A small file followed after a slow one**: a file whose rounds the test build counts as slow
  (`IDEIL_INPUTS_COST_FLOOR`, as for a large project) is followed until its interval is stretched to
  30 s; then a small file of the workspace is shown. Its own rounds start again at 2 s: a module it
  imports, rebuilt outside the editor, takes its double tick away within 2 s and a round.
* **A changed `lake-manifest.json`** (as `lake update` writes it) is seen by the 2 s comparison of
  the project's settings: the tab leaves the double tick within a round of it, whatever the
  packages' interval.

Each test starts the real `ideil` under the pty harness with the supervised engine and the status
bar hidden, and prints the measured delay. Python because the tests drive the app from outside as a
black box through a pseudo-terminal (harness_py.py) and run the toolchain's `lake` beside it; Lean
has no pty test stack here.
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, load_bound  # noqa: E402

TOOLCHAIN = "leanprover/lean4:v4.36.0\n"
FOCUS_IN = "\x1b[I"


def mark(app, name):
    """The check mark after the tab named `name` (`""`: none, `None`: no such tab)."""
    app.pump()
    m = re.search(re.escape(name) + r"\*?((?: \S+)?)  ", app.row(0) + "  ")
    return m.group(1).strip() if m else None


def until_mark_leaves(app, name, value, secs):
    """The seconds until the mark of tab `name` is no longer `value`, read every 20 ms, or `None`
    when it still is after `secs` seconds."""
    t0 = time.time()
    while time.time() - t0 < secs:
        if mark(app, name) != value:
            return time.time() - t0
        time.sleep(0.02)
    return None


class ImportWatchTest(unittest.TestCase):
    """The double tick of a tab after a build outside the editor, by the part of the rebuilt
    import."""

    def setUp(self):
        """A scratch workspace under `/tmp`; no app yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-watch-", dir="/tmp"))
        self.ws = os.path.join(self.tmp, "ws")
        self.dep = os.path.join(self.ws, ".lake", "packages", "dep")
        self.app = None
        self.lake = os.path.join(os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"], "bin", "lake")

    def tearDown(self):
        """Close the app and remove the folder."""
        if self.app is not None:
            self.app.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write(self, root, rel, text):
        """`text` into `rel` of `root`; the path."""
        path = os.path.join(root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        return path

    def build(self, *targets):
        """The toolchain's `lake build` of `targets` in the workspace; its return code."""
        r = subprocess.run([self.lake, "build"] + list(targets), cwd=self.ws,
                           capture_output=True, text=True, timeout=600)
        if r.returncode != 0:
            sys.stderr.write(r.stdout + r.stderr)
        return r.returncode

    def checked(self, floor_ms):
        """The workspace built and `W/B.lean` (which imports `W.A` and `Dep`) open beside another
        file, with the packages' interval at least `floor_ms`; returns once B shows the double
        tick."""
        self.write(self.dep, "lean-toolchain", TOOLCHAIN)
        self.write(self.dep, "lakefile.toml",
                   'name = "dep"\ndefaultTargets = ["Dep"]\n[[lean_lib]]\nname = "Dep"\n')
        self.write(self.dep, "Dep.lean", "def d : Nat := 1\n")
        self.write(self.ws, "lean-toolchain", TOOLCHAIN)
        self.write(self.ws, "lakefile.toml",
                   'name = "w"\ndefaultTargets = ["W"]\n[[require]]\nname = "dep"\n'
                   'path = ".lake/packages/dep"\n[[lean_lib]]\nname = "W"\n'
                   'roots = ["W.A", "W.B"]\n')
        self.write(self.ws, "W/A.lean", "def n : Nat := 1\n")
        b = self.write(self.ws, "W/B.lean",
                       "import W.A\nimport Dep\n\ntheorem t : n = 1 := rfl\n"
                       "theorem u : d = 1 := rfl\n")
        other = self.write(self.ws, "C.lean", "theorem c : 1 = 1 := rfl\n")
        self.assertEqual(self.build(), 0)
        self.assertTrue(os.path.exists(os.path.join(self.dep, ".lake", "build", "lib", "lean",
                                                    "Dep.olean")),
                        "the package was not built under .lake/packages: the case does not arise")
        self.app = App([b, other], cols=170, rows=34,
                       env={"IDEIL_ENGINE": "supervised", "IDEIL_STATUS_BAR": "off",
                            "IDEIL_INPUTS_PACKAGES_FLOOR_MS": str(floor_ms)})
        self.app.wait_for(r"B\.lean ✓✓", timeout=180)

    def rebuild_package(self):
        """`Dep` rebuilt outside the editor so that B's second theorem is false."""
        self.write(self.dep, "Dep.lean", "def d : Nat := 2\n")
        self.assertEqual(self.build("Dep"), 0)

    def test_rebuilt_workspace_module_within_the_own_interval(self):
        """A module of the workspace rebuilt outside the editor: the tick goes within 2 s and a
        round, while the packages' interval is 40 s."""
        self.checked(40000)
        self.write(self.ws, "W/A.lean", "def n : Nat := 2\n")
        self.assertEqual(self.build("W.A"), 0)
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 30)
        self.assertIsNotNone(took, "the double tick stayed after the workspace module was rebuilt")
        sys.stderr.write("a rebuilt workspace module took the tick away in %.2f s\n" % took)
        load_bound(self, took < 5.0, "the tick went after %.2f s, over 2 s and a round" % took)
        self.app.wait_for(r"B\.lean ⊗\d", timeout=60)

    def test_rebuilt_package_waits_for_its_interval_and_a_focus_asks_at_once(self):
        """A package module rebuilt outside the editor: no change on the 2 s interval of the
        workspace's own part; the terminal's focus report asks about every input at once."""
        self.checked(40000)
        self.rebuild_package()
        self.assertIsNone(until_mark_leaves(self.app, "B.lean", "✓✓", 8),
                          "the packages were looked at on the 2 s interval: " + self.app.row(0))
        self.app.send_keys(FOCUS_IN)
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 30)
        self.assertIsNotNone(took, "the focus report did not take the tick away")
        sys.stderr.write("after the focus report the tick went in %.2f s\n" % took)
        load_bound(self, took < 4.0, "the tick went %.2f s after the focus report" % took)
        self.app.wait_for(r"B\.lean ⊗\d", timeout=30)

    def test_rebuilt_package_and_a_save_asks_at_once(self):
        """A package module rebuilt outside the editor, then a save of the shown file: every input
        is looked at at once."""
        self.checked(40000)
        self.rebuild_package()
        t0 = time.time()
        self.app.send_keys("<C-s>")
        # (a save also asks for the re-check, which takes the double tick away by itself: what
        # shows that the inputs were asked about is the restart on the changed import, whose
        # error comes long before the packages' interval of 40 s)
        self.app.wait_for(r"B\.lean ⊗\d", timeout=30)
        took = time.time() - t0
        sys.stderr.write("after the save the import's error showed in %.2f s\n" % took)
        load_bound(self, took < 15.0, "the error showed %.2f s after the save" % took)

    def test_rebuilt_package_within_its_own_interval(self):
        """With the packages' interval at 12 s, a rebuilt package module takes the tick away within
        it and a round, with no event."""
        self.checked(12000)
        t0 = time.time()
        self.rebuild_package()
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 60)
        self.assertIsNotNone(took, "the double tick stayed past the packages' interval")
        total = time.time() - t0
        sys.stderr.write("a rebuilt package took the tick away %.2f s after its build began\n"
                         % total)
        load_bound(self, total < 16.0,
                   "the tick went %.2f s after the build began, over 12 s and a round" % total)

    def test_document_inside_a_linked_package_folder_watches_its_package_every_two_seconds(self):
        """A file of a package opened through `.lake/packages/dep`, a link to the workspace's
        `deplocal` folder: that package's own modules are the document's own part, so a rebuilt
        module of it takes the tick away within 2 s and a round, while the packages' interval is
        40 s."""
        local = os.path.join(self.ws, "deplocal")
        self.write(local, "lean-toolchain", TOOLCHAIN)
        self.write(local, "lakefile.toml",
                   'name = "dep"\ndefaultTargets = ["Dep"]\n[[lean_lib]]\nname = "Dep"\n'
                   'roots = ["Dep.A", "Dep.B"]\n')
        self.write(local, "Dep/A.lean", "def n : Nat := 1\n")
        self.write(local, "Dep/B.lean", "import Dep.A\n\ntheorem t : n = 1 := rfl\n")
        self.write(self.ws, "lean-toolchain", TOOLCHAIN)
        self.write(self.ws, "lakefile.toml",
                   'name = "w"\n[[require]]\nname = "dep"\npath = ".lake/packages/dep"\n')
        other = self.write(self.ws, "C.lean", "theorem c : 1 = 1 := rfl\n")
        os.makedirs(os.path.dirname(self.dep), exist_ok=True)
        os.symlink(local, self.dep)
        self.assertEqual(self.build("Dep"), 0)
        b = os.path.join(self.dep, "Dep", "B.lean")
        self.app = App([b, other], cols=170, rows=34,
                       env={"IDEIL_ENGINE": "supervised", "IDEIL_STATUS_BAR": "off",
                            "IDEIL_INPUTS_PACKAGES_FLOOR_MS": "40000"})
        self.app.wait_for(r"B\.lean ✓✓", timeout=180)
        self.write(local, "Dep/A.lean", "def n : Nat := 2\n")
        self.assertEqual(self.build("Dep.A"), 0)
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 30)
        self.assertIsNotNone(took, "the double tick stayed after the package's own module was "
                                   "rebuilt: " + self.app.row(0))
        sys.stderr.write("a rebuilt module of the document's own package took the tick away in "
                         "%.2f s\n" % took)
        load_bound(self, took < 5.0, "the tick went after %.2f s, over 2 s and a round" % took)

    def test_small_file_after_a_slow_one_is_watched_every_two_seconds(self):
        """A file whose every round counts as 400 ms (100 times that is over the ceiling of 30 s)
        is followed for four rounds, then a small file is shown: a module the small file imports,
        rebuilt outside the editor, takes its tick away within 2 s and a round, not after the slow
        file's 30 s. The small file is asked about every input when it is shown (it reaches the
        double tick at all)."""
        self.write(self.ws, "lean-toolchain", TOOLCHAIN)
        self.write(self.ws, "lakefile.toml",
                   'name = "w"\ndefaultTargets = ["W"]\n[[lean_lib]]\nname = "W"\n'
                   'roots = ["W.A", "W.B", "W.Slow"]\n')
        self.write(self.ws, "W/A.lean", "def n : Nat := 1\n")
        b = self.write(self.ws, "W/B.lean", "import W.A\n\ntheorem t : n = 1 := rfl\n")
        slow = self.write(self.ws, "W/Slow.lean", "import W.A\n\ntheorem s : n = n := rfl\n")
        self.assertEqual(self.build(), 0)
        self.app = App([slow, b], cols=170, rows=34,
                       env={"IDEIL_ENGINE": "supervised", "IDEIL_STATUS_BAR": "off",
                            "IDEIL_INPUTS_COST_FLOOR": "Slow.lean=400"})
        self.app.wait_for(r"Slow\.lean ✓✓", timeout=180)
        # four periodic rounds of each part at 2 s fill the slow file's windows
        time.sleep(12)
        self.app.send_keys("<F1>Next Tab<Enter>")
        self.app.wait_for(r"B\.lean ✓✓", timeout=120)
        self.write(self.ws, "W/A.lean", "def n : Nat := 2\n")
        self.assertEqual(self.build("W.A"), 0)
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 40)
        self.assertIsNotNone(took, "the double tick stayed after the import was rebuilt")
        sys.stderr.write("after a slow file, a rebuilt import of the small file took the tick "
                         "away in %.2f s\n" % took)
        load_bound(self, took < 5.0, "the tick went after %.2f s, over 2 s and a round" % took)

    def test_changed_manifest_within_the_settings_interval(self):
        """`lake-manifest.json` rewritten (as `lake update` does): the tab leaves the double tick
        within the 2 s comparison of the settings and a round, although the packages' interval is
        40 s."""
        self.checked(40000)
        manifest = os.path.join(self.ws, "lake-manifest.json")
        with open(manifest) as f:
            text = f.read()
        self.rebuild_package()
        with open(manifest, "w") as f:
            f.write(text.rstrip("\n") + "\n\n")
        took = until_mark_leaves(self.app, "B.lean", "✓✓", 30)
        self.assertIsNotNone(took, "the double tick stayed after the manifest changed")
        sys.stderr.write("a changed manifest took the tick away in %.2f s\n" % took)
        load_bound(self, took < 5.0, "the tick went %.2f s after the manifest changed" % took)
        self.app.wait_for(r"B\.lean ⊗\d", timeout=120)


if __name__ == "__main__":
    unittest.main()
