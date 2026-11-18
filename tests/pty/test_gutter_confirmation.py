# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""A mark beside a declaration is drawn only for an engine that confirmed this visit of its tab.

The gutter's positive marks (the tick, the ring of a replay, the dash of a proof Lean's elaborator
finished) say what the engine of the tab in front found. These tests read the tab row and the
gutter beside a declaration together, every few milliseconds, with the real supervised engine, and
fail on any reading where the gutter shows a positive mark while the tab in front shows no mark of
a finished check (it says checking, not confirmed, or restricted):

* **Lake's lookup held after a change of the settings.** A stand-in `lake` holds `lake
  setup-file` back (for a few seconds, or until released) after the lakefile changed; another
  tab is shown meanwhile. Its dash from its last visit must not stand beside its declaration while
  the tab says it is being checked.
* **A stopped worker and an import rebuilt.** The tab in front's worker is stopped (it says `?`),
  its import is rebuilt outside so that its theorem is false, and the import's own tab is reloaded
  from the disk: no dash comes back beside the theorem on the way.
* **Stop Trusting.** The tab in front shows the double tick; Stop Trusting: from the press to the
  restricted mark no reading has a mark beside the declaration.

Python because the tests drive the app from outside as a black box through a pseudo-terminal
(harness_py.py) and run the toolchain's `lake` beside it; Lean has no pty test stack here.
"""

import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

TOOLCHAIN = "leanprover/lean4:v4.35.0\n"
TOOLCHAIN_DIR = "leanprover--lean4---v4.35.0"
# the marks of a tab in front whose engine stated a finished check of its text that the editor
# confirmed (with or without a second check): only then may a positive mark stand in the gutter
FINISHED = ("✓✓", "–", "K+", "K⟳", "K-", "K✗")
# the positive marks of the gutter: the tick (double, or single where the column is narrow), the
# ring of a replay, the dash
POSITIVE = ("✓✓", "✓", "○", "–")


def reading(app, needle):
    """One locked read of the screen: [(tab name, its mark, whether it is the tab in front)] from
    the tab row (the first of the top three rows that names a Lean file: a banner may stand above
    it) and the gutter cells on the first row below it that shows `needle`."""
    tabs, row = [], 0
    with app._lock:
        disp = list(app.screen.display)
        for row in range(3):
            top = app.screen.buffer[row]
            for m in re.finditer(r"([A-Za-z0-9_]+\.lean)(\*?)((?: [^ ]+)?)(?=  |\s*$)", disp[row]):
                tabs.append((m.group(1), m.group(3).strip(), bool(top[m.start(1)].bold)))
            if tabs:
                break
    cells = ""
    for line in disp[row + 1:]:
        if needle in line:
            cells = line[:line.index(needle)].split("│")[-1].strip()
            break
    return tabs, cells


def front_mark(tabs):
    """The mark of the tab in front (its name is bold), or None."""
    shown = [mk for _, mk, bold in tabs if bold]
    return shown[0] if len(shown) == 1 else None


def unconfirmed_marks(app, needle, secs, until=None):
    """Reads the screen every 4 ms for `secs` seconds (or until `until(tabs, cells)` holds); returns
    (the readings where a positive mark stands beside `needle` while the tab in front shows no
    finished check, every distinct reading with its time)."""
    bad, seen, t0 = [], [], time.time()
    while time.time() - t0 < secs:
        tabs, cells = reading(app, needle)
        t = round(time.time() - t0, 3)
        fm = front_mark(tabs)
        if any(cells.startswith(p) for p in POSITIVE) and fm not in FINISHED:
            bad.append((t, fm, cells))
        if not seen or seen[-1][1:] != (tabs, cells):
            seen.append((t, tabs, cells))
        if until is not None and until(tabs, cells):
            break
        time.sleep(0.004)
    return bad, seen


class GutterConfirmationTest(unittest.TestCase):
    """No mark beside a declaration without an engine that confirmed the tab's present visit."""

    def setUp(self):
        """A scratch folder under `/tmp`; no app yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-gutter-", dir="/tmp"))
        self.proj = os.path.join(self.tmp, "proj")
        os.makedirs(self.proj)
        self.app = None
        self.stopped = []
        self.real = os.environ["IDEIL_SUITE_TOOLCHAIN_DIR"]
        self.lake = os.path.join(self.real, "bin", "lake")
        self.hold = os.path.join(self.tmp, "hold-lookup")

    def tearDown(self):
        """Let stopped workers go on, close the app, remove the folder."""
        for pid in self.stopped:
            try:
                os.kill(pid, signal.SIGCONT)
            except OSError:
                pass
        if os.path.exists(self.hold):
            os.remove(self.hold)
        if self.app is not None:
            self.app.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write(self, rel, text):
        """`text` into `rel` of the project; its path."""
        path = os.path.join(self.proj, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        return path

    def build(self, *args):
        """The toolchain's `lake build` in the project; its return code."""
        return subprocess.run([self.lake, "build"] + list(args), cwd=self.proj,
                              capture_output=True, text=True, timeout=600).returncode

    def held_lookup_elan(self, delay):
        """An elan folder whose toolchain is the suite's, except that its `lake` holds `lake
        setup-file` back while the file `self.hold` exists: `delay` seconds, or (None) until the
        file is removed. Every other `lake` command runs at once. The folder's path."""
        eh = os.path.join(self.tmp, "elan")
        td = os.path.join(eh, "toolchains", TOOLCHAIN_DIR)
        os.makedirs(os.path.join(td, "bin"))
        for e in os.listdir(self.real):
            if e != "bin":
                os.symlink(os.path.join(self.real, e), os.path.join(td, e))
        for e in os.listdir(os.path.join(self.real, "bin")):
            if e != "lake":
                os.symlink(os.path.join(self.real, "bin", e), os.path.join(td, "bin", e))
        if delay is None:
            wait = 'n=0; while [ -e "%s" ] && [ $n -lt 1500 ]; do sleep 0.2; n=$((n+1)); done' % self.hold
        else:
            wait = '[ -e "%s" ] && sleep %s' % (self.hold, delay)
        lk = os.path.join(td, "bin", "lake")
        with open(lk, "w") as f:
            f.write('#!/bin/sh\ncase "$*" in *setup-file*) %s;; esac\nexec "%s" "$@"\n'
                    % (wait, self.lake))
        os.chmod(lk, 0o755)
        return eh

    def start(self, files, env=None):
        """The app on `files` with the supervised engine and the status bar hidden."""
        e = {"IDEIL_ENGINE": "supervised", "IDEIL_STATUS_BAR": "off"}
        e.update(env or {})
        self.app = App(files, cols=170, rows=30, env=e)
        return self.app

    def checked(self, name, timeout=180):
        """Waits until tab `name` is in front with the double tick."""
        self.app.wait_until(lambda x: any(n == name and mk == "✓✓" and b
                                          for n, mk, b in reading(x, "theorem")[0]),
                            "%s in front with the double tick" % name, timeout=timeout)

    def lookup_held_after_a_settings_change(self, delay):
        """`B.lean` (imports `A`) and `A.lean` both checked, A in front; the lakefile changed while
        Lake's lookup is held (`delay`); B shown: no reading until B's tab shows a finished check
        has a mark beside B's theorem without one on the tab."""
        self.write("lean-toolchain", TOOLCHAIN)
        lf = ('name = "p"\ndefaultTargets = ["A"]\n[[lean_lib]]\nname = "A"\n[[lean_lib]]\n'
              'name = "B"\nleanOptions = {autoImplicit = true}\n')
        self.write("lakefile.toml", lf)
        a = self.write("A.lean", "def n : Nat := 1\ntheorem ta : n = 1 := rfl\n")
        b = self.write("B.lean", "import A\n\ntheorem tb (_h : x = x) : True := trivial\n")
        self.assertEqual(self.build(), 0)
        app = self.start([b, a], env={"ELAN_HOME": self.held_lookup_elan(delay)})
        self.checked("B.lean")
        app.send_keys("<C-PgDn>")
        self.checked("A.lean")
        with open(self.hold, "w"):
            pass
        with open(os.path.join(self.proj, "lakefile.toml"), "a") as f:
            f.write("\n# changed\n")
        bad, _ = unconfirmed_marks(app, "theorem ta", 4.0)
        self.assertFalse(bad, "a mark beside A's theorem while its lookup is held: %r" % bad)
        app.send_keys("<C-PgUp>")
        bad, seen = unconfirmed_marks(app, "theorem tb", 8.0 if delay is None else delay + 6.0,
                                      until=lambda tabs, _: front_mark(tabs) == "✓✓")
        sys.stderr.write("B shown, lookup held: %r\n" % [(t, front_mark(tb), c) for t, tb, c in seen][:12])
        self.assertFalse(bad, "a mark beside B's theorem without a finished check on its tab: "
                         "%r\n%r" % (bad[:5], seen[:12]))
        os.remove(self.hold)
        bad, seen = unconfirmed_marks(app, "theorem tb", 30.0,
                                      until=lambda tabs, cells: front_mark(tabs) == "✓✓"
                                      and cells.startswith("✓"))
        self.assertFalse(bad, "a mark beside B's theorem without a finished check on its tab: "
                         "%r\n%r" % (bad[:5], seen[:12]))
        self.assertEqual(front_mark(seen[-1][1]), "✓✓", repr(seen[-6:]))

    def test_lookup_held_until_released_after_a_settings_change(self):
        """Lake's lookup does not answer until it is released."""
        self.lookup_held_after_a_settings_change(None)

    def test_slow_lookup_after_a_settings_change(self):
        """Lake's lookup answers after five seconds."""
        self.lookup_held_after_a_settings_change(5)

    def test_stopped_worker_and_an_import_rebuilt(self):
        """`B.lean` in front, checked; its worker stopped (the tab says `?`); `A`, which B imports
        and which is open in the hidden tab, rewritten and rebuilt so that B's theorem is false:
        no reading in the next six seconds has a mark beside B's theorem; continued, the tab shows
        the error."""
        self.write("lean-toolchain", TOOLCHAIN)
        self.write("lakefile.toml", 'name = "p"\ndefaultTargets = ["A", "B"]\n[[lean_lib]]\n'
                   'name = "A"\n[[lean_lib]]\nname = "B"\n')
        a = self.write("A.lean", "def n : Nat := 1\n")
        b = self.write("B.lean", "import A\n\ntheorem tb : n = 1 := rfl\n")
        self.assertEqual(self.build(), 0)
        app = self.start([a, b])
        app.wait_until(lambda x: front_mark(reading(x, "def n")[0]) in ("✓✓", "–"),
                       "A checked", timeout=180)
        before = app.engine_workers()
        app.send_keys("<C-PgDn>")
        self.checked("B.lean")
        pid = [p for p in app.engine_workers() if p not in before][0]
        os.kill(pid, signal.SIGSTOP)
        self.stopped.append(pid)
        app.wait_until(lambda x: front_mark(reading(x, "theorem tb")[0]) == "?",
                       "B to say that its engine does not answer", timeout=30)
        self.write("A.lean", "def n : Nat := 2\n")
        self.assertEqual(self.build("A"), 0)
        bad, seen = unconfirmed_marks(app, "theorem tb", 6.0)
        self.assertFalse(bad, "a mark beside B's theorem over a stopped worker: %r\n%r"
                         % (bad[:5], seen[:12]))
        os.kill(pid, signal.SIGCONT)
        self.stopped.remove(pid)
        bad, seen = unconfirmed_marks(app, "theorem tb", 40.0,
                                      until=lambda tabs, _: re.match(r"⊗\d", front_mark(tabs) or ""))
        self.assertFalse(bad, "a mark beside B's theorem without a finished check: %r" % bad[:5])
        self.assertRegex(front_mark(seen[-1][1]) or "", r"⊗\d", repr(seen[-6:]))

    def test_stop_trusting_the_folder_of_the_tab_in_front(self):
        """`A.lean` in front with the double tick beside its theorem; Stop Trusting: from the
        press until both tabs show the restricted mark no reading has a mark beside A's theorem
        without a finished check on the tab."""
        trust = os.path.join(self.tmp, "trust")
        with open(trust, "w") as f:
            f.write(self.proj + "\n")
        self.write("lean-toolchain", TOOLCHAIN)
        self.write("lakefile.toml", 'name = "p"\ndefaultTargets = ["A"]\n[[lean_lib]]\nname = "A"\n'
                   '[[lean_lib]]\nname = "B"\n')
        a = self.write("A.lean", "def n : Nat := 1\ntheorem ta : n = 1 := rfl\n")
        b = self.write("B.lean", "import A\ntheorem tb : n = 1 := rfl\n")
        self.assertEqual(self.build(), 0)
        app = self.start([b, a], env={"IDEIL_TRUST": trust,
                                      "IDEIL_HOME": os.path.join(self.tmp, "home")})
        self.checked("B.lean")
        app.send_keys("<C-PgDn>")
        self.checked("A.lean")
        app.wait_until(lambda x: reading(x, "theorem ta")[1].startswith("✓"),
                       "the tick beside A's theorem", timeout=60)
        app.send_keys("<F1>")
        time.sleep(0.5)
        app.send_keys("Manage Trust")
        time.sleep(0.5)
        app.send_keys("<Enter>")
        app.wait_for(r"Workspace Trust", timeout=10)
        app.send_keys("<Left>")
        app.send_keys("<Enter>")
        bad, seen = unconfirmed_marks(app, "theorem ta", 10.0)
        self.assertFalse(bad, "a mark beside the theorem after Stop Trusting: %r\n%r"
                         % (bad[:5], seen[:12]))


if __name__ == "__main__":
    unittest.main()
