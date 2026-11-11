#!/usr/bin/env python3
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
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

    crashpad_off.py CMD ARGS...   reset, set IDEIL_CRASHPAD_OFF=1, exec CMD (always execs)
    crashpad_off.py --status      print `crashpad-handler: none` or `crashpad-handler: inherited`
    import crashpad_off; crashpad_off.detach()   the same reset for the calling Python process
"""
import os
import platform
import sys

EXC_MASK_CRASH, EXC_MASK_RESOURCE, EXC_MASK_GUARD = 1 << 10, 1 << 11, 1 << 12
MASK = EXC_MASK_CRASH | EXC_MASK_RESOURCE | EXC_MASK_GUARD
EXCEPTION_DEFAULT = 1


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
