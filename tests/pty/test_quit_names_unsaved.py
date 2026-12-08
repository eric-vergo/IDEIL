# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Every quit route names unsaved text before it is lost, end to end in the terminal UI.

The rule: at every quit, each piece of unsaved text (a tab, the Scratchpad's input) is in a saved
file, in a current recovery copy, or named by a quit dialog the user answered. A quit dialog acts
on what it named when it opened, never on what is true when a button is pressed; a copy the user
discarded that cannot be removed is told about at the quit, and the next start does not restore it.

Each test starts the real `ideil` under the pty harness with a scratch settings folder
(`IDEIL_HOME=<tmp>/home`, copies in the instance's folder `<tmp>/home/recover/inst-…`) and no
engine, drives a quit route, then starts again on the same home and asserts what comes back. The
recovery folder and the instance folders are made read-only (mode 0500) to make copy writes and
removals fail; the copies-off cases use `IDEIL_RECOVERY=off`. A quit question takes no quit key:
its Discard is Tab then Enter, the Quit of the input's dialog too, and the Quit of the dialog of
copies that could not be removed is Enter.
Python because the tests drive the app from outside through a pseudo-terminal (harness_py.py).
"""

import os
import shutil
import signal
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, instance_folders, read_copy  # noqa: E402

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
        self.unlock()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def lock(self, home=False):
        """Makes the recovery folder and every instance folder in it read-only (0500), and the
        settings folder too with `home`."""
        for d in instance_folders(self.rdir) + [self.rdir] + ([self.home] if home else []):
            os.chmod(d, 0o500)

    def unlock(self):
        """Gives the settings folder, the recovery folder and the instance folders 0700 back."""
        for d in [self.home, self.rdir]:
            if os.path.isdir(d):
                os.chmod(d, 0o700)
        for d in instance_folders(self.rdir):
            os.chmod(d, 0o700)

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
        self.unlock()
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
        self.lock()
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.wait_for(r"Recovery copies cannot be written", 10)
        a.send_keys("<Tab><Enter>")
        a.wait_for(INPUT_ONLY + r" \(")
        a.wait_for(r"It cannot be saved to a file\. Quitting loses it\.")
        time.sleep(0.5)
        self.assertTrue(a.proc.isalive(), "the Discard did not quit: the input was not named")
        a.send_keys("<Esc>")
        a.wait_for_not(INPUT_ONLY)
        # the folder takes writes again: the next edit's copies are written, the input's too
        self.unlock()
        a.send_keys("x")
        a.wait_until(lambda x: ("scratch", INPUT + " + 1") in self.copies(), "the input's copy", 10)
        # (the copy is on disk before the shell's next tick takes its outcome and copies count as
        # writable again; the screen shows nothing of that, so a tick's worth of time passes)
        time.sleep(0.5)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<Tab><Enter>")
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
        self.lock()
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in a\.lean\. ")
        a.send_keys("<Tab><Enter>")
        a.wait_for(INPUT_ONLY)
        a.send_keys("<Tab><Enter>")
        a.wait_for(r"IDEiL could not remove the recovery copies of these 2 items:")
        a.wait_for(r"│   a\.lean ")
        a.wait_for(r"│   the Scratchpad's input ")
        a.wait_for(r"The next start does not restore them\.")
        a.send_keys("<Enter>")
        a.wait_exit(10)
        b, mark = self.restart()
        self.assertFalse(mark, "a.lean's discarded change came back")
        self.assertNotIn(INPUT, b.text(), "the input the user chose to lose came back")

    # -- Copies off: the input is named --------------------------------------

    def test_copies_off_quit_with_only_the_input_asks(self):
        """`IDEIL_RECOVERY=off` and only the Scratchpad's input: Ctrl-Q asks, saying the input
        cannot be saved, with Quit and Cancel; Cancel stays; the quit key does not answer it; its
        Quit (Tab, then Enter) quits."""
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
        time.sleep(0.3)
        self.assertTrue(a.proc.isalive(), "the quit key answered the input's dialog")
        a.send_keys("<Tab><Enter>")
        a.wait_exit(10)

    def test_copies_off_dialog_names_the_input_beside_the_tab(self):
        """Copies off, a.lean and the input unsaved: the quit dialog names both. Save All saves
        a.lean, then the quit asks about the input alone; its Quit ends IDEiL with a.lean saved."""
        a = self.start(recovery="off")
        self.edit_tab(a)
        self.type_input(a, wait_copy=False)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in the Scratchpad's input, a\.lean\.")
        a.send_keys("<C-s>")
        a.wait_for(INPUT_ONLY + r" \(recovery copies are off\)\.")
        self.assertIn(MARK, self.disk())
        self.assertTrue(a.proc.isalive())
        a.send_keys("<Tab><Enter>")
        a.wait_exit(10)
        self.assertIn(MARK, self.disk())

    def test_copies_off_discard_names_both(self):
        """Copies off: the dialog's Discard quits; the file keeps its saved text and nothing is
        restored (the user chose to discard both)."""
        a = self.start(recovery="off")
        self.edit_tab(a)
        self.type_input(a, wait_copy=False)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in the Scratchpad's input, a\.lean\.")
        a.send_keys("<Tab><Enter>")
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
        self.lock()
        a.send_keys("<Tab><Enter>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.wait_for(r"The next start does not restore them\.")
        a.send_keys("<Enter>")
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
        self.lock()
        a.send_keys("<C-s>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.send_keys("<Enter>")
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
        self.lock()
        a.send_keys("z")
        a.send_keys("<C-q>")
        a.wait_for(r"No recovery copy could be written for a\.lean\.")
        a.send_keys("<Tab><Enter>")
        a.wait_for(r"IDEiL could not remove the recovery copies of a\.lean\.")
        a.send_keys("<Enter>")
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
        self.lock(home=True)
        a.send_keys("<Tab><Enter>")
        a.wait_for(r"The next start restores them, because IDEiL could not record this\.")
        a.send_keys("<Enter>")
        a.wait_exit(10)
        _, mark = self.restart()
        self.assertTrue(mark, "the quit said the copy comes back")

    # -- Every item listed; a quit request never answers the question ------

    def five_items(self, a):
        """Types into a.lean, four new files and the Scratchpad's input (copies off, so each is
        named): six unsaved items."""
        self.edit_tab(a)
        for i in range(4):
            a.send_keys("<F1>File: New File<Enter>")
            a.wait_for(r"untitled-%d" % (i + 1))
            a.send_keys("text %d" % i)
            a.wait_for(r"untitled-%d[^ ]*\*" % (i + 1))
        self.type_input(a, wait_copy=False)

    def test_every_unsaved_item_is_listed(self):
        """Copies off, a.lean, four new files and the input unsaved: the quit dialog says how many
        there are and lists each on a line of its own, the input first; nothing hides behind a
        count. The message line gives the number, never two names and a count."""
        a = self.start(recovery="off")
        self.five_items(a)
        a.send_keys("<Esc><C-q>")
        a.wait_for(r"Unsaved changes in these 6 items:")
        a.wait_for(r"Unsaved changes in 6 items, listed in the dialog\. Ctrl-S saves all, Tab and "
                   r"Enter discard, Esc cancels")
        rows = a.text().splitlines()
        lead = next(i for i, r in enumerate(rows) if "Unsaved changes in these 6 items:" in r)
        listed = [r.strip("│ ").strip() for r in rows[lead + 1:lead + 7]]
        self.assertEqual(listed, ["the Scratchpad's input", "a.lean", "untitled-1.lean",
                                  "untitled-2.lean", "untitled-3.lean", "untitled-4.lean"],
                         "\n".join(rows))
        self.assertNotIn("(+", a.text())
        a.send_keys("<Esc>")
        a.wait_for_not(r"Unsaved changes in these")

    def open_many(self, names, cols, rows):
        """The app on the files `names` of the project (each made, then typed into: unsaved),
        copies off, in a `cols × rows` terminal, at its first frame."""
        paths = []
        for n in names:
            p = os.path.join(self.proj, n)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w") as f:
                f.write("def a := 1\n")
            paths.append(p)
        with open(self.cfg, "w") as f:
            f.write("version = 1\n")
        env = {"IDEIL_HOME": self.home, "IDEIL_RECOVERY": "off", "IDEIL_ENGINE": "off",
               "IDEIL_CONFIG": self.cfg}
        a = App(paths, cols, rows, env=env)
        self.apps.append(a)
        # the first frame itself (any character but a space: the empty screen is all spaces); a key
        # sent before it can arrive before the terminal is in raw mode, which drops it
        a.wait_start(r"IDEiL" if cols >= 60 else r"\S")
        for _ in names:
            a.send_keys("x")
            time.sleep(0.05)
            a.send_keys("<C-PgDn>")
            time.sleep(0.05)
        return a

    def test_scroll_hint_on_its_own_row_at_each_size(self):
        """Forty unsaved files at 80 × 24, 60 × 16 and 40 × 10: the quit dialog's line that the list
        scrolls is drawn whole, inside the box, at the first show and after Page Down; Esc leaves
        every file unsaved."""
        names = ["f%02d.lean" % i for i in range(40)]
        for cols, rows in ((80, 24), (60, 16), (40, 10)):
            a = self.open_many(names, cols, rows)
            a.send_keys("<C-q>")
            a.wait_for(r"│ The list scrolls: Page Down\.")
            a.send_keys("<PgDn>")
            time.sleep(0.3)
            a.pump()
            self.assertIn("│ The list scrolls: Page Down.", a.text(), "%dx%d\n%s" % (cols, rows, a.text()))
            a.send_keys("<Esc>")
            a.wait_for_not(r"The list scrolls")
            self.assertTrue(a.proc.isalive())
            a.close()

    def test_too_small_for_the_list_offers_cancel_alone(self):
        """Forty unsaved files in a 60 × 5 terminal: no row is left for the list, so the dialog
        says so and offers Cancel alone; Tab and Enter cancel (no Discard nobody could read), the
        files keep their changes."""
        names = ["f%02d.lean" % i for i in range(40)]
        a = self.open_many(names, 60, 5)
        a.send_keys("<C-q>")
        a.wait_for(r"Too small to list the items")
        self.assertIn("[Cancel]", a.text())
        self.assertNotIn("[Discard]", a.text())
        a.send_keys("<C-s>")
        time.sleep(0.3)
        a.send_keys("<Tab><Enter>")
        a.wait_for_not(r"Too small to list the items")
        self.assertTrue(a.proc.isalive())
        with open(os.path.join(self.proj, names[0])) as f:
            self.assertEqual(f.read(), "def a := 1\n")

    def test_two_files_of_one_name_are_told_apart(self):
        """a.lean and sub/a.lean unsaved: the quit dialog and the message line list them as
        proj/a.lean and sub/a.lean, as VS Code's tab labels tell them apart."""
        a = self.open_many(["a.lean", "sub/a.lean"], 120, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 2 items:")
        a.wait_for(r"Unsaved changes in proj/a\.lean, sub/a\.lean\.")
        rows = a.text().splitlines()
        lead = next(i for i, r in enumerate(rows) if "Unsaved changes in these 2 items:" in r)
        listed = [r.split("│")[1].strip() for r in rows[lead + 1:lead + 3]]
        self.assertEqual(listed, ["proj/a.lean", "sub/a.lean"], "\n".join(rows))
        a.send_keys("<Esc>")

    def listed_rows(self, a, n):
        """The `n` item rows of the open quit dialog's list, each its text inside the frame."""
        rows = a.text().splitlines()
        lead = next(i for i, r in enumerate(rows) if "Unsaved changes in these %d items:" % n in r)
        return [r.split("│")[1].strip() for r in rows[lead + 1:lead + 1 + n]]

    def test_names_shortening_makes_equal_are_told_apart(self):
        """Two unsaved files whose folders differ only inside the part a shortened name drops:
        the quit dialog lists them by labels that differ and show the place where they differ,
        each within 60 columns."""
        d1 = "d" * 40 + "1" + "e" * 40
        d2 = "d" * 40 + "2" + "e" * 40
        a = self.open_many([d1 + "/a.lean", d2 + "/a.lean"], 160, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 2 items:")
        listed = self.listed_rows(a, 2)
        self.assertNotEqual(listed[0], listed[1], a.text())
        self.assertIn("d1e", listed[0], a.text())
        self.assertIn("d2e", listed[1], a.text())
        self.assertTrue(all(len(x) <= 60 and x.endswith("/a.lean") for x in listed), listed)
        a.send_keys("<Esc>")

    def test_names_that_differ_in_the_middle_are_drawn_apart_in_a_narrow_terminal(self):
        """Two unsaved files whose names (56 characters) differ only in their 21st character, in a
        40 x 24 terminal: the box is narrower than the names, and the quit dialog draws them as two
        different rows that show the character where they differ, each ending with `.lean`."""
        n1 = "a" * 20 + "X" + "b" * 30 + ".lean"
        n2 = "a" * 20 + "Y" + "b" * 30 + ".lean"
        a = self.open_many([n1, n2], 40, 24)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 2 items:")
        listed = self.listed_rows(a, 2)
        self.assertNotEqual(listed[0], listed[1], a.text())
        self.assertIn("aX", listed[0], a.text())
        self.assertIn("aY", listed[1], a.text())
        self.assertTrue(all(x.endswith(".lean") for x in listed), listed)
        self.assertIn("[Discard]", a.text())
        a.send_keys("<Esc>")

    def test_names_that_draw_alike_are_listed_apart(self):
        """Six unsaved files whose names draw alike as they are: a space at the end, two spaces, a
        braille blank (U+2800) in place of a space, two private-use characters, and a letter with
        an accent written twice. The quit dialog writes each such character as its code and lists
        six different rows."""
        names = ["a.lean ", "a  b.lean", "a\u2800b.lean", "c\ue000.lean", "c\ue001.lean",
                 "e\u0301\u0301.lean"]
        a = self.open_many(names, 120, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 6 items:")
        listed = self.listed_rows(a, 6)
        self.assertEqual(len(set(listed)), 6, listed)
        for code in ("⟨U+0020⟩", "⟨U+2800⟩", "⟨U+E000⟩", "⟨U+E001⟩", "e⟨U+0301⟩⟨U+0301⟩"):
            self.assertTrue(any(code in x for x in listed), (code, listed))
        a.send_keys("<Esc>")

    def test_a_wide_name_fits_its_columns_and_keeps_its_end(self):
        """An unsaved file whose name is 50 wide characters (100 columns): the quit dialog lists it
        shortened in the middle to at most 60 columns, its end `.lean` kept, inside the box."""
        name = "漢" * 50 + ".lean"
        a = self.open_many([name, "b.lean"], 160, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 2 items:")
        rows = a.text().splitlines()
        row = next(r for r in rows if "漢" in r and "│" in r)
        label = self.listed_rows(a, 2)[0]
        width = sum(2 if "\u4e00" <= c <= "\u9fff" else 1 for c in label)
        self.assertTrue(label.endswith("漢.lean") and "…" in label and width <= 60,
                        "%r (%d columns)" % (label, width))
        self.assertTrue(row.rstrip().endswith("│"), row)
        a.send_keys("<Esc>")

    def test_joiners_and_the_placeholder_are_drawn_apart(self):
        """Four unsaved files: an emoji pair joined by a zero width joiner (U+200D), the same pair
        with the character `▯` (U+25AF) in its place, a Persian pair with a zero width non-joiner
        (U+200C), and that pair with `▯`. The terminal draws a joiner as `▯`, so the quit dialog
        writes each joiner as its code and lists four different rows."""
        names = ["\U0001F468\u200d\U0001F469.lean", "\U0001F468\u25af\U0001F469.lean",
                 "\u0645\u200c\u062e.lean", "\u0645\u25af\u062e.lean"]
        a = self.open_many(names, 120, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 4 items:")
        listed = self.listed_rows(a, 4)
        self.assertEqual(len(set(listed)), 4, listed)
        self.assertTrue(any("⟨U+200D⟩" in x for x in listed), listed)
        self.assertTrue(any("⟨U+200C⟩" in x for x in listed), listed)
        self.assertEqual(sum("\u25af" in x for x in listed), 2, listed)
        a.send_keys("<Esc>")

    def test_a_combined_name_is_shortened_by_its_columns(self):
        """An unsaved file whose name is 70 letters each with a combining accent: the terminal's
        cells would drop each accent, so the quit dialog writes it as its code (`e⟨U+0301⟩`) and
        shortens the name to 60 columns, never inside a code."""
        name = "e\u0301" * 70 + ".lean"
        a = self.open_many([name, "b.lean"], 160, 30)
        a.send_keys("<C-q>")
        a.wait_for(r"Unsaved changes in these 2 items:")
        label = self.listed_rows(a, 2)[0]
        self.assertTrue("…" in label and label.endswith("e⟨U+0301⟩.lean") and len(label) <= 60
                        and label.count("⟨") == label.count("⟩"),
                        "%r (%d cells)" % (label, len(label)))
        a.send_keys("<Esc>")

    def test_too_narrow_for_the_buttons_offers_cancel_alone(self):
        """Two unsaved files in a 30 × 24 terminal: the box cannot hold Save All, Discard and
        Cancel, so the dialog says it is too small and offers Cancel alone; Tab and Enter cancel,
        the files keep their changes."""
        a = self.open_many(["a.lean", "b.lean"], 30, 24)
        a.send_keys("<C-q>")
        a.wait_for(r"Too small")
        self.assertIn("[Cancel]", a.text())
        self.assertNotIn("[Discard]", a.text())
        a.send_keys("<Tab><Enter>")
        a.wait_for_not(r"Too small")
        self.assertTrue(a.proc.isalive())
        with open(os.path.join(self.proj, "a.lean")) as f:
            self.assertEqual(f.read(), "def a := 1\n")

    def test_two_quit_keys_in_one_write_lose_nothing(self):
        """Ctrl-Q twice in one write (a double press, a key repeat) with copies off: the dialog
        stays open and the app keeps running; Esc then leaves every item unsaved and unchanged."""
        a = self.start(recovery="off")
        self.five_items(a)
        a.send_keys("<Esc>")
        time.sleep(0.2)
        a.send_keys("<C-q><C-q>")
        a.wait_for(r"Unsaved changes in these 6 items:")
        time.sleep(1.0)
        a.pump()
        self.assertTrue(a.proc.isalive(), "the second Ctrl-Q answered the quit dialog")
        self.assertIn("Unsaved changes in these 6 items:", a.text())
        a.send_keys("<Esc>")
        a.wait_for_not(r"Unsaved changes in these")
        self.assertTrue(a.proc.isalive())
        self.assertEqual(self.disk(), "def a := 1\n")
        a.wait_for(r"a\.lean\*")

    def test_two_quit_keys_with_copies_kept_then_restart(self):
        """Copies on and `askToSaveOnQuit = on`: Ctrl-Q twice in one write leaves the dialog open
        (five items: a.lean and the four new files; the input has its copy); Esc, then the app is
        killed, and the next start on the same home brings back every one of them and the input."""
        a = self.start(ask=True)
        self.five_items(a)
        a.wait_until(lambda x: len(self.copies()) >= 6, "the six copies", 15)
        a.send_keys("<Esc>")
        time.sleep(0.2)
        a.send_keys("<C-q><C-q>")
        a.wait_for(r"Unsaved changes in these 5 items:")
        time.sleep(1.0)
        self.assertTrue(a.proc.isalive(), "the second Ctrl-Q answered the quit dialog")
        a.send_keys("<Esc>")
        a.wait_for_not(r"Unsaved changes in these")
        a.signal(signal.SIGKILL)
        a.wait_until(lambda x: not x.proc.isalive(), "the app ended", 10)
        self.assertEqual(self.disk(), "def a := 1\n")
        b, mark = self.restart()
        self.assertTrue(mark, "a.lean's unsaved change came back")
        b.wait_for(r"λ> " + INPUT_RE)
        b.send_keys("<Esc>")
        for i in range(4):
            b.send_keys("<C-PgDn>")
            b.wait_for(r"text \d")
        self.assertEqual(sorted(set(t for k, t in self.copies() if k == "untitled")),
                         ["text %d\n" % i for i in range(4)])

if __name__ == "__main__":
    unittest.main(verbosity=2)
