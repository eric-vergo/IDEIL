# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""A tab's check mark is current: the cases an independent review found, end to end in the terminal UI.

With the status bar hidden each Lean tab shows its file's check state after its name. A positive mark
must be a statement of a running engine about the text the tab holds and the build products it imported:

* **A changed import.** `B.lean` imports `A.lean` and is shown as re-checked (`✓✓`). `A.lean` is changed
  on disk so that B's theorem is false, and rebuilt with the toolchain's own `lake`, outside the editor.
  The tab must stop saying checked and then show B's errors, without any action in the editor.
* **A worker that dies.** A file whose `#eval` ends the worker's process (with a child that keeps the
  worker's output open for a while, so the exit is reported late), followed by a theorem that is never
  reached. The tab must never show a positive mark, and the automatic restart must stop after one try
  with the stopped mark.
* **A worker that stops again.** A file that ends the worker on every start: after the one automatic
  restart the message line says "stopped again after its one automatic restart", the engine item and
  the tab say stopped, no worker is started again until Restart Engine.
* **An unsaved forgery.** A theorem of `False` whose proof was put into the environment with the kernel
  switched off is pasted into a clean, re-checked file: unsaved, the tab shows the weaker mark (`✓`,
  elaborated only), never `✓✓`; saved, the independent check rejects it (`K✗`) and no line of the file
  keeps a tick in the gutter.
* **The re-check switched off** (`IDEIL_CHECKER=off`): the same forgery, opened from disk, never gets
  more than the weaker mark.

* **A file changed on disk by another program.** A re-checked file (`✓✓`) is rewritten from outside
  the editor: while its tab is hidden the mark must leave the double tick for `Δ` (changed since its
  last check) without the tab being shown; while it is shown the new text is checked; with unsaved
  edits the tab keeps them and never shows the double tick. The same for a file deleted, a file
  replaced by a rename over it, and a `git checkout` that changes several open files at once.

Each test starts the real `ideil` under the pty harness with the supervised engine. Python because the
tests drive the app from outside as a black box through a pseudo-terminal (harness_py.py), and one of
them runs the toolchain's `lake` beside it; Lean has no pty test stack here.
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
from harness_py import App  # noqa: E402

TOOLCHAIN = "leanprover/lean4:v4.35.0\n"

FORGED = ("open Lean Elab Command in\nset_option debug.skipKernelTC true in\nrun_cmd liftCoreM do\n"
          "  addDecl <| .thmDecl { name := `sneaky, levelParams := [], type := mkConst ``False, "
          "value := mkConst ``True.intro }\ntheorem false_holds : False := sneaky\n")

HIDE_BAR = "<F1>View: Toggle Status Bar Visibility<Enter>"
NEXT_TAB = "<F1>Next Tab<Enter>"


def tab_mark(app, name):
    """The text after tab `name` on the tab row, up to the next tab (its check mark, if any)."""
    app.pump()
    m = re.search(re.escape(name) + r"\*?((?: \S+)?)  ", app.row(0) + "  ")
    return m.group(1).strip() if m else None


def watch_marks(app, name, secs):
    """Every mark tab `name` shows during `secs` seconds, in order, without repeats."""
    seen, end = [], time.time() + secs
    while time.time() < end:
        mark = tab_mark(app, name)
        if mark is not None and (not seen or seen[-1] != mark):
            seen.append(mark)
        time.sleep(0.02)
    return seen


