# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Tests of the scheduling classes IDEiL gives its processes and of the crash ports of its children.

Priorities are read as each thread's base priority through libproc (`ps` shows the current
priority, which the scheduler lowers for a thread that used CPU): the supervised worker's threads
are at user-initiated's priority (37), at utility's (20) once parked with SIGUSR1 and at 37 again
after SIGUSR2. A child spawned from a
process that runs under a terminal's crash reporter does not inherit the reporter: a stand-in
reporter (a Mach port set as this process's task-level EXC_CRASH handler, as VS Code's Crashpad
does for its terminal) records one "dump" for an aborting direct child (the control) and none
for the supervised worker that aborts on the deep-recursion fixture.

    python3 -m unittest discover -s tests/pty -p test_spawn_attrs.py -v

`IDEIL_SPAWN_TEST_BIN_DIR` points the tests at another build's `ideil` / `ideil-engine` (the
parent commit's, to show that they fail there).

Python because the checks read other processes' thread priorities and own a Mach exception port
through ctypes from outside the processes under test; the pty harness supplies the terminal.
"""

import ctypes
import os
import platform
import signal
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
# Base priorities of the classes (xnu): user-initiated, utility.
UIN, UT = 37, 20


class ThreadInfo(ctypes.Structure):
    """`struct proc_threadinfo` of <sys/proc_info.h>."""
    _fields_ = [("user_time", ctypes.c_uint64), ("system_time", ctypes.c_uint64),
                ("cpu_usage", ctypes.c_int32), ("policy", ctypes.c_int32),
                ("run_state", ctypes.c_int32), ("flags", ctypes.c_int32),
                ("sleep_time", ctypes.c_int32), ("curpri", ctypes.c_int32),
                ("priority", ctypes.c_int32), ("maxpriority", ctypes.c_int32),
                ("name", ctypes.c_char * 64)]


def base_priorities(pid):
    """The base priority of every thread of `pid` (one of ours), via `proc_pidinfo`."""
    handles = (ctypes.c_uint64 * 512)()
    n = LIBC.proc_pidinfo(pid, 6, ctypes.c_uint64(0), handles, ctypes.sizeof(handles))  # LISTTHREADS
    out = []
    for h in handles[:max(0, n) // 8]:
        ti = ThreadInfo()
        if LIBC.proc_pidinfo(pid, 5, ctypes.c_uint64(h), ctypes.byref(ti), ctypes.sizeof(ti)) > 0:
            out.append(ti.priority)  # THREADINFO
    return out


def wait_priorities(pid, want, timeout=3.0):
    """Poll until every thread of `pid` has a base priority in the set `want`; the last
    reading."""
    deadline = time.monotonic() + timeout
    while True:
        p = base_priorities(pid)
        if (p and set(p) <= want) or time.monotonic() > deadline:
            return p
        time.sleep(0.05)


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
class SpawnAttrsTest(unittest.TestCase):
    def test_worker_classes_and_park_signals(self):
        """The worker's threads run at user-initiated's priority, at utility's after SIGUSR1 and
        at user-initiated's again after SIGUSR2 (`Ideil.Rt.Qos`)."""
        p = subprocess.Popen([ENGINE, "--serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             stderr=subprocess.DEVNULL)
        try:
            hello = p.stdout.readline().decode()
            self.assertIn('"hello"', hello)
            got = wait_priorities(p.pid, {UIN})
            self.assertTrue(got and set(got) == {UIN}, "active worker: %s" % got)
            p.send_signal(signal.SIGUSR1)
            got = wait_priorities(p.pid, {UT})
            self.assertTrue(got and set(got) == {UT}, "parked worker: %s" % got)
            p.send_signal(signal.SIGUSR2)
            got = wait_priorities(p.pid, {UIN})
            self.assertTrue(got and set(got) == {UIN}, "worker active again: %s" % got)
            self.assertIsNone(p.poll(), "the park signals ended the worker")
        finally:
            p.stdin.close()
            try:
                p.wait(10)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()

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
