# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal tests of settings whose effect is on the raw output stream, not on the screen.

`IDEIL_NO_ALT_SCREEN=1` keeps the main screen (no `ESC [?1049h`), `IDEIL_NO_MOUSE=1` never turns
mouse reporting on (no `ESC [?1000h`, `?1002h` or `?1006h`), and `IDEIL_CHECKER=off` shows `check:
off` in the status bar.

    python3 -m unittest discover -s tests/pty -p test_raw_output_settings.py -v

Python because the tests drive the real `ideil` binary through a pseudo-terminal from outside the
process under test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this
repository.
"""

import os
import sys
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pexpect  # noqa: E402
from harness_py import App, ROOT  # noqa: E402

OK = os.path.join(ROOT, "tests", "fixtures", "ok.lean")
MOUSE_ON = [b"\x1b[?1000h", b"\x1b[?1002h", b"\x1b[?1003h", b"\x1b[?1006h"]


class RawApp(App):
    """The harness app that also keeps every byte the app wrote."""

    def _read_loop(self):
        """Reader-thread body: append everything the app writes to `self.raw` and feed it to the
        pyte stream until EOF.
        """
        while True:
            try:
                data = self.proc.read_nonblocking(65536, timeout=0.05)
            except pexpect.TIMEOUT:
                continue
            except (pexpect.EOF, OSError, ValueError):
                return
            if data:
                with self._lock:
                    if not hasattr(self, "raw"):
                        self.raw = b""
                    self.raw += data
                    self.stream.feed(data)

    def bytes(self):
        """Every byte the app has written so far (empty if none)."""
        with self._lock:
            return getattr(self, "raw", b"")


def started(env):
    """Start a RawApp on ok.lean with the engine off plus the environment `env`, wait for the editor
    and let it settle.
    """
    a = RawApp(OK, 100, 30, env=dict({"IDEIL_ENGINE": "off"}, **env))
    a.wait_for(r"Ln 1, Col 1", timeout=20)
    time.sleep(0.3)
    return a


class RawOutputTest(unittest.TestCase):
    def test_alt_screen_default_and_off(self):
        """The default enters the alternate screen; IDEIL_NO_ALT_SCREEN=1 does not."""
        a = started({})
        try:
            self.assertIn(b"\x1b[?1049h", a.bytes(), "the default enters the alternate screen")
        finally:
            a.close()
        b = started({"IDEIL_NO_ALT_SCREEN": "1"})
        try:
            self.assertNotIn(b"\x1b[?1049h", b.bytes(), "IDEIL_NO_ALT_SCREEN=1 must keep the main screen")
        finally:
            b.close()

    def test_mouse_default_and_off(self):
        """The default turns mouse reporting on; IDEIL_NO_MOUSE=1 does not."""
        a = started({})
        try:
            self.assertTrue(any(m in a.bytes() for m in MOUSE_ON), "the default turns mouse reporting on")
        finally:
            a.close()
        b = started({"IDEIL_NO_MOUSE": "1"})
        try:
            raw = b.bytes()
            self.assertFalse(any(m in raw for m in MOUSE_ON), "IDEIL_NO_MOUSE=1 must not turn mouse reporting on")
        finally:
            b.close()


class RawOutputCheckerTest(unittest.TestCase):
    def test_checker_off_in_status(self):
        """IDEIL_CHECKER=off shows `check: off` in the status bar."""
        a = App(OK, 120, 30, env={"IDEIL_ENGINE": "embedded", "IDEIL_CHECKER": "off"})
        try:
            a.wait_for(r"embedded idle", timeout=60)
            a.wait_for(r"check: off", timeout=30)
        finally:
            a.close()


if __name__ == "__main__":
    unittest.main()
