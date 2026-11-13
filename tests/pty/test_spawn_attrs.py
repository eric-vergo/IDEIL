# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Tests of the crash ports of IDEiL's children.

A child spawned from a process that runs under a terminal's crash reporter does not inherit the
reporter: a stand-in reporter (a Mach port set as this process's task-level EXC_CRASH handler, as
VS Code's Crashpad does for its terminal) records one "dump" for an aborting direct child (the
control) and none for the supervised worker that aborts on the deep-recursion fixture.

    python3 -m unittest discover -s tests/pty -p test_spawn_attrs.py -v

`IDEIL_SPAWN_TEST_BIN_DIR` points the test at another build's `ideil-engine` (the parent commit's,
to show that it fails there). The scheduling classes are checked by `LeanTests/SpawnClass.lean`.

Python because the check owns a Mach exception port through ctypes from outside the processes
under test, as `scripts/crashpad_off.py` does for the suites.
"""

import ctypes
import os
import platform
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import ROOT  # noqa: E402

BIN_DIR = os.environ.get("IDEIL_SPAWN_TEST_BIN_DIR") or os.path.join(ROOT, ".lake", "build", "bin")
ENGINE = os.path.join(BIN_DIR, "ideil-engine")
DEEP = os.path.join(ROOT, "tests", "fixtures", "faults", "deep_recursion.lean")
DARWIN = sys.platform == "darwin"
LIBC = ctypes.CDLL("/usr/lib/libSystem.B.dylib") if DARWIN else None


class CrashCatcher:
    """A stand-in crash reporter: a receive port set as this task's EXC_CRASH handler, inherited
    by every child started while it is installed, and a thread that writes one file into `folder`
    per crash message (then destroys it, which lets the crashed process finish exiting)."""

    def __init__(self, folder):
        """Allocate the port, install it as the handler and start the receiving thread."""
        self.folder, self.count, self.stop = folder, 0, False
        self.task = ctypes.c_uint.in_dll(LIBC, "mach_task_self_").value
        name = ctypes.c_uint(0)
        assert LIBC.mach_port_allocate(self.task, 1, ctypes.byref(name)) == 0  # RIGHT_RECEIVE
        self.port = name.value
        assert LIBC.mach_port_insert_right(self.task, self.port, self.port, 20) == 0  # MAKE_SEND
        self._set(self.port)
        self.thread = threading.Thread(target=self._loop, daemon=True)
        self.thread.start()

    def _set(self, port):
        """This task's EXC_CRASH handler: `port` (0: none), default behaviour, no thread state."""
        flavor = 5 if platform.machine() == "arm64" else 13  # THREAD_STATE_NONE
        kr = LIBC.task_set_exception_ports(self.task, ctypes.c_uint(1 << 10), ctypes.c_uint(port),
                                           ctypes.c_int(1), ctypes.c_int(flavor))
        assert kr == 0, kr

    def _loop(self):
        """Receive with a 100 ms timeout until stopped; each message is one crash."""
        buf = ctypes.create_string_buffer(16384)
        while not self.stop:
            kr = LIBC.mach_msg(buf, 0x2 | 0x100, 0, len(buf), self.port, 100, 0)  # RCV | TIMEOUT
            if kr == 0:
                self.count += 1
                with open(os.path.join(self.folder, "dump-%d" % self.count), "w") as f:
                    f.write("crash message\n")
                LIBC.mach_msg_destroy(buf)

    def close(self):
        """Uninstall (no handler, as `crashpad_off.detach` left it), stop the thread, free the
        port."""
        self._set(0)
        self.stop = True
        self.thread.join(2)
        LIBC.mach_port_mod_refs(self.task, self.port, 1, -1)  # the receive right
        LIBC.mach_port_deallocate(self.task, self.port)  # the send right


@unittest.skipUnless(DARWIN, "macOS scheduling classes and Mach exception ports")
class CrashPortsTest(unittest.TestCase):
    def test_aborting_worker_leaves_no_dump(self):
        """Under a terminal's crash reporter (here a stand-in), the supervised worker that aborts on
        the deep-recursion fixture writes no dump into the reporter's folder; an aborting direct
        child of this process does (the control)."""
        folder = tempfile.mkdtemp(prefix="ideil-crash-")
        c = CrashCatcher(folder)
        try:
            subprocess.run([sys.executable, "-I", "-c", "import os; os.abort()"],
                           stderr=subprocess.DEVNULL, timeout=60)
            deadline = time.monotonic() + 5
            while c.count < 1 and time.monotonic() < deadline:
                time.sleep(0.05)
            self.assertEqual(c.count, 1, "the stand-in reporter saw no crash of the control")
            r = subprocess.run([ENGINE, "--engine", "supervised", "--timeout", "60000", "--diags",
                                DEEP], capture_output=True, text=True, timeout=120)
            self.assertIn("worker exited: stack overflow", r.stderr, r.stderr[-400:])
            time.sleep(1)
            self.assertEqual(sorted(os.listdir(folder)), ["dump-1"],
                             "dumps from IDEiL's children: %s" % os.listdir(folder))
        finally:
            c.close()


if __name__ == "__main__":
    unittest.main()
