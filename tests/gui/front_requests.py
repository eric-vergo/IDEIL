# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The front-request guard of a hidden GUI run: did the process ask the window server to be in front?

    python3 -I tests/gui/front_requests.py check --start "YYYY-MM-DD HH:MM:SS" --pid PID
    python3 -I tests/gui/front_requests.py scan --pid PID FILE
    python3 -I tests/gui/front_requests.py selftest

A background instance (IDEIL_GUI_BACKGROUND=1, c/ideil_gui_bg.m) must never ask to be the frontmost
app: not even a request that the window server refuses. `check` reads the system log from `--start` to
now (`/usr/bin/log show`, compact style) and fails when a line of the window server about a front request
(`SetFrontProcess…`, `… the right to be in front`, `Making … the front process`) belongs to the process:
it names the window-server connection or the process serial number of `--pid` (from the log's own
`Process creation: <asn> (<name>) connectionID: <conn> pid: <pid>` line) or says `pid = <pid>`. A run
whose creation line is not in the log is no evidence and fails too (the log did not cover the run).
`scan` does the same on a saved log. Exit status: 0 when no such line (and the creation line was seen),
1 otherwise (each line printed), 2 on a bad argument or when the log cannot be read. `selftest` scans
planted log text: a refused request, a granted one and a `pid = ` refusal of the process each fail, the
same lines of another process pass, a log without the creation line fails.

Python, not Lean: it reads the system log of a finished test run from its shell runner.
"""

import re
import subprocess
import sys

FRONT = re.compile(r"SetFrontProcess|right to be in front|the front process")
CREATION = re.compile(r"Process creation: (0x[0-9a-fA-F]+-0x[0-9a-fA-F]+) \(([^)]*)\) connectionID: "
                      r"([0-9A-Fa-f]+) pid: (\d+)")


def front_lines(lines, pid):
    """The front-request lines of the window server that belong to `pid`, and whether its creation line
    was seen: (found lines, seen)."""
    conns, asns, seen, found = set(), set(), False, []
    for line in lines:
        m = CREATION.search(line)
        if m and m.group(4) == str(pid):
            seen = True
            asns.add(m.group(1).lower())
            conns.add(m.group(3).lower())
            continue
        if not FRONT.search(line):
            continue
        low = line.lower()
        prefix = re.search(r"\]\s+(?:\[[^\]]*\]\s+)?([0-9a-f]+)\[", low)
        mine = (prefix is not None and prefix.group(1) in conns) or any(a in low for a in asns)
        if mine or re.search(r"pid = %d\b" % pid, line):
            found.append(line.rstrip("\n"))
    return found, seen


def report(found, seen, pid):
    """Print the verdict of a scan; returns the exit status."""
    if not seen:
        print("front-requests: FAIL (the system log has no creation line of pid %d: no evidence)" % pid)
        return 1
    for line in found:
        print("front-requests: %s" % line)
    if found:
        print("front-requests: FAIL (pid %d asked to be in front %d time(s))" % (pid, len(found)))
        return 1
    print("front-requests: ok (pid %d made no front request)" % pid)
    return 0


def check(start, pid):
    """Read the system log from `start` and scan it for `pid`; returns the exit status."""
    try:
        p = subprocess.run(["/usr/bin/log", "show", "--style", "compact", "--start", start, "--predicate",
                            'eventMessage CONTAINS "Process creation" OR eventMessage CONTAINS "SetFrontProcess"'
                            ' OR eventMessage CONTAINS "right to be in front"'
                            ' OR eventMessage CONTAINS "the front process"'],
                           capture_output=True, text=True, errors="replace", timeout=300, check=False)
    except (OSError, subprocess.TimeoutExpired) as e:
        print("front-requests: cannot read the system log: %s" % e)
        return 2
    if p.returncode != 0:
        print("front-requests: cannot read the system log (log show exit %d): %s" % (p.returncode,
                                                                                    p.stderr.strip()[:300]))
        return 2
    found, seen = front_lines(p.stdout.splitlines(), pid)
    return report(found, seen, pid)


def selftest():
    """Planted log text through `front_lines`; returns 0 when every case holds."""
    ws = "2026-01-01 10:00:00.000 E  WindowServer[429:177c] [com.apple.SkyLight:processes] "
    made = ("2026-01-01 10:00:00.000 Df WindowServer[429:177c] [com.apple.SkyLight.processes:Lifecycle] "
            "13792b[CreateApplication]: Process creation: 0x0-0x20b70b5 (ideil-native-test) "
            "connectionID: 13792B pid: 58549 in session 0x101")
    denied = ws + ("13792b[SetFrontProcessWithInfo]: CPS: Denying ideil-native-test the right to be in "
                   "front because it is not in the list of permittedFrontASNs")
    granted = ws.replace(" E ", " Df") + ("13792b[SetFrontProcessWithInfo]: [DataSource] Making <private> "
                                         "0x0-0x20b70b5 the front process in session 0x186b9")
    by_pid = ws + ("2e081b[SetFrontProcessWithInfo]: CPS: The requested process (pid = 58549) presents 0 "
                   "windows, is not a UI element and is frontable. Denying the request.")
    other = ws + ("2e081b[SetFrontProcessWithInfo]: CPS: The requested process (pid = 585490) presents 0 "
                  "windows, is not a UI element and is frontable. Denying the request.")
    other2 = ws + "2e081b[SetFrontProcessWithInfo]: CPS: Denying other-app the right to be in front"
    cases = [("a refused request", [made, denied], 1), ("a granted request", [made, granted], 1),
             ("a refusal by pid", [made, by_pid], 1), ("another process's requests", [made, other, other2], 0),
             ("no request", [made], 0), ("no creation line", [denied.replace("13792b", "aaaaaa")], None)]
    bad = 0
    for name, lines, want in cases:
        found, seen = front_lines(lines, 58549)
        got = None if not seen else len(found)
        if got != want:
            print("front-requests selftest: FAIL %s: %r found, want %r" % (name, got, want))
            bad += 1
    print("front-requests selftest: %s" % ("PASS" if not bad else "FAIL"))
    return 1 if bad else 0


def main(argv):
    """Dispatch the subcommands; returns the exit status."""
    if argv[:1] == ["selftest"]:
        return selftest()
    args = dict(zip(argv[1::2], argv[2::2]))
    if not argv or "--pid" not in args or not args["--pid"].isdigit():
        print(__doc__)
        return 2
    pid = int(args["--pid"])
    if argv[0] == "check" and "--start" in args:
        return check(args["--start"], pid)
    if argv[0] == "scan" and len(argv) == 4:
        with open(argv[3], encoding="utf-8", errors="replace") as f:
            found, seen = front_lines(f.read().splitlines(), pid)
        return report(found, seen, pid)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
