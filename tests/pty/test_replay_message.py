# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal test of the build message's kernel-replay clause beside a source that changed since the
build.

A copy of tests/fixtures/replay-states is built with the pinned toolchain's own `lake`; Blueprint:
Open generates its site from the code with the real generator (`vbp`, the one the GUI flow `replay`
uses: generator/'s build, else the Rokicki copy's), through a stand-in that appends a comment to
Demo/Basic.lean before it runs, so the site's record of that module's source differs from what was
compiled. Both checkers accept the export; the terminal's message line must say that the acceptance
is the compiled build's, not the sources' ("not the sources", "changed since that build"), and never
the bare "accepted by both checkers". At 80, 60 and 40 columns the message does not fit its three
rows: the line shows its short form, the qualification first ("sources changed since the build"),
and no acceptance is visible without it; Notifications: Show Recent Messages shows it whole. The tab's
name and the site's pages are not read here (the GUI flow `replay`, state `sourcechanged`, reads
them).

Skipped, naming what is missing, without such a generator or without con-leche and con-ron in the
pinned toolchain.

    python3 -m unittest discover -s tests/pty -p test_replay_message.py -v

Python because it drives the real `ideil` binary through a pseudo-terminal from outside the process
under test; that stack has no Lean equivalent in this repository.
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
from harness_py import App, ROOT  # noqa: E402

FIXTURE = os.path.join(ROOT, "tests", "fixtures", "replay-states")
# the folders of the fixture that other states of the GUI flow use
EXTRA = ("forged", "dependency", "namesake", "mixed", "notheorem", "second", "imported")


def generator():
    """The `vbp` whose code-site runs the two-checker kernel replay, as the GUI flow `replay` picks
    it (IDEIL_BLUEPRINT_GENERATOR, generator/'s build, the Rokicki copy's), or None."""
    for g in (os.environ.get("IDEIL_BLUEPRINT_GENERATOR", ""),
              os.path.join(ROOT, "generator", ".lake", "packages", "VersoBlueprint", ".lake",
                           "build", "bin", "vbp"),
              "/tmp/rok6/.lake/packages/VersoBlueprint/.lake/build/bin/vbp"):
        if g and os.access(g, os.X_OK):
            with open(g, "rb") as fh:
                if b"VERSO_BLUEPRINT_CON_RON" in fh.read():
                    return g
    return None


def flat(text):
    """The screen's text as one line: its rows joined by a space, runs of blanks as one."""
    return re.sub(r"\s+", " ", text)


def qualified(text):
    """Whether every acceptance the text shows has its qualification beside it: no "accep"
    without "sources changed since the build" or "not the sources"."""
    return "accep" not in text or "sources changed since the build" in text or \
        "not the sources" in text


def boxed(text):
    """The text inside a dialog's frame (between the first two `│` of each row that has them),
    as one line."""
    rows = [r.split("│")[1] for r in text.split("\n") if r.count("│") >= 2]
    return flat(" ".join(rows))


def palette(a, name):
    """Run the command `name` from the command palette (F1)."""
    a.send_keys("<F1>")
    a.wait_for(r"IDEiL commands")
    a.send_keys(name)
    a.wait_for(re.escape(name))
    time.sleep(0.15)
    a.send_keys("<Enter>")


