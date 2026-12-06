# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Every quit route names unsaved text before it is lost, end to end in the terminal UI.

The rule: at every quit, each piece of unsaved text (a tab, the Scratchpad's input) is in a saved
file, in a current recovery copy, or named by a quit dialog the user answered. A quit dialog acts
on what it named when it opened, never on what is true when a button is pressed; a copy the user
discarded that cannot be removed is told about at the quit, and the next start does not restore it.

Each test starts the real `ideil` under the pty harness with a scratch settings folder
(`IDEIL_HOME=<tmp>/home`, copies in `<tmp>/home/recover`) and no engine, drives a quit route, then
starts again on the same home and asserts what comes back. The recovery folder is made read-only
(mode 0500) to make copy writes and removals fail; the copies-off cases use `IDEIL_RECOVERY=off`.
Python because the tests drive the app from outside through a pseudo-terminal (harness_py.py).
"""

import os
import shutil
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, read_copy  # noqa: E402

MARK = "TYPEDMARK"
INPUT = "#eval 6 * 7"
INPUT_RE = r"#eval 6 \* 7"
INPUT_ONLY = r"The Scratchpad's input has no recovery copy"


class QuitNamesUnsavedTest(unittest.TestCase):
    """Discard and Save All act on what the dialog named; copies off name the input; a copy that
    cannot be removed is told about and not restored."""

    def setUp(self):
        """A project with one saved file, a scratch settings folder, no apps yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-quitnames-"))
        self.proj = os.path.join(self.tmp, "proj")
        os.makedirs(self.proj)
        self.path = os.path.join(self.proj, "a.lean")
        with open(self.path, "w") as f:
            f.write("def a := 1\n")
        self.home = os.path.join(self.tmp, "home")
        self.rdir = os.path.join(self.home, "recover")
        self.cfg = os.path.join(self.tmp, "config")
        self.apps = []

    def tearDown(self):
        """Close every app, give back the folders' modes, remove the scratch folder."""
        for a in self.apps:
            a.close()
        for d in (self.home, self.rdir):
            if os.path.isdir(d):
                os.chmod(d, 0o700)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self, ask=False, recovery="on"):
        """Start the app on the saved file (with `askToSaveOnQuit = on` when `ask`, copies on or
        off) and wait for its first frame."""
        with open(self.cfg, "w") as f:
            f.write("version = 1\n" + ("askToSaveOnQuit = on\n" if ask else ""))
        env = {"IDEIL_HOME": self.home, "IDEIL_RECOVERY": recovery, "IDEIL_ENGINE": "off",
               "IDEIL_CONFIG": self.cfg}
        a = App(self.path, 160, 30, env=env)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    def copies(self):
        """The `(kind, text)` of each recovery copy in the folder, sorted."""
        out = []
        if os.path.isdir(self.rdir):
            for n in os.listdir(self.rdir):
                if n.endswith(".tmp") or n.endswith(".bad"):
                    continue
                r = read_copy(os.path.join(self.rdir, n))
                if r:
                    out.append((r[0]["kind"], r[1]))
        return sorted(out)

    def disk(self):
        """The text of the saved file."""
        with open(self.path) as f:
            return f.read()

    def edit_tab(self, a):
        """Types into the file's tab."""
        a.send_keys("-- " + MARK + " ")
        a.wait_for(r"a\.lean\*")

    def type_input(self, a, wait_copy=True):
        """Types the Scratchpad's input; with `wait_copy`, waits for its copy."""
        a.send_keys("<F1>Lean: Scratchpad<Enter>")
        a.wait_for(r"λ>")
        a.send_keys(INPUT)
        a.wait_for(INPUT_RE)
        if wait_copy:
            a.wait_until(lambda x: ("scratch", INPUT) in self.copies(), "the input's copy", 10)

    def wait_copies(self, a, n):
        """Waits until the folder holds `n` copies."""
        a.wait_until(lambda x: len(self.copies()) >= n, "the copies", 10)

    def restart(self, recovery="on"):
        """Gives the folders their modes back, starts again on the same home, and returns the app
        with the Scratchpad shown, plus whether the tab's typed text came back."""
        for d in (self.home, self.rdir):
            if os.path.isdir(d):
                os.chmod(d, 0o700)
        b = self.start(recovery=recovery)
        time.sleep(1.0)
        b.pump()
        mark = MARK in b.text()
        b.send_keys("<F1>Lean: Scratchpad<Enter>")
        b.wait_for(r"λ>")
        time.sleep(0.5)
        b.pump()
        return b, mark

    # -- Discard acts on what the dialog named -------------------------------

    def test_discard_names_the_input_whose_copy_failed_while_the_dialog_was_open(self):
        """The input's newest edit has no copy yet when the folder stops taking writes; the quit
        dialog (opened while copies were on) names only a.lean. Its Discard does not quit: the
        input's write failed, so a dialog names the input with Quit and Cancel. Cancel keeps IDEiL
        open; once the folder takes writes again the quit keeps the input, which the next start
        restores whole, and a.lean's discarded change is gone."""
        a = self.start(ask=True)
        self.edit_tab(a)
        self.type_input(a)
        # the edit, the folder made read-only and the quit key, all before the edit's copy is due
        # (one second after the edit)
        # (Esc first: an Esc and a key in one read are one Alt key)
        a.send_keys(" + 1<Esc>")
        time.sleep(0.2)
        os.chmod(self.rdir, 0o500)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.wait_for(r"Recovery copies cannot be written", 10)
        a.send_keys("<C-q>")
        a.wait_for(INPUT_ONLY + r" \(")
        a.wait_for(r"It cannot be saved to a file\. Quitting loses it\.")
        time.sleep(0.5)
        self.assertTrue(a.proc.isalive(), "the Discard did not quit: the input was not named")
        a.send_keys("<Esc>")
        a.wait_for_not(INPUT_ONLY)
        # the folder takes writes again: the next edit's copies are written, the input's too
        os.chmod(self.rdir, 0o700)
        a.send_keys("x")
        a.wait_until(lambda x: ("scratch", INPUT + " + 1") in self.copies(), "the input's copy", 10)
        # (the copy is on disk before the shell's next tick takes its outcome and copies count as
        # writable again; the screen shows nothing of that, so a tick's worth of time passes)
        time.sleep(0.5)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertEqual(self.disk(), "def a := 1\n")
        b, mark = self.restart()
        self.assertFalse(mark, "a.lean's change was discarded, as the dialog said")
        b.wait_for(r"λ> " + INPUT_RE + r" \+ 1")

    def test_quit_from_the_input_dialog_loses_only_what_it_named(self):
        """The same start, then Quit in the input's dialog: the user chose to lose the input. The
        older copies cannot be removed (the folder is read-only), so the quit says so first; the
        next start restores neither a.lean's change nor the input."""
        a = self.start(ask=True)
        self.edit_tab(a)
        self.type_input(a)
        self.wait_copies(a, 2)
        a.send_keys(" + 1")
        a.wait_for(INPUT_RE + r" \+ 1")
        os.chmod(self.rdir, 0o500)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<C-q>")
        a.wait_for(INPUT_ONLY)
        a.send_keys("<C-q>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean, the Scratchpad's input")
        a.wait_for(r"The next start does not restore them\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        b, mark = self.restart()
        self.assertFalse(mark, "a.lean's discarded change came back")
        self.assertNotIn(INPUT, b.text(), "the input the user chose to lose came back")

    # -- Copies off: the input is named --------------------------------------

    def test_copies_off_quit_with_only_the_input_asks(self):
        """`IDEIL_RECOVERY=off` and only the Scratchpad's input: Ctrl-Q asks, saying the input
        cannot be saved, with Quit and Cancel; Cancel stays, the quit key quits."""
        a = self.start(recovery="off")
        self.type_input(a, wait_copy=False)
        a.send_keys("<Esc><C-q>")
        a.wait_for(INPUT_ONLY + r" \(recovery copies are off\)\.")
        a.wait_for(r"It cannot be saved to a file\. Quitting loses it\.")
        a.wait_for(r"\[ ?Quit ?\]")
        self.assertNotIn("Save All", a.text())
        a.send_keys("<Esc>")
        a.wait_for_not(INPUT_ONLY)
        time.sleep(0.3)
        self.assertTrue(a.proc.isalive())
        a.send_keys("<C-q>")
        a.wait_for(INPUT_ONLY)
        a.send_keys("<C-q>")
        a.wait_exit(10)

    def test_copies_off_dialog_names_the_input_beside_the_tab(self):
        """Copies off, a.lean and the input unsaved: the quit dialog names both. Save All saves
        a.lean, then the quit asks about the input alone; its Quit ends IDEiL with a.lean saved."""
        a = self.start(recovery="off")
        self.edit_tab(a)
        self.type_input(a, wait_copy=False)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean, the Scratchpad's input\.")
        a.send_keys("<C-s>")
        a.wait_for(INPUT_ONLY + r" \(recovery copies are off\)\.")
        self.assertIn(MARK, self.disk())
        self.assertTrue(a.proc.isalive())
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertIn(MARK, self.disk())

    def test_copies_off_discard_names_both(self):
        """Copies off: the dialog's Discard quits; the file keeps its saved text and nothing is
        restored (the user chose to discard both)."""
        a = self.start(recovery="off")
        self.edit_tab(a)
        self.type_input(a, wait_copy=False)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean, the Scratchpad's input\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertEqual(self.disk(), "def a := 1\n")
        b, mark = self.restart(recovery="off")
        self.assertFalse(mark)
        self.assertNotIn(INPUT, b.text())

    # -- A copy that cannot be removed ---------------------------------------

    def test_discard_with_a_copy_that_cannot_be_removed(self):
        """The dialog names a.lean; then the folder becomes read-only and Discard cannot remove
        a.lean's copy. The quit says so and that the next start does not restore it; the next
        start restores the input (kept) but not a.lean's discarded change."""
        a = self.start(ask=True)
        self.edit_tab(a)
        self.type_input(a)
        self.wait_copies(a, 2)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        os.chmod(self.rdir, 0o500)
        a.send_keys("<C-q>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.wait_for(r"The next start does not restore them\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        b, mark = self.restart()
        self.assertFalse(mark, "the discarded change came back")
        b.wait_for(r"λ> " + INPUT_RE)
        self.assertEqual(self.copies(), [("scratch", INPUT)], "the marked copy is removed")

    def test_save_all_with_a_copy_that_cannot_be_removed(self):
        """The dialog's Save All saves a.lean but cannot remove its copy (read-only folder): the
        quit says so; the next start shows the saved file, with no restored change over it."""
        a = self.start(ask=True)
        self.edit_tab(a)
        self.type_input(a)
        self.wait_copies(a, 2)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        os.chmod(self.rdir, 0o500)
        a.send_keys("<C-s>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        self.assertIn(MARK, self.disk())
        b, mark = self.restart()
        self.assertTrue(mark, "the saved text is shown")
        self.assertNotIn("Restored unsaved changes", b.text())
        self.assertNotIn("changed on disk", b.text())
        b.wait_for(r"λ> " + INPUT_RE)

    def test_no_copy_dialog_discard_with_an_older_copy_that_cannot_be_removed(self):
        """Copies written; the folder becomes read-only and a new edit's copy fails, so the quit
        asks about a.lean (the no-recovery-copy dialog). Its Discard cannot remove the older
        copy: the quit says so, and the next start does not restore the older text."""
        a = self.start()
        self.edit_tab(a)
        self.wait_copies(a, 1)
        os.chmod(self.rdir, 0o500)
        a.send_keys("z")
        a.send_keys("<C-q>")
        a.wait_for(r"No recovery copy could be written for a\.lean\.")
        a.send_keys("<C-q>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        _, mark = self.restart()
        self.assertFalse(mark, "the older text the user discarded came back")

    def test_nothing_can_be_written_says_the_copy_comes_back(self):
        """The recovery folder and the settings folder are both read-only: the marker cannot be
        written, so the quit says the next start restores the copy, and it does."""
        a = self.start(ask=True)
        self.edit_tab(a)
        self.wait_copies(a, 1)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        os.chmod(self.rdir, 0o500)
        os.chmod(self.home, 0o500)
        a.send_keys("<C-q>")
        a.wait_for(r"The next start restores them, because IDEiL could not record this\.")
        a.send_keys("<C-q>")
        a.wait_exit(10)
        _, mark = self.restart()
        self.assertTrue(mark, "the quit said the copy comes back")


if __name__ == "__main__":
    unittest.main(verbosity=2)
