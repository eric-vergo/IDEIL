# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of the colour query: IDEiL asks the terminal for its colours at start-up.

A fake terminal (the harness's App with a reader that watches IDEiL's output for the query) answers
the query the way a terminal does, or never, or late, or in pieces:

* a terminal that answers: the theme designer on dark16 measures the pairs on the terminal's own
  colours and says "measured against your terminal's colours";
* a terminal that does not answer: the figures stay "not measurable", and start-up is not delayed
  beyond the time limit (measured against a launch with the query switched off);
* answers never arrive as typed text: in the editor, in the Go to Line box, in the find widget and
  in the terminal panel, whole, split into reads with read timeouts between, late (after the
  time limit), and while the user types;
* a quit before the answers arrived leaves nothing for the shell to read and nothing echoed;
* nothing is sent when the output is not a terminal.

    python3 -m unittest discover -s tests/pty -p test_colour_query.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import shutil
import statistics
import sys
import tempfile
import threading
import time
import unittest

import pexpect

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App, BIN, load_bound  # noqa: E402

# The end of IDEiL's query (the last palette entry, then the device attributes request).
QUERY_END = b"\x1b]4;15;?\x1b\\\x1b[c"
QUERY_START = b"\x1b]10;?\x1b\\"
# The query window (`Ideil.Term.ColorQuery.limitMs`), in seconds.
LIMIT = 0.5


def answers(term=b"\x1b\\"):
    """A terminal's answers: foreground, background, the 16 entries, then the attributes."""
    out = b"\x1b]10;rgb:d0d0/d0d0/d0d0" + term + b"\x1b]11;rgb:1010/1818/2020" + term
    for n in range(16):
        h = b"%04x" % (0x1111 * n)
        out += b"\x1b]4;%d;rgb:%s/%s/%s" % (n, h, h, h) + term
    return out + b"\x1b[?62;22c"


# Bytes of an answer that must never be seen as text.
LEAKS = ("rgb", "d0d0", "1010/", ";?", "62;22")