class VerdictCurrencyTest(unittest.TestCase):
    """The marks of a Lean tab against what a running engine said of its text and its imports."""

    def setUp(self):
        """A scratch folder; no app yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-verdict-"))
        self.proj = os.path.join(self.tmp, "proj")
        os.makedirs(self.proj)
        self.app = None

    def tearDown(self):
        """Close the app and remove the folder."""
        if self.app is not None:
            self.app.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write(self, rel, text):
        """`text` into `rel` of the project."""
        path = os.path.join(self.proj, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        return path

    def open(self, files, **kw):
        """The app on `files` with the supervised engine, the status bar hidden once it is idle."""
        env = {"IDEIL_ENGINE": "supervised"}
        env.update(kw.pop("env", {}))
        self.app = App(files, cols=140, rows=30, env=env, **kw)
        return self.app

    def test_changed_import(self):
        """An import rebuilt outside the editor: the tab stops saying checked, then shows the errors."""
        lake = os.path.join(os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"], "bin", "lake")
        self.write("lean-toolchain", TOOLCHAIN)
        self.write("lakefile.toml",
                   'name = "p"\ndefaultTargets = ["P"]\n[[lean_lib]]\nname = "P"\nroots = ["P.A", "P.B"]\n')
        a = self.write("P/A.lean", "def n : Nat := 1\n")
        b = self.write("P/B.lean", "import P.A\ntheorem t : n = 1 := rfl\n")
        r = subprocess.run([lake, "build"], cwd=self.proj, capture_output=True, text=True, timeout=300)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        app = self.open([b, a])
        app.wait_for("supervised idle", timeout=120)
        app.wait_for("check: con-leche ✓", timeout=60)
        app.send_keys(HIDE_BAR)
        app.wait_for(r"B\.lean ✓✓ ", timeout=20)
        # the import changes on disk and is rebuilt: `t : n = 1` is now false (lake fails on B)
        self.write("P/A.lean", "def n : Nat := 2\n")
        r = subprocess.run([lake, "build"], cwd=self.proj, capture_output=True, text=True, timeout=300)
        self.assertNotEqual(r.returncode, 0, "the rebuilt import should break B")
        app.wait_for(r"B\.lean ⊗\d", timeout=30)
        self.assertIn("P.A was rebuilt", app.text())
        self.assertNotRegex(app.row(0), r"B\.lean ✓")
        # no tick is left on the theorem's line
        self.assertNotRegex(app.text(), r"✓+ +2  theorem t")

    def test_dead_worker_never_reads_as_checked(self):
        """A worker that ends while a child holds its output open: no positive mark, one restart."""
        k = self.write("K.lean", "import Lean\n#eval show IO Unit from do\n"
                       "  let _ ← IO.Process.spawn { cmd := \"/bin/sleep\", args := #[\"4\"], "
                       "stdin := .null, stdout := .null, stderr := .inherit }\n"
                       "  IO.Process.exit 0\ntheorem never : False := by simp\n")
        self.write("lean-toolchain", TOOLCHAIN)
        c = self.write("C.lean", "theorem c2 : 1 = 1 := rfl\n")
        app = self.open([k, c], quiet_crash=True)
        app.wait_for(r"K\.lean", timeout=30)
        app.send_keys(HIDE_BAR)
        marks = watch_marks(app, "K.lean", 22)
        self.assertFalse([m for m in marks if "✓" in m], "a positive mark was shown: %r" % marks)
        self.assertIn("✗", marks, "the stopped mark never showed: %r" % marks)
        self.assertEqual(marks[-1], "✗", "the tab does not end stopped: %r" % marks)
        self.assertLessEqual(marks.count("✗"), 2, "the restart did not stop after one try: %r" % marks)
        # nothing claims the goals are done while no worker checks the file
        self.assertNotIn("Goals accomplished", app.text())
        self.assertNotIn("No goals", app.text())

    def test_worker_that_stops_again_says_so(self):
        """A file whose `#eval` ends the worker on every start: the worker is restarted once, the
        second stop is said in those words on the message line, the engine item and the tab say
        stopped, nothing restarts again by itself, and Restart Engine does what the message says."""
        self.write("lean-toolchain", TOOLCHAIN)
        k = self.write("K.lean", "import Lean\n#eval (IO.Process.exit 0 : IO Unit)\n"
                       "theorem never : False := by simp\n")
        c = self.write("C.lean", "theorem c2 : 1 = 1 := rfl\n")
        app = self.open([k, c], quiet_crash=True)

        def pids(secs):
            """The worker pids the engine item shows during `secs` seconds, in order."""
            seen, end = [], time.time() + secs
            while time.time() < end:
                app.pump()
                m = re.search(r"supervised [^|]*\(pid (\d+)\)", app.text())
                if m and m.group(1) not in seen:
                    seen.append(m.group(1))
                time.sleep(0.05)
            return seen

        app.wait_for(r"engine error: worker exited \(exit code 0\) \(restarting in 1 s\)", timeout=60)
        first = pids(0.2)
        again = (r"engine error: worker exited \(exit code 0\) "
                 r"\(stopped again after its one automatic restart; Ctrl-R restarts\)")
        app.wait_for(again, timeout=60)
        app.wait_for(r"supervised ✗", timeout=10)
        second = pids(0.2)
        self.assertNotEqual(first, second, "the worker was not restarted once: %r" % (first,))
        # no further restart: the same stopped worker, the same message, for a while
        later = pids(8)
        self.assertEqual(later, second, "a worker was started again by itself: %r" % (later,))
        self.assertRegex(app.text(), again)
        self.assertRegex(app.text(), r"supervised ✗")
        self.assertNotIn("restarting in", app.text())
        self.assertNotIn("Goals accomplished", app.text())
        # the tab says stopped, and never anything positive
        app.send_keys(HIDE_BAR)
        marks = watch_marks(app, "K.lean", 3)
        self.assertEqual([m for m in marks if m], ["✗"], "the tab of the stopped worker: %r" % marks)
        app.send_keys(HIDE_BAR)
        app.wait_for(r"supervised ✗", timeout=10)
        # Restart Engine, as the message says, starts a worker again (and allows one more restart)
        app.send_keys("<C-r>")
        app.wait_for(r"engine error: worker exited \(exit code 0\) \(restarting in 1 s\)", timeout=60)
        self.assertNotIn(pids(0.3)[-1], second, "Restart Engine started no new worker")

    def test_unsaved_forgery_gets_the_weaker_mark(self):
        """Unsaved: `✓` only. Saved: rejected, and no tick stays in the gutter."""
        self.write("lean-toolchain", TOOLCHAIN)
        k = self.write("K.lean", "import Lean\ntheorem c : 1 = 1 := rfl\n")
        c = self.write("C.lean", "theorem c2 : 1 = 1 := rfl\n")
        app = self.open([k, c])
        app.wait_for("supervised idle", timeout=120)
        app.wait_for("check: con-leche ✓", timeout=60)
        app.send_keys(HIDE_BAR)
        app.wait_for(r"K\.lean ✓✓ ", timeout=20)
        app.send_keys("<C-End>")
        app.paste("\n" + FORGED)
        marks = watch_marks(app, "K.lean", 10)
        self.assertNotIn("✓✓", marks, "an unsaved buffer showed the re-checked mark: %r" % marks)
        self.assertEqual(marks[-1], "–", "the unsaved forgery should end elaborated-only, a dash: %r" % marks)
        app.send_keys("<C-s>")
        app.wait_for(r"K\.lean K✗ ", timeout=40)
        time.sleep(1.5)
        app.pump()
        self.assertNotRegex(app.text(), r"(?m)^✓+ +\d+  ", "a gutter tick stayed after the rejection")

    def test_checker_off_never_gets_the_stronger_mark(self):
        """With the re-check switched off the forgery opened from disk is elaborated-only."""
        self.write("lean-toolchain", TOOLCHAIN)
        k = self.write("K.lean", "import Lean\n" + FORGED)
        c = self.write("C.lean", "theorem c2 : 1 = 1 := rfl\n")
        app = self.open([k, c], env={"IDEIL_CHECKER": "off"})
        app.wait_for("supervised idle", timeout=120)
        app.send_keys(HIDE_BAR)
        marks = watch_marks(app, "K.lean", 8)
        self.assertNotIn("✓✓", marks, "the re-checked mark without a re-check: %r" % marks)
        self.assertEqual(marks[-1], "–", "the file should end elaborated-only, a dash: %r" % marks)

    def checked_tabs(self, names, texts=None):
        """The app on one file per name of `names` (each a true theorem, or its text of `texts`),
        every tab shown once so that each is re-checked (`✓✓`), the last one left shown."""
        self.write("lean-toolchain", TOOLCHAIN)
        paths = [self.write(n, (texts or {}).get(n, "theorem t%d : 1 = 1 := rfl\n" % i))
                 for i, n in enumerate(names)]
        app = self.open(paths)
        app.wait_for("supervised idle", timeout=120)
        app.wait_for("check: con-leche ✓", timeout=60)
        app.send_keys(HIDE_BAR)
        for i, n in enumerate(names):
            app.wait_for(re.escape(n) + r" ✓✓ ", timeout=60)
            if i + 1 < len(names):
                app.send_keys(NEXT_TAB)
        for n in names:
            self.assertEqual(tab_mark(app, n), "✓✓", "tab %s is not re-checked: %r" % (n, app.row(0)))
        return app, paths

    def test_file_changed_on_disk_while_hidden(self):
        """A hidden tab whose file another program rewrites leaves the double tick without being
        shown, and shows the new text's errors once it is shown."""
        app, (a, _c) = self.checked_tabs(["A.lean", "C.lean"])
        with open(a, "w") as f:
            f.write("theorem t0 : 1 = 2 := rfl\n")
        app.wait_for(r"A\.lean Δ ", timeout=10)
        marks = watch_marks(app, "A.lean", 4)
        self.assertEqual(marks, ["Δ"], "the hidden tab's mark after the change on disk: %r" % marks)
        self.assertRegex(app.row(0), r"C\.lean ✓✓ ", "the shown tab lost its own mark")
        app.send_keys(NEXT_TAB)
        app.wait_for(r"A\.lean ⊗\d ", timeout=40)
        self.assertIn("1 = 2", app.text())

    def test_file_changed_on_disk_while_shown(self):
        """The shown tab's file is rewritten: the new text is checked; then, with unsaved edits,
        another change on disk is told and the tab never shows the double tick."""
        app, (_c, a) = self.checked_tabs(["C.lean", "A.lean"])
        with open(a, "w") as f:
            f.write("theorem t1 : 1 = 2 := rfl\n")
        app.wait_for(r"A\.lean ⊗\d ", timeout=40)
        self.assertNotRegex(app.row(0), r"A\.lean\*? ✓")
        with open(a, "w") as f:
            f.write("theorem t1 : 2 = 2 := rfl\n")
        marks = watch_marks(app, "A.lean", 8)
        self.assertNotIn("✓✓", marks, "a reloaded file read as re-checked without a save: %r" % marks)
        self.assertEqual(marks[-1], "–", "the reloaded clean text should end elaborated-only: %r" % marks)
        # unsaved edits, then the file changes again: the tab keeps its text and says so
        app.send_keys("<C-End>")
        app.paste("\n")
        app.wait_for(r"A\.lean\* ", timeout=10)
        with open(a, "w") as f:
            f.write("theorem t1 : 3 = 3 := rfl\n")
        app.wait_for("file changed on disk", timeout=10)
        marks = watch_marks(app, "A.lean", 5)
        self.assertNotIn("✓✓", marks, "a tab with unsaved edits over a changed file: %r" % marks)
        self.assertIn("2 = 2", app.text())

    def test_file_deleted_or_replaced_while_hidden(self):
        """A hidden tab whose file is deleted keeps its text as unsaved changes (a dash, never the
        double tick); one whose file is replaced by a rename over it is `Δ`."""
        app, (a, b, _c) = self.checked_tabs(["A.lean", "B.lean", "C.lean"])
        os.remove(a)
        other = self.write("B.new", "theorem t1 : 5 = 5 := rfl\n")
        os.replace(other, b)
        app.wait_for(r"A\.lean\* – ", timeout=10)
        app.wait_for(r"B\.lean Δ ", timeout=10)
        self.assertIn("file deleted on disk", app.text())
        for name in ("A.lean", "B.lean"):
            marks = watch_marks(app, name, 3)
            self.assertNotIn("✓✓", marks, "%s kept the double tick: %r" % (name, marks))
        self.assertFalse(os.path.exists(a), "the deleted file was written again without a save")

    def test_git_checkout_changes_many_open_files(self):
        """A `git checkout` that changes three open files at once: the two hidden tabs leave the
        double tick for `Δ`, the shown one is checked again."""
        git = shutil.which("git")
        if git is None:
            self.skipTest("no git")
        names = ["A.lean", "B.lean", "C.lean"]
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        ident = ["-c", "user.name=t", "-c", "user.email=t@example.org", "-c", "commit.gpgsign=false"]

        def run(*args):
            """`git` with `args` in the project; it must succeed."""
            r = subprocess.run([git, *ident, *args], cwd=self.proj, env=env, capture_output=True,
                               text=True, timeout=60)
            self.assertEqual(r.returncode, 0, "git %s: %s" % (" ".join(args), r.stdout + r.stderr))

        run("init", "-q", "-b", "one")
        for i, n in enumerate(names):
            self.write(n, "theorem t%d : 1 = 2 := rfl\n" % i)
        self.write("lean-toolchain", TOOLCHAIN)
        run("add", "-A")
        run("commit", "-q", "-m", "one")
        run("checkout", "-q", "-b", "two")
        for i, n in enumerate(names):
            self.write(n, "theorem t%d : 1 = 1 := rfl\n" % i)
        run("commit", "-q", "-a", "-m", "two")
        app, _paths = self.checked_tabs(names)
        run("checkout", "-q", "one")
        app.wait_for(r"A\.lean Δ ", timeout=10)
        app.wait_for(r"B\.lean Δ ", timeout=10)
        app.wait_for(r"C\.lean ⊗\d ", timeout=40)
        self.assertNotRegex(app.row(0), r"\.lean\*? ✓", "a tab kept a tick after the checkout")

    def test_kernel_off_marks_follow_what_was_checked(self):
        """With Lean's own kernel switched off the tab and the gutter tell one story: the saved
        file the re-check accepted has the double tick on its tab as beside its theorem; an
        unsaved edit, which no second checker has seen, is `K-` and no line keeps a tick."""
        self.write("lean-toolchain", TOOLCHAIN)
        k = self.write("K.lean", "theorem k1 : 1 = 1 := rfl\n")
        c = self.write("C.lean", "theorem c2 : 1 = 1 := rfl\n")
        app = self.open([k, c], env={"IDEIL_KERNEL": "skip"})
        app.wait_for("kernel: NONE", timeout=120)
        app.send_keys(HIDE_BAR)
        app.wait_for(r"K\.lean ✓✓ ", timeout=60)
        app.pump()
        self.assertRegex(app.text(), r"(?m)^✓✓ +1  theorem k1", "the gutter has no double tick")
        app.paste("\n")
        marks = watch_marks(app, "K.lean", 8)
        self.assertEqual(marks[-1], "K-", "an unsaved text with the kernel off should end K-: %r" % marks)
        self.assertNotIn("✓✓", marks[1:], "a tick without a second check of this text: %r" % marks)


if __name__ == "__main__":
    unittest.main()