class ReplayMessageTest(unittest.TestCase):
    def setUp(self):
        """A built copy of the fixture, the stand-in generator and a browser opener that records."""
        tc = os.environ.get("IDEIL_SUITE_TOOLCHAIN_DIR", "")  # the pinned toolchain (harness_py)
        self.gen = generator()
        if not self.gen:
            self.skipTest("no vbp whose code-site runs a two-checker kernel replay")
        if not all(os.access(os.path.join(tc, "bin", c), os.X_OK) for c in ("con-leche", "con-ron")):
            self.skipTest(f"the toolchain at {tc!r} ships no con-leche or con-ron")
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-replay-msg-"))
        self.proj = os.path.join(self.tmp, "proj")
        shutil.copytree(FIXTURE, self.proj)
        shutil.copy(os.path.join(ROOT, "lean-toolchain"), os.path.join(self.proj, "lean-toolchain"))
        for d in EXTRA:
            shutil.rmtree(os.path.join(self.proj, d), ignore_errors=True)
        env = dict(os.environ, GIT_ALLOW_PROTOCOL="file")
        subprocess.run([os.path.join(tc, "bin", "lake"), "build"], cwd=self.proj, env=env,
                       capture_output=True, text=True, timeout=600)
        olean = os.path.join(self.proj, ".lake", "build", "lib", "lean", "Comparator", "Main",
                             "Solution.olean")
        self.assertTrue(os.path.exists(olean), "the fixture did not build")
        self.edit = os.path.join(self.tmp, "gen-edit.sh")
        with open(self.edit, "w") as fh:
            fh.write('#!/bin/sh\ncase "$1" in code-site) printf "\\n-- edited after the build\\n" '
                     f'>> "{self.proj}/Demo/Basic.lean" ;; esac\nexec "{self.gen}" "$@"\n')
        os.chmod(self.edit, 0o755)
        self.opener = os.path.join(self.tmp, "open.sh")
        with open(self.opener, "w") as fh:
            fh.write(f'#!/bin/sh\nprintf "%s\\n" "$1" >> "{self.tmp}/opened.txt"\n')
        os.chmod(self.opener, 0o755)
        self.trust = os.path.join(self.tmp, "trust")
        with open(self.trust, "w") as fh:
            fh.write(self.proj + "\n")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary folder."""
        for a in getattr(self, "apps", []):
            a.close()
        if getattr(self, "tmp", None):
            shutil.rmtree(self.tmp, ignore_errors=True)

    def test_changed_source_replay_message(self):
        """Blueprint: Open on a project whose source changed after the build: the message line
        says the checkers accepted the compiled build, not the sources, and never the bare form; at
        80, 60 and 40 columns (after Blueprint: Build, whose message stays) its short form, the
        qualification first; the whole message on Notifications: Show Recent Messages."""
        env = {"IDEIL_ENGINE": "off", "IDEIL_TRUST": self.trust, "IDEIL_VIEWER": "off",
               "IDEIL_BLUEPRINT_GENERATOR": self.edit, "IDEIL_OPEN_URL": self.opener,
               "IDEIL_AUTOBP": os.path.join(self.tmp, "autobp")}
        a = App(os.path.join(self.proj, "Demo", "Basic.lean"), 160, 40, env=env)
        self.apps.append(a)
        a.wait_start(r"Ln 1, Col 1")
        a.send_keys("<F1>")
        a.wait_for(r"IDEiL commands")
        a.send_keys("Blueprint: Open")
        a.wait_for(r"Blueprint: Open")
        time.sleep(0.15)
        a.send_keys("<Enter>")
        a.wait_until(lambda x: "kernel replay" in flat(x.text()), "the build message", timeout=600)
        a.wait_until(lambda x: "build it again after an edit" in flat(x.text()),
                     "the build message's last words", timeout=30)
        shown = flat(a.text())
        self.assertIn("both checkers accepted the compiled build (", shown)
        self.assertIn("not the sources: they changed since that build", shown)
        self.assertNotIn("accepted by both checkers", shown)
        # Blueprint: Build generates it again in the background: its message stays on the line
        # (Blueprint: Open's is replaced by the viewer's at once), so it can be read at each width
        a.wait_for(r"opening in the browser", timeout=30)
        palette(a, "Blueprint: Build")
        a.wait_until(lambda x: "build it again after an edit" in flat(x.text()),
                     "the build message after Blueprint: Build", timeout=600)
        # narrower, the message does not fit its three rows: the line shows its short form, which
        # says the qualification first, and never an acceptance without it
        for cols in (80, 60, 40):
            a.resize(cols, 24)
            a.wait_until(lambda x: "sources changed since the build" in flat(x.text()),
                         f"the short form at {cols} columns")
            shown = flat(a.text())
            self.assertTrue(qualified(shown), f"{cols} columns: {shown}")
            self.assertNotIn("accepted by both checkers", shown)
            self.assertNotIn("build it again after an edit", shown)
        # the whole message is one command away
        palette(a, "Show Recent Messages")
        a.wait_until(lambda x: "Recent Messages" in flat(x.text()) and
                     "not the sources: they changed since that build" in boxed(x.text()),
                     "the whole message")
        self.assertTrue(qualified(boxed(a.text())))

if __name__ == "__main__":
    unittest.main()
