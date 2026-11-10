"""WP5-T1b: user-facing terminal settings whose effect is on the raw output stream, not on the screen
(docs/status/WP5-T1b.md): `IDEIL_NO_ALT_SCREEN=1` keeps the main screen (no `ESC [?1049h`),
`IDEIL_NO_MOUSE=1` never turns mouse reporting on (no `ESC [?1000h` / `?1002h` / `?1006h`); and
`IDEIL_CHECKER=off` shows `check: off` in the status bar.

    python3 -m unittest discover -s tests/pty -p test_t1b.py -v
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
        with self._lock:
            return getattr(self, "raw", b"")


def started(env):
    a = RawApp(OK, 100, 30, env=dict({"IDEIL_ENGINE": "off"}, **env))
    a.wait_for(r"Ln 1, Col 1", timeout=20)
    time.sleep(0.3)
    return a


class T1bRawOutputTest(unittest.TestCase):
    def test_alt_screen_default_and_off(self):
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


class T1bCheckerTest(unittest.TestCase):
    def test_checker_off_in_status(self):
        a = App(OK, 120, 30, env={"IDEIL_ENGINE": "embedded", "IDEIL_CHECKER": "off"})
        try:
            a.wait_for(r"embedded ✓", timeout=60)
            a.wait_for(r"check: off", timeout=30)
        finally:
            a.close()


if __name__ == "__main__":
    unittest.main()
