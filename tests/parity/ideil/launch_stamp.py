#!/usr/bin/env -S python3 -I
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Launch stamp for metric M4 (scripts/parity.sh): run as GUI_DRIVE_BIN, it prints `parity-launch t=<ns>` on
stderr (CLOCK_MONOTONIC_RAW, the frame trace's clock) and replaces itself with the app named by $PARITY_EXEC
(same process, same arguments), so the stamp is the app's exec and the trace's first swap ends the launch. The stale-binary guard checks the
app ($PARITY_EXEC, through GUI_DRIVE_GUARD_BIN), not this wrapper.
Python, not Lean: a test shim that must exist before the app runs; it reads no input and ships nowhere.
"""
import os
import sys
import time


def main():
    """Stamp, then exec the real app."""
    real = os.environ["PARITY_EXEC"]
    sys.stderr.write("parity-launch t=%d\n" % time.clock_gettime_ns(time.CLOCK_MONOTONIC_RAW))
    sys.stderr.flush()
    os.execv(real, [real] + sys.argv[1:])


if __name__ == "__main__":
    main()
