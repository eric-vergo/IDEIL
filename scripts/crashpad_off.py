#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Detach this process (and so everything it starts) from an inherited crash handler, then exec.

Test tooling only; never shipped in the app. Python because it uses ctypes to call the Mach task
exception-port APIs before exec, which needs no build and no Lean binding.

A shell inside a VS Code terminal inherits the Mach task exception ports that VS Code's Crashpad
handler set for EXC_CRASH / EXC_RESOURCE / EXC_GUARD: they survive fork and exec, so every
descendant that aborts or faults gets a full memory dump (1-2 GiB for a `lean` with a deep stack) in
~/Library/Application Support/Code/Crashpad. Setting those three exception types back to
MACH_PORT_NULL on our own task makes crashes fall through to the host handler (ReportCrash writes
its small .ips report, as for any program started from Finder or launchd); children inherit it. Run
by the shell test scripts around the test commands, and imported by tests/pty/harness_py.py.

A test child that crashes on purpose need not leave even that report: `QuietCrashes` is a crash
handler of the test's own that answers each crash of the children started while it is installed as
handled, so the system's reporter writes no report (and shows no "quit unexpectedly" dialog for an
app such as Python). Children that IDEiL starts itself are not covered: IDEiL resets their ports
under any inherited handler (`c/ideil_spawn.c`), so their crashes still reach the system's reporter.

    crashpad_off.py CMD ARGS...   reset, set IDEIL_CRASHPAD_OFF=1, exec CMD (always execs)
    crashpad_off.py --status      print `crashpad-handler: none` or `crashpad-handler: inherited`
    import crashpad_off; crashpad_off.detach()   the same reset for the calling Python process
    crashpad_off.QuietCrashes()   a handler that answers its children's crashes (see the class)
