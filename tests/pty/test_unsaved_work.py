# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Unsaved work is never lost without a word, end to end in the terminal UI.

A quit keeps the unsaved buffers' recovery copies instead of asking, so it may skip the question
only for buffers whose current text is in a copy that was written and read back. Here the copy
cannot be written (the recovery folder cannot be written, a file is at its name, the file's name
cannot name a copy, the text is over the copy limit) and the quit must ask; a copy whose file no
longer reads as text must neither overwrite the file without a question nor be lost; deleting a
file with unsaved changes in the Explorer must say so first.

Each test starts the real `ideil` under the pty harness with a scratch settings folder
(`IDEIL_HOME=<tmp>/home`, the copies in `<tmp>/home/recover`), recovery on and no engine. Python
because the tests drive the app from outside as a black box through a pseudo-terminal
(harness_py.py); Lean has no pty test stack here.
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
from harness_py import ROOT, App, copy_text, instance_folders, read_copy, recovery_path  # noqa: E402

MARK = "TYPEDMARK"


class UnsavedWorkTest(unittest.TestCase):
    """The quit asks for every unsaved buffer without a written copy; restore and delete keep the
    unsaved text."""

    def setUp(self):
        """A project folder with one saved file, a scratch settings folder, no apps yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-unsaved-"))
        self.proj = os.path.join(self.tmp, "proj")
        os.makedirs(self.proj)
        self.path = os.path.join(self.proj, "a.lean")
        with open(self.path, "w") as f:
            f.write("def a := 1\n")
        self.home = os.path.join(self.tmp, "home")
        self.rdir = os.path.join(self.home, "recover")
        self.apps = []

    def tearDown(self):
        """Close every app, make the recovery folder writable again, remove the scratch folder."""
        for a in self.apps:
            a.close()
        if os.path.isdir(self.rdir):
            os.chmod(self.rdir, 0o700)
            for d in instance_folders(self.rdir):
                os.chmod(d, 0o700)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self, paths=None, env=None, cols=160, rows=30, timeout=None, quiet_crash=False):
        """Start the app on `paths` (default: the saved file) with recovery on, the scratch settings
        folder and no engine, plus `env`; wait for its first frame. `quiet_crash` as for `App`."""
        e = {"IDEIL_HOME": self.home, "IDEIL_RECOVERY": "on", "IDEIL_ENGINE": "off"}
        e.update(env or {})
        a = App(paths if paths is not None else self.path, cols, rows, env=e,
                quiet_crash=quiet_crash)
        self.apps.append(a)
        if timeout:
            a.wait_for(r"IDEiL  ", timeout)
        else:
            a.wait_start(r"IDEiL  ")
        return a

    def copy(self, path=None):
        """The recovery copy's path of `path` (default: the saved file)."""
        return recovery_path(path or self.path, {"IDEIL_HOME": self.home})

    def anywhere(self, marker):
        """The files under the scratch folder that hold `marker`."""
        hits = []
        for root, _, files in os.walk(self.tmp):
            for n in files:
                p = os.path.join(root, n)
                try:
                    with open(p, "rb") as f:
                        if marker.encode() in f.read():
                            hits.append(p)
                except OSError:
                    pass
        return hits

    def kill(self, a):
        """SIGKILL the app and wait for it to end."""
        a.signal(signal.SIGKILL)
        a.wait_until(lambda x: not x.proc.isalive(), "the app ended", 10)

    def assert_quit_asks(self, a, prompt):
        """Ctrl-Q does not quit: the quit dialog shows `prompt` (a regex) and the app runs on."""
        a.send_keys("<Esc><C-q>")
        a.wait_for(prompt)
        time.sleep(0.5)
        self.assertTrue(a.proc.isalive(), "the app did not quit")

    # -- A quit asks when copies cannot be written ------------------------

    def test_unwritable_recovery_folder(self):
        """The recovery folder at mode 0500 (as after a run as another user, or a full disk): the
        failed copy is said once while typing, Ctrl-Q asks naming the buffer, the text is kept;
        once the folder can be written again a write succeeds and Ctrl-Q quits keeping the copy,
        which the next start restores."""
        os.makedirs(self.rdir)
        os.chmod(self.rdir, 0o500)
        a = self.start()
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"Recovery copies cannot be written \(permission denied")
        self.assert_quit_asks(a, r"Unsaved changes in a\.lean")
        a.send_keys("<Esc>")
        a.wait_for_not(r"Unsaved changes in a\.lean")
        os.chmod(self.rdir, 0o700)
        a.send_keys("x")
        a.wait_until(lambda x: MARK in (copy_text(self.copy()) or ""), "the copy written", 10)
        a.send_keys("<Esc><C-q>")
        a.wait_exit(10)
        b = self.start()
        b.wait_for(r"Restored 1 unsaved buffer from recovery copies")
        b.wait_for(MARK)

    def test_file_at_the_recovery_folders_name(self):
        """A regular file where the recovery folder should be: Ctrl-Q asks, and Ctrl-S from the
        dialog saves the buffer and quits, with the text on disk."""
        os.makedirs(self.home)
        with open(self.rdir, "w") as f:
            f.write("not a folder\n")
        a = self.start()
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"Recovery copies cannot be written")
        self.assert_quit_asks(a, r"Unsaved changes in a\.lean")
        a.send_keys("<C-s>")
        a.wait_exit(10)
        self.assertIn(MARK, open(self.path).read())

    def test_name_that_cannot_name_a_copy(self):
        """A file named with a trailing blank gets no copy: it is named once while typing, and
        Ctrl-Q asks about it alone; its Discard (Tab, then Enter) discards, as the dialog says."""
        path = os.path.join(self.proj, "notes.lean ")
        with open(path, "w") as f:
            f.write("def n := 1\n")
        a = self.start(paths=path)
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"No recovery copy of notes\.lean⟨U\+0020⟩: its path begins or ends with a blank")
        self.assert_quit_asks(a, r"No recovery copy could be written for notes\.lean")
        a.send_keys("<Tab><Enter>")
        a.wait_exit(10)
        self.assertEqual(self.anywhere(MARK), [], "discarded, as the dialog said")

    def test_text_over_the_copy_limit(self):
        """A buffer over the 128 MiB copy limit gets no copy: it is named once, and Ctrl-Q asks."""
        big = os.path.join(self.proj, "big.lean")
        line = "-- " + "x" * 96 + "\n"
        with open(big, "w") as f:
            f.write(line * (129 * 1024 * 1024 // len(line) + 1))
        self.assertGreater(os.path.getsize(big), 128 * 1024 * 1024)
        a = self.start(paths=big, timeout=60)
        a.send_keys("y")
        a.wait_for(r"No recovery copy of big\.lean: larger than a recovery copy can hold "
                   r"\(128 MiB\)", 60)
        self.assert_quit_asks(a, r"No recovery copy could be written for big\.lean")

    # -- A quit removes no copy of what it did not save or name ---------------

    def copy_kinds(self):
        """The `(kind, text)` of each recovery copy in the recovery folder and its instance
        folders, sorted."""
        out = []
        for d in [self.rdir] + instance_folders(self.rdir):
            if not os.path.isdir(d):
                continue
            for n in os.listdir(d):
                if n.endswith(".tmp") or n.endswith(".bad") or n.startswith("inst-"):
                    continue
                r = read_copy(os.path.join(d, n))
                if r:
                    out.append((r[0]["kind"], r[1]))
        return sorted(out)

    def ask_config(self):
        """A settings file with `askToSaveOnQuit = on`, so that a quit with unsaved tabs asks."""
        cfg = os.path.join(self.tmp, "config")
        with open(cfg, "w") as f:
            f.write("version = 1\naskToSaveOnQuit = on\n")
        return {"IDEIL_CONFIG": cfg}

    @staticmethod
    def disk(path):
        """The text of the file `path`."""
        with open(path) as f:
            return f.read()

    def scratch_input(self, a):
        """Types `#eval 6 * 7` into the Scratchpad's input of `a` and waits for the input's
        copy."""
        a.send_keys("<F1>Lean: Scratchpad<Enter>")
        a.wait_for(r"λ>")
        a.send_keys("#eval 6 * 7")
        a.wait_for(r"#eval 6 \* 7")
        a.wait_until(lambda x: ("scratch", "#eval 6 * 7") in self.copy_kinds(),
                     "the input's copy", 10)

    def assert_input_back(self, paths=None, env=None):
        """The next start on `paths` restores the Scratchpad's input `#eval 6 * 7`."""
        b = self.start(paths=paths, env=env)
        b.send_keys("<F1>Lean: Scratchpad<Enter>")
        b.wait_for(r"Restored the unsent input from")
        b.wait_for(r"λ> #eval 6 \* 7")

    def test_save_then_quit_keeps_the_scratchpad_input(self):
        """With `askToSaveOnQuit = on`: Ctrl-S saves the file, then Ctrl-Q quits without a question
        and keeps the copy of the Scratchpad's input, which the next start restores."""
        env = self.ask_config()
        a = self.start(env=env)
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"a\.lean\*")
        self.scratch_input(a)
        a.send_keys("<Esc><C-s>")
        a.wait_until(lambda x: MARK in self.disk(self.path), "the save", 10)
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertEqual(self.copy_kinds(), [("scratch", "#eval 6 * 7")])
        self.assert_input_back(env=env)

    def test_save_all_from_the_quit_dialog_keeps_the_scratchpad_input(self):
        """With `askToSaveOnQuit = on`: Ctrl-Q asks about `a.lean` alone, and its Ctrl-S (Save All)
        saves the file and quits. The file's copy goes; the copy of the Scratchpad's input, which
        the dialog did not name, stays, and the next start restores the input."""
        env = self.ask_config()
        a = self.start(env=env)
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"a\.lean\*")
        self.scratch_input(a)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<C-s>")
        a.wait_exit(10)
        self.assertIn(MARK, self.disk(self.path))
        self.assertEqual(self.copy_kinds(), [("scratch", "#eval 6 * 7")])
        self.assert_input_back(env=env)

    def test_save_all_from_the_no_copy_dialog_keeps_the_scratchpad_input(self):
        """A file whose name cannot name a copy and a Scratchpad input: Ctrl-Q asks about the file
        alone (the no-recovery-copy dialog), and its Ctrl-S saves the file and quits. The input's
        copy stays, and the next start restores the input."""
        path = os.path.join(self.proj, "notes.lean ")
        with open(path, "w") as f:
            f.write("def n := 1\n")
        a = self.start(paths=path)
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"No recovery copy of notes\.lean⟨U\+0020⟩")
        self.scratch_input(a)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"No recovery copy could be written for notes\.lean")
        a.send_keys("<C-s>")
        a.wait_exit(10)
        self.assertIn(MARK, self.disk(path))
        self.assertEqual(self.copy_kinds(), [("scratch", "#eval 6 * 7")])
        self.assert_input_back(paths=path)

    def test_discard_from_the_quit_dialog_keeps_the_scratchpad_input(self):
        """With `askToSaveOnQuit = on`: Ctrl-Q asks about `a.lean` alone, and its Discard (Tab,
        then Enter) quits. The file's changes and copy go and the file on disk is as it was; the
        copy of the Scratchpad's input, which the dialog did not name, stays, and the next start
        restores the input."""
        env = self.ask_config()
        a = self.start(env=env)
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"a\.lean\*")
        self.scratch_input(a)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<Tab><Enter>")
        a.wait_exit(10)
        self.assertEqual(self.disk(self.path), "def a := 1\n")
        self.assertEqual(self.copy_kinds(), [("scratch", "#eval 6 * 7")])
        self.assertEqual(self.anywhere(MARK), [], "the named changes were discarded")
        self.assert_input_back(env=env)

    # -- The crash handler replaces the copy whole ---------------------------

    def test_crash_handler_replaces_the_copy_whole(self):
        """A fatal signal (SIGQUIT) right after a keystroke: the crash handler writes the newest
        text beside the durable copy and renames it over it (a new file, not the old one cut and
        rewritten in place), so a crash during that write leaves the old copy whole; nothing is
        left beside it and the next start restores the newest text."""
        a = self.start(quiet_crash=True)  # it crashes on purpose: no report from the system
        a.send_keys("-- first ")
        a.wait_until(lambda x: "-- first" in (copy_text(self.copy()) or ""), "the copy", 10)
        before = os.stat(self.copy()).st_ino
        a.send_keys("SECOND")
        a.send_keys("<Left>")
        a.wait_for(r"Ln 1, Col 15")
        a.signal(signal.SIGQUIT)
        a.wait_until(lambda x: not x.proc.isalive(), "the app ended", 10)
        self.assertEqual(copy_text(self.copy()), "-- first SECONDdef a := 1\n")
        self.assertNotEqual(os.stat(self.copy()).st_ino, before, "a new file renamed over it")
        self.assertEqual([n for d in [self.rdir] + instance_folders(self.rdir)
                          for n in os.listdir(d) if n.endswith(".tmp")], [])
        b = self.start()
        b.wait_for(r"-- first SECONDdef a := 1")

    # -- Restoring a copy whose file no longer reads as text --------------

    def make_unreadable(self):
        """Type into the saved file, wait for its copy, SIGKILL, then replace the file with bytes
        that are not UTF-8 (newer on disk); the bytes written."""
        a = self.start()
        a.send_keys("-- " + MARK + " ")
        a.wait_until(lambda x: MARK in (copy_text(self.copy()) or ""), "the copy written", 10)
        self.kill(a)
        newer = b"caf\xe9 newer bytes from another tool\n"
        with open(self.path, "wb") as f:
            f.write(newer)
        st = os.stat(self.path)
        os.utime(self.path, (st.st_atime, st.st_mtime + 5))
        return newer

    def test_restore_over_an_unreadable_file_asks_before_saving(self):
        """Started on the folder: the copy's text comes back with a notice saying the file no longer
        reads as text, and Ctrl-S asks before overwriting the file, whose bytes stay."""
        newer = self.make_unreadable()
        b = self.start(paths=self.proj)
        b.wait_for(r"the file on disk can no longer be read as text")
        b.wait_for(MARK)
        b.send_keys("<C-s>")
        b.wait_for(r"changed on disk since it was opened")
        with open(self.path, "rb") as f:
            self.assertEqual(f.read(), newer)

    def test_restore_into_a_tab_that_cannot_load_keeps_the_copy(self):
        """Started on the file: its tab cannot load it, so the copy is not applied, the message
        says it is kept, and it is still there after the copy delay and after a quit."""
        self.make_unreadable()
        b = self.start()
        b.wait_for(r"the recovery copy of a\.lean is kept, not\s+restored")
        time.sleep(3)
        self.assertIn(MARK, copy_text(self.copy()) or "", "the copy is kept")
        b.send_keys("<Esc><C-q>")
        b.wait_exit(10)
        self.assertIn(MARK, copy_text(self.copy()) or "", "the copy is kept after the quit")

    # -- Deleting a file with unsaved changes ------------------------------

    def explorer_delete(self, a):
        """Explorer: Delete on the first file of the tree (the dialog left open)."""
        if "▾ proj" not in a.text():
            a.send_keys("<C-b>")
        a.wait_for(r"▾ proj")
        a.send_keys("<F6>")
        time.sleep(0.3)
        a.send_keys("<Home>")
        time.sleep(0.2)
        a.send_keys("<Down>")
        time.sleep(0.3)
        a.send_keys("<C-p>")
        time.sleep(0.4)
        a.send_keys(">Explorer: Delete")
        time.sleep(0.4)
        a.send_keys("<Enter>")

    def test_delete_with_unsaved_changes_asks(self):
        """Explorer: Delete of a file with unsaved changes asks VS Code's question, Cancel selected:
        Enter cancels, the tab keeps its changes and its copy; Move to Trash then deletes and the
        tab closes."""
        trash = os.path.join(self.tmp, "trash")
        os.makedirs(trash)
        with open(os.path.join(self.proj, "lakefile.lean"), "w") as f:
            f.write("import Lake\nopen Lake DSL\npackage proj\n")
        # the checkout's toolchain, never elan's default (the engine is off anyway)
        shutil.copy(os.path.join(ROOT, "lean-toolchain"), self.proj)
        a = self.start(env={"IDEIL_TRASH": trash}, rows=40)
        a.send_keys("<C-End>-- " + MARK)
        a.wait_until(lambda x: MARK in (copy_text(self.copy()) or ""), "the copy written", 10)
        self.explorer_delete(a)
        a.wait_for(r"You are deleting a\.lean with unsaved changes\. Do you want to continue\?")
        a.wait_for(r"Your changes will be lost if you don't save them\.")
        a.send_keys("<Enter>")  # Cancel is selected
        a.wait_for_not(r"You are deleting")
        time.sleep(2)
        self.assertIn(MARK, copy_text(self.copy()) or "", "the copy is kept")
        self.assertTrue(os.path.exists(self.path), "nothing deleted")
        self.explorer_delete(a)
        a.wait_for(r"You are deleting a\.lean with unsaved changes")
        a.send_keys("<Left><Enter>")
        a.wait_for(r"Moved a\.lean to the Trash")

    # -- A file that changed on disk into something that cannot be read --------

    def test_failed_reload_keeps_the_text_and_save_asks(self):
        """The shown, saved file is replaced on disk by bytes that are not UTF-8: the tab says so
        once, keeps its text, counts as modified, and Ctrl-S asks before overwriting the file,
        whose bytes stay."""
        a = self.start()
        a.wait_for(r"def a := 1")
        bad = b"def a := 2 -- \xff\xfe\n"
        with open(self.path, "wb") as f:
            f.write(bad)
        a.wait_for(r"a\.lean: the file on disk can no longer be read \(not valid UTF-8 text\)",
                   timeout=10)
        a.wait_for(r"a\.lean\*")
        self.assertIn("def a := 1", a.text())
        a.send_keys("<C-s>")
        a.wait_for(r"changed on disk since it was opened")
        with open(self.path, "rb") as f:
            self.assertEqual(f.read(), bad)

    def test_failed_reload_takes_the_tick_back(self):
        """With the real engine: a checked file's tab shows `✓✓`; the file is replaced by a false
        theorem in bytes that are not UTF-8; within a few seconds the tab stops showing `✓✓`
        and says why."""
        from test_verdict_ground import TOOLCHAIN, marks  # noqa: E402
        lake = os.path.join(os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"], "bin", "lake")
        with open(os.path.join(self.proj, "lean-toolchain"), "w") as f:
            f.write(TOOLCHAIN)
        with open(os.path.join(self.proj, "lakefile.toml"), "w") as f:
            f.write('name = "p"\ndefaultTargets = ["A", "C"]\n[[lean_lib]]\nname = "A"\n'
                    '[[lean_lib]]\nname = "C"\n')
        apath = os.path.join(self.proj, "A.lean")
        with open(apath, "w") as f:
            f.write("theorem t : 1 + 1 = 2 := rfl\n")
        # a second tab, so the tab row (where the marks are read) is shown
        cpath = os.path.join(self.proj, "C.lean")
        with open(cpath, "w") as f:
            f.write("theorem c : 1 = 1 := rfl\n")
        r = subprocess.run([lake, "build"], cwd=self.proj, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        a = App([apath, cpath], 170, 34, env={"IDEIL_HOME": self.home, "IDEIL_ENGINE": "supervised",
                                       "IDEIL_STATUS_BAR": "off"})
        self.apps.append(a)
        a.wait_for(r"A\.lean ✓✓", timeout=180)
        with open(apath, "wb") as f:
            f.write(b"theorem t : 1 + 1 = 3 := rfl -- \xff\xfe\n")
        a.wait_for(r"A\.lean: the file on disk can no longer be read", timeout=10)
        a.wait_until(lambda x: marks(x, ["A.lean"])[0] != "✓✓", "the tick taken back", 5)


if __name__ == "__main__":
    unittest.main()