class FakeTerm(App):
    """The harness's App whose terminal answers the colour query: `answer` is "now", "never" or a
    delay in seconds; `pieces` cuts the answer into that many reads with `gap` seconds between."""

    def __init__(self, path, cols=80, rows=24, env=None, answer="now", pieces=1, gap=0.08,
                 binary=BIN):
        """Start the app under the fake terminal (the reader thread starts in `App.__init__`)."""
        self.answer, self.pieces, self.gap = answer, pieces, gap
        self.raw = bytearray()
        self.query_at = None
        self.spawned = time.time()
        self.answered = threading.Event()
        super().__init__(path, cols, rows, env=env, binary=binary)

    def _read_loop(self):
        """The harness's reader, which also keeps the raw output and answers the query."""
        while True:
            try:
                data = self.proc.read_nonblocking(65536, timeout=0.05)
            except pexpect.TIMEOUT:
                continue
            except (pexpect.EOF, OSError, ValueError):
                return
            if data:
                with self._lock:
                    self.raw += data
                    self.stream.feed(data)
                    seen = self.query_at is None and QUERY_END in self.raw
                if seen:
                    self.query_at = time.time()
                    if self.answer != "never":
                        threading.Thread(target=self._answer, daemon=True).start()

    def _answer(self):
        """Answer after the configured delay, in the configured pieces."""
        if self.answer != "now":
            time.sleep(float(self.answer))
        self.send_answer(answers(), self.pieces, self.gap)
        self.answered.set()

    def send_answer(self, data, pieces=1, gap=0.08, cuts=None):
        """Write `data` to IDEiL as the terminal would: in `pieces` reads (or at the byte offsets
        `cuts`), `gap` seconds apart (longer than the decoder's 50 ms read timeout)."""
        if cuts is None:
            step = max(1, len(data) // max(1, pieces))
            cuts = list(range(step, len(data), step))[: pieces - 1]
        last = 0
        for c in list(cuts) + [len(data)]:
            try:
                self.proc.send(data[last:c])
            except OSError:
                return
            last = c
            time.sleep(gap)

    def raw_bytes(self):
        """Everything IDEiL wrote so far."""
        with self._lock:
            return bytes(self.raw)


def assert_no_leak(tc, app, where):
    """No byte of an answer on the screen."""
    t = app.text()
    for s in LEAKS:
        tc.assertNotIn(s, t, "%s: answer text %r on the screen:\n%s" % (where, s, t))


class TermColorsTest(unittest.TestCase):
    def setUp(self):
        """A temporary directory with a small Lean file."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-colour-query-")
        self.path = os.path.join(self.tmp, "a.lean")
        with open(self.path, "w") as f:
            f.write("def foo := 1\ndef bar := foo\ntheorem t : True := trivial\n")
        self.apps = []

    def tearDown(self):
        """Close every app and remove the temporary directory."""
        for a in self.apps:
            a.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self, env=None, cols=100, rows=30, **kw):
        """A fake-terminal app on the file; waits for the title bar."""
        a = FakeTerm(self.path, cols, rows, env=dict({"IDEIL_ENGINE": "off"}, **(env or {})), **kw)
        self.apps.append(a)
        a.wait_start(r"IDEiL  ")
        return a

    # -- measured / not measurable ---------------------------------------
    def designer(self, answer):
        """The theme designer on dark16 (the 16-colour terminal default) at 140 x 40."""
        a = self.start(cols=140, rows=40, answer=answer)
        if answer != "never":
            self.assertTrue(a.answered.wait(10), "the fake terminal saw no query")
            time.sleep(0.3)
        a.send_keys("<F1>Color Theme Editor<Enter>")
        a.wait_for(r"\[Undo\] \[Redo\] \[Cancel\] \[Save\]", timeout=20)
        # the header once the scenes are measured (at 140 columns the seeds and overrides counts
        # give way first, so that the terminal note fits whole)
        a.wait_for(r"Mode Dark\|Light +(Contrast ◂ \w+ ▸ +)?(\d+ seeds · \d+ overrides · )?\d+ ✗",
                   timeout=60)
        return a

    def test_answering_terminal_measures_dark16(self):
        """A terminal that answers: the pairs on its own colours are measured, and marked."""
        a = self.designer("now")
        t = a.wait_for(r"measured against your terminal's colours", timeout=30)
        self.assertRegex(t, r"Dark \(16 colours\)")
        assert_no_leak(self, a, "designer")

    def test_silent_terminal_not_measurable(self):
        """A terminal that does not answer: no figure is marked as measured on its colours."""
        a = self.designer("never")
        time.sleep(1.0)
        self.assertNotIn("measured against your terminal's colours", a.text())
        # the query was sent once, after raw mode, and nothing else depends on it
        self.assertEqual(a.raw_bytes().count(QUERY_START), 1)

    def first_screen(self, env, answer):
        """Seconds from spawn to the first screen."""
        a = self.start(env=env, answer=answer)
        dt = time.time() - a.spawned
        a.send_keys("<C-q>")
        a.wait_exit(10)
        return dt

    def test_startup_not_delayed(self):
        """Start-up with a silent terminal takes no longer than with the query off, within the
        time limit (medians of three launches each)."""
        off, silent, now = [], [], []
        for _ in range(3):
            off.append(self.first_screen({"IDEIL_TERM_COLORS": "off"}, "never"))
            silent.append(self.first_screen({}, "never"))
            now.append(self.first_screen({}, "now"))
        mo, ms, mn = statistics.median(off), statistics.median(silent), statistics.median(now)
        sys.stderr.write("\nTH16 first screen (s): off %.3f, silent %.3f, answering %.3f; load %s\n"
                         % (mo, ms, mn, " ".join("%.1f" % x for x in os.getloadavg())))
        load_bound(self, ms - mo < LIMIT, "silent %s vs off %s" % (silent, off))

    # -- never typed text ---------------------------------------------------
    def inject_everywhere(self, a, cuts_list, data):
        """Answers `data` written to IDEiL in the editor, the Go to Line box, the find widget and
        the terminal panel, cut at each of `cuts_list`, with typing before and after."""
        cuts = iter(cuts_list * 4)
        # the editor: typed text around an answer
        a.send_keys("ab")
        a.wait_for(r"abdef foo")
        a.send_answer(data, cuts=next(cuts))
        a.send_keys("cd")
        a.wait_for(r"abcddef foo")
        assert_no_leak(self, a, "editor")
        # the Go to Line box: the line number alone reaches it
        a.send_keys("<C-g>")
        a.wait_for(r"Go to line")
        a.send_answer(data, cuts=next(cuts))
        a.send_keys("3")
        assert_no_leak(self, a, "Go to Line")
        a.send_keys("<Enter>")
        a.wait_for(r"Ln 3, Col 1")
        # the find widget: the query alone
        a.send_keys("<C-f>")
        a.wait_for(r"Find:")
        a.send_answer(data, cuts=next(cuts))
        a.send_keys("foo")
        a.wait_for(r"Find: +foo .*/2")
        assert_no_leak(self, a, "find")
        a.send_keys("<Esc>")
        a.wait_for_not(r"Find:")
        # the terminal panel: the shell gets the typed command alone
        a.send_keys("\x1b`")
        a.wait_for(r"\[Terminal\]")
        a.wait_until(lambda x: any(r.rstrip() == "$" for r in x.text().split("\n")), "prompt")
        a.send_answer(data, cuts=next(cuts))
        a.send_keys("echo hi<Enter>")
        a.wait_until(lambda x: any(r.rstrip() == "$ echo hi" for r in x.text().split("\n")),
                     "the echo command alone")
        assert_no_leak(self, a, "terminal panel")
        # and the whole answer at last, the attributes answer included
        a.send_answer(answers())
        a.send_keys("echo ok<Enter>")
        a.wait_until(lambda x: any(r.rstrip() == "$ echo ok" for r in x.text().split("\n")),
                     "the second echo command alone")
        assert_no_leak(self, a, "terminal panel, whole answer")

    def shell_env(self):
        """An isolated zsh for the terminal panel (as scenario 61)."""
        with open(os.path.join(self.tmp, ".zshrc"), "w") as f:
            f.write("PS1='$ '\nsetopt no_prompt_sp\nPROMPT_EOL_MARK=\n")
        return {"IDEIL_SHELL": "/bin/zsh", "IDEIL_SHELL_ARGS": "", "ZDOTDIR": self.tmp}

    def test_never_typed_silent_then_late(self):
        """A terminal that does not answer in time: late answers, whole and in pieces split
        anywhere (right after ESC ], inside the digits, between ESC and \\), never typed. The
        colour answers come first; the attributes answer, which a terminal sends last, at the end.
        """
        a = self.start(env=self.shell_env(), answer="never")
        time.sleep(LIMIT + 0.2)  # past the window
        cut_sets = [[], [2], [4, 13, 30], [len(b"\x1b]10;rgb:d0d0/d0d0/d0d0\x1b"), 27, 52]]
        self.inject_everywhere(a, cut_sets, answers()[: -len(b"\x1b[?62;22c")])

    def test_never_typed_after_answer(self):
        """A terminal that answered in time: more answers later, in pieces, never typed."""
        a = self.start(env=self.shell_env(), answer="now", pieces=5)
        self.assertTrue(a.answered.wait(10))
        cut_sets = [[3], [7, 9], [5, 20, 44], [len(b"\x1b]10;rgb:d0d0/d0d0/d0d0\x1b")]]
        self.inject_everywhere(a, cut_sets, answers())

    def test_answer_split_while_starting(self):
        """An answer in pieces 80 ms apart (longer than the read timeout) right at start-up."""
        a = self.start(answer="now", pieces=12, gap=0.08)
        self.assertTrue(a.answered.wait(10))
        a.send_keys("xy")
        a.wait_for(r"xydef foo")
        assert_no_leak(self, a, "start")

    # -- exit -----------------------------------------------------------------
    def test_nothing_left_after_exit(self):
        """A quit while the answers are on their way: IDEiL reads them before cooked mode, so the
        next program finds nothing to read and nothing is echoed."""
        reader = (
            "import os,select,termios,time\n"
            "a=termios.tcgetattr(0);b=list(a);b[3]&=~(termios.ICANON|termios.ECHO)\n"
            "termios.tcsetattr(0,termios.TCSANOW,b);got=b'';end=time.time()+1.0\n"
            "while time.time()<end:\n"
            "  r,_,_=select.select([0],[],[],0.05)\n"
            "  if r: got+=os.read(0,4096)\n"
            "termios.tcsetattr(0,termios.TCSANOW,a);print('LEFT['+got.hex()+']')\n")
        rpath = os.path.join(self.tmp, "reader.py")
        with open(rpath, "w") as f:
            f.write(reader)
        cmd = "'%s' '%s'; echo EXITED; python3 -I '%s'" % (BIN, self.path, rpath)
        a = FakeTerm(["-c", cmd], 100, 30, env={"IDEIL_ENGINE": "off"}, answer="0.3",
                     binary="/bin/sh")
        self.apps.append(a)
        a.wait_until(lambda x: x.query_at is not None, "the query", timeout=30)
        a.send_keys("<C-q>")
        t = a.wait_for(r"LEFT\[[0-9a-f]*\]", timeout=20)
        self.assertIn("LEFT[]", t, "bytes left for the shell:\n%s" % t)
        self.assertTrue(a.answered.is_set(), "the fake terminal had not answered yet")
        assert_no_leak(self, a, "after exit")

    def test_nothing_sent_when_output_is_not_a_terminal(self):
        """With the output redirected to a file nothing is asked."""
        out = os.path.join(self.tmp, "out.bin")
        cmd = "'%s' '%s' > '%s'; echo EXITED" % (BIN, self.path, out)
        a = FakeTerm(["-c", cmd], 100, 30, env={"IDEIL_ENGINE": "off"}, answer="never",
                     binary="/bin/sh")
        self.apps.append(a)
        deadline = time.time() + 30
        while time.time() < deadline and (not os.path.exists(out) or os.path.getsize(out) == 0):
            time.sleep(0.05)
        time.sleep(1.0)
        a.send_keys("<C-q>")
        a.wait_for(r"EXITED", timeout=20)
        with open(out, "rb") as f:
            written = f.read()
        self.assertGreater(len(written), 0)
        self.assertNotIn(QUERY_START, written)
        self.assertNotIn(QUERY_START, a.raw_bytes())


if __name__ == "__main__":
    unittest.main()