"""
import os
import platform
import sys
import threading

EXC_MASK_CRASH, EXC_MASK_RESOURCE, EXC_MASK_GUARD = 1 << 10, 1 << 11, 1 << 12
MASK = EXC_MASK_CRASH | EXC_MASK_RESOURCE | EXC_MASK_GUARD
EXCEPTION_DEFAULT = 1
MACH_SEND_MSG, MACH_RCV_MSG, MACH_RCV_TIMEOUT = 0x1, 0x2, 0x100
MACH_MSG_TYPE_MOVE_SEND_ONCE, MACH_MSG_TYPE_MAKE_SEND, MACH_PORT_RIGHT_RECEIVE = 18, 20, 1


def _libc_task():
    """libSystem and our task port (`mach_task_self()` is the `mach_task_self_` global)."""
    import ctypes
    libc = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    return ctypes, libc, ctypes.c_uint.in_dll(libc, "mach_task_self_").value


def detach():
    """Set the crash exception ports of this task to MACH_PORT_NULL. True on success; a no-op
    (True) off macOS; False (with a warning on stderr) if the call fails."""
    os.environ["IDEIL_CRASHPAD_OFF"] = "1"
    if sys.platform != "darwin":
        return True
    try:
        ctypes, libc, task = _libc_task()
        flavor = 5 if platform.machine() == "arm64" else 13  # THREAD_STATE_NONE (arm / x86)
        kr = libc.task_set_exception_ports(task, ctypes.c_uint(MASK), ctypes.c_uint(0),
                                           ctypes.c_int(EXCEPTION_DEFAULT), ctypes.c_int(flavor))
        if kr == 0:
            return True
        sys.stderr.write("crashpad_off: task_set_exception_ports failed (kern_return %d)\n" % kr)
    except Exception as e:  # never stop the suite over this; the guard still counts dumps
        sys.stderr.write("crashpad_off: %s\n" % e)
    return False


class QuietCrashes:
    """A crash handler of this process's own for the children it starts (macOS; inert elsewhere).

    A receive port that `install` sets as this task's EXC_CRASH handler: every child started until
    `uninstall` inherits it, keeps it after `uninstall`, and sends it one message when it crashes. A
    thread answers each message with success (the reply of `exception_raise`), so the kernel asks no
    further handler: the system's crash reporter writes no report and shows no dialog. `count` is
    the number of crashes answered; `on_crash` (if given) is called once per crash, on the thread.
    Only the crash is answered, not the signal: the child's own signal handlers have run by then.
    A child that resets its children's ports (IDEiL does, under any inherited handler) passes the
    handler on to none of them."""

    def __init__(self, on_crash=None):
        """Allocate the port and start the answering thread (nothing is installed yet)."""
        self.count, self.on_crash, self.stop = 0, on_crash, False
        self.thread = None
        if sys.platform != "darwin":
            return
        self.ctypes, self.libc, self.task = _libc_task()
        name = self.ctypes.c_uint(0)
        assert self.libc.mach_port_allocate(self.task, MACH_PORT_RIGHT_RECEIVE,
                                            self.ctypes.byref(name)) == 0
        self.port = name.value
        assert self.libc.mach_port_insert_right(self.task, self.port, self.port,
                                                MACH_MSG_TYPE_MAKE_SEND) == 0
        self.thread = threading.Thread(target=self._loop, daemon=True)
        self.thread.start()

    def _set(self, port):
        """This task's crash handler: `port` (0: none, as `detach` leaves it), default behaviour."""
        flavor = 5 if platform.machine() == "arm64" else 13  # THREAD_STATE_NONE
        kr = self.libc.task_set_exception_ports(self.task, self.ctypes.c_uint(EXC_MASK_CRASH),
                                                self.ctypes.c_uint(port),
                                                self.ctypes.c_int(EXCEPTION_DEFAULT),
                                                self.ctypes.c_int(flavor))
        assert kr == 0, kr

    def install(self):
        """Children started from now on inherit the handler."""
        if self.thread is not None:
            self._set(self.port)

    def uninstall(self):
        """Children started from now on do not; those started before keep it."""
        if self.thread is not None:
            self._set(0)

    def _loop(self):
        """Receive with a 100 ms timeout until stopped; answer each crash message with success,
        then free the rights it carried (the crashed thread and task)."""
        c = self.ctypes
        buf = c.create_string_buffer(16384)
        while not self.stop:
            if self.libc.mach_msg(buf, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, len(buf), self.port,
                                  100, 0) != 0:
                continue
            # the header: bits, size, remote (the reply port), local, voucher, id
            hdr = (c.c_uint32 * 6).from_buffer(buf)
            # the reply: a header to the reply port, the NDR record (little-endian integers), success
            rep = (c.c_uint32 * 9)(MACH_MSG_TYPE_MOVE_SEND_ONCE, 36, hdr[2], 0, 0, hdr[5] + 100,
                                   0, 1, 0)
            self.libc.mach_msg(rep, MACH_SEND_MSG, 36, 0, 0, 0, 0)
            hdr[2] = 0  # the reply consumed that right
            self.libc.mach_msg_destroy(buf)
            self.count += 1
            if self.on_crash is not None:
                self.on_crash(self.count)

    def close(self):
        """Uninstall, stop the thread and free the port (children still holding it then crash to
        the system's reporter)."""
        if self.thread is None:
            return
        self.uninstall()
        self.stop = True
        self.thread.join(2)
        self.libc.mach_port_mod_refs(self.task, self.port, MACH_PORT_RIGHT_RECEIVE, -1)
        self.libc.mach_port_deallocate(self.task, self.port)  # the send right
        self.thread = None


def inherited():
    """True if an EXC_CRASH handler port is set on this task (a Crashpad-style handler)."""
    if sys.platform != "darwin":
        return False
    ctypes, libc, task = _libc_task()
    n = ctypes.c_uint(32)
    masks, ports = (ctypes.c_uint * 32)(), (ctypes.c_uint * 32)()
    beh, fl = (ctypes.c_int * 32)(), (ctypes.c_int * 32)()
    kr = libc.task_get_exception_ports(task, ctypes.c_uint(EXC_MASK_CRASH), masks, ctypes.byref(n),
                                       ports, beh, fl)
    return kr == 0 and any(ports[i] != 0 for i in range(n.value))


if __name__ == "__main__":
    if sys.argv[1:] == ["--status"]:
        print("crashpad-handler: " + ("inherited" if inherited() else "none"))
        sys.exit(0)
    if len(sys.argv) < 2:
        sys.stderr.write("usage: crashpad_off.py CMD ARGS... | --status\n")
        sys.exit(2)
    detach()
    os.execvp(sys.argv[1], sys.argv[1:])
