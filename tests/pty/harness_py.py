"""PTY harness for IDEIL: drives the real binary through pexpect and keeps a
pyte terminal model of everything it prints."""

import os
import re
import time

import pexpect
import pyte

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BIN = os.path.join(ROOT, ".lake", "build", "bin", "ideil")
SHOTS = os.path.join(ROOT, "tests", "pty", "shots")

KEYS = {
    "<Enter>": "\r",
    "<Tab>": "\t",
    "<BS>": "\x7f",
    "<Del>": "\x1b[3~",
    "<Up>": "\x1b[A",
    "<Down>": "\x1b[B",
    "<Right>": "\x1b[C",
    "<Left>": "\x1b[D",
    "<Home>": "\x1b[H",
    "<End>": "\x1b[F",
    "<C-Home>": "\x1b[1;5H",
    "<C-End>": "\x1b[1;5F",
    "<PgUp>": "\x1b[5~",
    "<PgDn>": "\x1b[6~",
    "<F1>": "\x1bOP",
    "<Esc>": "\x1b",
}
for _c in "abcdefghijklmnopqrstuvwxyz":
    KEYS["<C-%s>" % _c] = chr(ord(_c) - 96)

_TOKEN = re.compile(r"<[A-Za-z0-9-]+>")


class App:
    def __init__(self, path, cols=80, rows=24, env=None, binary=BIN):
        self.cols, self.rows = cols, rows
        e = dict(os.environ)
        e.update({"TERM": "xterm-256color", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8"})
        if env:
            e.update(env)
        self.screen = pyte.Screen(cols, rows)
        self.stream = pyte.ByteStream(self.screen)
        self.proc = pexpect.spawn(binary, [path], env=e, dimensions=(rows, cols), cwd=ROOT)
        self.exitstatus = None

    # -- output ---------------------------------------------------------
    def pump(self):
        """Feed all currently available output into the terminal model."""
        while True:
            try:
                data = self.proc.read_nonblocking(65536, timeout=0)
            except (pexpect.TIMEOUT, pexpect.EOF):
                return
            if not data:
                return
            self.stream.feed(data)

    def text(self):
        self.pump()
        return "\n".join(self.screen.display)

    def row(self, i):
        self.pump()
        return self.screen.display[i]

    def cell(self, r, c):
        self.pump()
        return self.screen.buffer[r][c]

    def wait_for(self, regex, timeout=10):
        pat = re.compile(regex)
        deadline = time.time() + timeout
        while True:
            t = self.text()
            if pat.search(t):
                return t
            if time.time() > deadline:
                self.dump("timeout")
                raise AssertionError("timed out waiting for %r; screen:\n%s" % (regex, t))
            time.sleep(0.025)

    def wait_until(self, pred, what="condition", timeout=10):
        deadline = time.time() + timeout
        while True:
            self.pump()
            if pred(self):
                return
            if time.time() > deadline:
                self.dump("timeout")
                raise AssertionError("timed out waiting for %s; screen:\n%s" % (what, self.text()))
            time.sleep(0.025)

    def wait_for_not(self, regex, timeout=10):
        pat = re.compile(regex)
        deadline = time.time() + timeout
        while True:
            t = self.text()
            if not pat.search(t):
                return t
            if time.time() > deadline:
                self.dump("timeout")
                raise AssertionError("timed out waiting for %r to vanish; screen:\n%s" % (regex, t))
            time.sleep(0.025)

    # -- input ----------------------------------------------------------
    def send_keys(self, s):
        """Send text with named keys like <Enter>, <C-s>, <Up>, <Esc>, <PgDn>, <F1>.
        A bare <Esc> is followed by a pause so the app sees it as a lone Esc."""
        pos = 0
        buf = ""
        for m in _TOKEN.finditer(s):
            name = m.group(0)
            if name not in KEYS:
                continue
            buf += s[pos:m.start()]
            pos = m.end()
            if name == "<Esc>":
                if buf:
                    self.proc.send(buf.encode("utf-8"))
                    buf = ""
                self.proc.send(KEYS[name].encode())
                time.sleep(0.3)
            else:
                buf += KEYS[name]
        buf += s[pos:]
        if buf:
            self.proc.send(buf.encode("utf-8"))

    def resize(self, cols, rows):
        self.cols, self.rows = cols, rows
        self.pump()
        self.screen.resize(rows, cols)
        self.proc.setwinsize(rows, cols)

    # -- checks ---------------------------------------------------------
    @staticmethod
    def assert_file(path, expected):
        with open(path, "rb") as f:
            got = f.read()
        if isinstance(expected, str):
            expected = expected.encode("utf-8")
        if got != expected:
            raise AssertionError("file %s: expected %r, got %r" % (path, expected, got))

    def dump(self, name):
        os.makedirs(SHOTS, exist_ok=True)
        with open(os.path.join(SHOTS, name + ".txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(self.screen.display) + "\n")

    def wait_exit(self, timeout=10):
        deadline = time.time() + timeout
        while self.proc.isalive():
            self.pump()
            if time.time() > deadline:
                raise AssertionError("app did not exit")
            time.sleep(0.025)
        self.pump()
        self.proc.close()
        self.exitstatus = self.proc.exitstatus
        return self.exitstatus

    def close(self):
        if self.proc.isalive():
            self.proc.terminate(force=True)
        try:
            self.proc.close(force=True)
        except Exception:
            pass
