# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Run a list of shell jobs on N workers, one log per job, and report them in list order.

    python3 -I scripts/par.py [-j N] [--serial] --logs DIR [--title T] [--first A,B,...] [--print-logs] JOBFILE

JOBFILE: one job per line, `name<TAB>bash command` (blank lines and `#` lines skipped). The jobs start
in file order, except that the jobs named by `--first` start before all others, in that order (the
longest first: the wall time is then close to the longest job's); each runs as `bash -c <command>` in its own process
group with stdin from /dev/null and stdout + stderr to `<DIR>/<name>.log`. `-j` defaults to
IDEIL_TEST_JOBS, else min(8, cores / 3); `--serial` is `-j 1`. A line per finished job goes to stderr
as it happens (`[k/n] name ok 12.3 s`). At the end, in file order: with `--print-logs`, every job's log
(so the merged output is the serial run's output), then one line per job (`<title>: <name> ok|FAIL(rc)
<secs> s <log>`), and `<DIR>/summary.tsv` (name, status, seconds, log). An interrupt (SIGINT/SIGTERM)
kills every running job's process group.

Machine-wide slots (round 6 X3): before it starts a job, par.py takes one of IDEIL_TEST_SLOTS slots (default
cores / 2; 0 = no limit), an exclusive `flock` on /tmp/ideil-test-slots/slot-<k>, held by par.py (not the job)
until the job ends; every runner of every worktree (par.py, tests/pty/run_par.py shards) draws from the same
slots, so three agents' suites share the machine instead of oversubscribing it, and a dead runner's slots are
free at once (the kernel drops its locks). `--no-slot A,B,...`: jobs that only coordinate other runners (whose
own jobs take slots) start without one; `--no-slot '*'`: none takes a slot. Exit status: 0 when every job exited 0, else 1; 2 on a bad
job file.

Python, not Lean: a small process pool for the shell test runners (bash 3.2 on macOS has no `wait -n`).
"""

import argparse
import fcntl
import os
import signal
import subprocess
import sys
import time


def default_jobs():
    """IDEIL_TEST_JOBS, else min(8, cores / 3), at least 1."""
    v = os.environ.get("IDEIL_TEST_JOBS", "")
    if v.isdigit() and int(v) > 0:
        return int(v)
    return max(1, min(8, (os.cpu_count() or 3) // 3))


SLOT_DIR = "/tmp/ideil-test-slots"


def slot_count():
    """IDEIL_TEST_SLOTS (0: no limit), else cores / 2, at least 2."""
    v = os.environ.get("IDEIL_TEST_SLOTS", "")
    if v.isdigit():
        return int(v)
    return max(2, (os.cpu_count() or 4) // 2)


def try_slot():
    """A free machine-wide slot: the fd holding its flock (close it to give the slot back); -1 when slots
    are off; None when every slot is taken."""
    n = slot_count()
    if n == 0:
        return -1
    os.makedirs(SLOT_DIR, exist_ok=True)
    for k in range(n):
        fd = os.open(os.path.join(SLOT_DIR, "slot-%d" % k), os.O_CREAT | os.O_RDWR, 0o666)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return fd
        except OSError:
            os.close(fd)
    return None


def give_slot(fd):
    """Give a slot from try_slot back (closing its fd drops the lock)."""
    if fd is not None and fd >= 0:
        os.close(fd)


def read_jobs(path):
    """The (name, command) pairs of a job file; exits 2 on a malformed line or a duplicate name."""
    jobs, seen = [], set()
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            if "\t" not in line:
                sys.stderr.write("par: %s:%d: want name<TAB>command\n" % (path, n))
                sys.exit(2)
            name, cmd = line.split("\t", 1)
            if name in seen or "/" in name:
                sys.stderr.write("par: %s:%d: bad or duplicate job name %r\n" % (path, n, name))
                sys.exit(2)
            seen.add(name)
            jobs.append((name, cmd))
    return jobs


def main(argv):
    """Run the job file; returns the exit status."""
    ap = argparse.ArgumentParser()
    ap.add_argument("-j", "--jobs", type=int, default=0)
    ap.add_argument("--serial", action="store_true")
    ap.add_argument("--logs", required=True)
    ap.add_argument("--title", default="par")
    ap.add_argument("--print-logs", action="store_true")
    ap.add_argument("--first", default="")
    ap.add_argument("--no-slot", default="")
    ap.add_argument("jobfile")
    a = ap.parse_args(argv)
    jobs = read_jobs(a.jobfile)
    n = 1 if a.serial else (a.jobs or default_jobs())
    os.makedirs(a.logs, exist_ok=True)
    names = [j[0] for j in jobs]
    first = [names.index(x) for x in a.first.split(",") if x in names]
    running, done, queue = {}, {}, first + [i for i in range(len(jobs)) if i not in first]
    t_all = time.time()

    def kill_all(sig, _frame):
        """Signal handler: kill every running job's process group, then exit."""
        for p, _i, _t, _s in running.values():
            try:
                os.killpg(p.pid, signal.SIGTERM)
            except OSError:
                pass
        sys.exit(130 if sig == signal.SIGINT else 143)

    signal.signal(signal.SIGINT, kill_all)
    signal.signal(signal.SIGTERM, kill_all)
    sys.stderr.write("%s: %d jobs on %d worker(s), logs in %s\n" % (a.title, len(jobs), n, a.logs))
    free = set(names) if a.no_slot == "*" else set(x for x in a.no_slot.split(",") if x)
    while queue or running:
        while queue and len(running) < n:
            i = queue[0]
            name, cmd = jobs[i]
            slot = -1 if name in free else try_slot()
            if slot is None:
                break
            queue.pop(0)
            log = os.path.join(a.logs, name + ".log")
            p = subprocess.Popen(["bash", "-c", cmd], stdin=subprocess.DEVNULL,
                                 stdout=open(log, "w"), stderr=subprocess.STDOUT, start_new_session=True)
            running[p.pid] = (p, i, time.time(), slot)
        pid, status = os.waitpid(-1, os.WNOHANG) if running else (0, 0)
        if pid == 0:
            time.sleep(0.2)
            continue
        if pid not in running:
            continue
        p, i, t0, slot = running.pop(pid)
        give_slot(slot)
        rc = os.waitstatus_to_exitcode(status)
        secs = time.time() - t0
        done[i] = (rc, secs)
        sys.stderr.write("[%d/%d] %s %s %.1f s\n" % (len(done), len(jobs), jobs[i][0],
                                                    "ok" if rc == 0 else "FAIL(%d)" % rc, secs))
        sys.stderr.flush()
    out = sys.stdout
    if a.print_logs:
        for i, (name, _cmd) in enumerate(jobs):
            with open(os.path.join(a.logs, name + ".log"), encoding="utf-8", errors="replace") as f:
                text = f.read()
            out.write(text if not text or text.endswith("\n") else text + "\n")
    bad = 0
    with open(os.path.join(a.logs, "summary.tsv"), "w", encoding="utf-8") as tsv:
        for i, (name, _cmd) in enumerate(jobs):
            rc, secs = done[i]
            log = os.path.join(a.logs, name + ".log")
            st = "ok" if rc == 0 else "FAIL(%d)" % rc
            bad += rc != 0
            tsv.write("%s\t%s\t%.1f\t%s\n" % (name, st, secs, log))
            out.write("%s: %-24s %-8s %6.1f s  %s\n" % (a.title, name, st, secs, log))
    out.write("%s: %d jobs, %d failed, %.1f s on %d worker(s)\n" % (a.title, len(jobs), bad, time.time() - t_all, n))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
