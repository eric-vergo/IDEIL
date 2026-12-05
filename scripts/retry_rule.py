# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The retry rule of the test runners: which failed checks may run again and turn green.

    python3 -I scripts/retry_rule.py verdict RUNNER ok|fail CHECK...
    python3 -I scripts/retry_rule.py rerun --runner R --jobs JOBFILE --logs DIR [--only GLOB,...]
        [--checks REGEX] [--keep PATTERN]... [--env K=V]... [--prefix CMD] [--list FILE] [--fail-codes N,...]
    python3 -I scripts/retry_rule.py timing-bound RUNNER CHECK
    python3 -I scripts/retry_rule.py selftest

A runner (qa.sh, accept.sh, gui-smoke.sh, gui-regress.sh, tests/engine/run.sh, tests/pty/run_par.py) runs a
check that failed beside other work once more alone. The verdict of that second run:

- the second run failed: FAIL;
- it passed and every check that failed the first time is timing-bound (a row of scripts/timing-bound.txt
  `<runner> <check glob> <reason>`: the check asserts a duration, a rate or a CPU budget, so a busy machine can
  fail it without a defect): RETRIED, a pass that the runner names and counts in its summary;
- it passed and some check that failed the first time is not on the list: FLAKY. FLAKY is not a pass: the
  stage and the run end non-green, and the first run's log is kept as `<name>.first.log` and named.

A check that failed without a name (no FAIL line) is the job itself (its name), which is timing-bound only
when the list names it. A job whose first run did not end with the runner's "checks failed" status (`--fail-codes`,
default 1: a crash or a signal, a timeout's 124, a missing program's 127, any other code) is never RETRIED,
whatever FAIL lines it printed: the job itself is then among its failed checks, and a pass of the second run is
FLAKY.

`rerun` works on the job file and `<DIR>/summary.tsv` of a scripts/par.py run: for each job whose status is
not `ok` (and whose name matches a glob of `--only`, when given) it keeps each of its logs (`--keep` patterns
with `{name}`; default `<DIR>/{name}.log`) as a copy with `.first` before the last `.log`, runs the job again
alone through par.py (`-j 1`, no slot; `--env` settings and `--prefix` put before its command), puts the new
par.py log at `<DIR>/<name>.log`, writes the verdict into summary.tsv (`RETRIED`, `FLAKY` or `FAIL(<rc>)`) and
prints one line per job (`<runner>: RETRIED: <name> (…)`, `<runner>: FLAKY: <name> (…)`,
`<runner>: FAIL: <name> (…)`). The names of the checks that failed come from the kept logs' lines that match
`--checks` (group 1), prefixed `<job>:`; none matched: the job's name. Exit status 0 when no job ended FLAKY or FAIL, 1 otherwise, 2 on a bad
argument. `verdict` prints the word and exits 0 for RETRIED, 1 otherwise. `selftest` runs planted jobs
through par.py and `rerun` (a check that fails once then passes, unmarked and marked; one that always
fails) and checks that every runner above goes through this file.

Python, not Lean: it runs around scripts/par.py and the shell runners before anything is built.
"""

import fnmatch
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIST = os.path.join(HERE, "timing-bound.txt")
# the runners that retry a failed check; each must go through this rule (the self-test reads them)
RUNNERS = ["scripts/qa.sh", "scripts/accept.sh", "scripts/gui-smoke.sh", "scripts/gui-regress.sh",
           "tests/engine/run.sh", "tests/pty/run_par.py"]


def read_list(path=None):
    """The rows of the timing-bound list (`path`, else IDEIL_TIMING_BOUND_LIST, else scripts/timing-bound.txt) as
    (runner, glob, reason); `#` lines and blank lines skipped."""
    path = path or os.environ.get("IDEIL_TIMING_BOUND_LIST") or LIST
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            parts = s.split(None, 2)
            if len(parts) < 3:
                raise ValueError("timing-bound list: a row needs runner, check and reason: %r" % s)
            rows.append((parts[0], parts[1], parts[2]))
    return rows


def reason_for(runner, check, rows):
    """The reason of the first row that marks `check` of `runner` timing-bound, or None."""
    for r, g, why in rows:
        if r == runner and fnmatch.fnmatchcase(check, g):
            return why
    return None


def verdict(runner, retry_ok, checks, rows, abnormal=False):
    """FAIL when the retry failed; RETRIED when it passed, the first run ended normally (not `abnormal`) and
    every check is timing-bound; else FLAKY."""
    if not retry_ok:
        return "FAIL"
    if not abnormal and checks and all(reason_for(runner, c, rows) for c in checks):
        return "RETRIED"
    return "FLAKY"


def abnormal_end(status, codes):
    """Whether a par.py status (`FAIL(<rc>)`) is not the runner's "checks failed" status: an exit code
    outside `codes`, a signal (a negative code, or 128 + the signal from a shell), anything unreadable."""
    m = re.match(r"^FAIL\((-?\d+)\)$", status or "")
    return not m or int(m.group(1)) not in codes


def read_jobs(path):
    """The (name, command) pairs of a scripts/par.py job file, in order."""
    jobs = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip() or line.startswith("#") or "\t" not in line:
                continue
            name, cmd = line.split("\t", 1)
            jobs.append((name, cmd))
    return jobs


def read_summary(path):
    """The rows of a par.py summary.tsv as lists of cells, in order."""
    with open(path, encoding="utf-8") as f:
        return [l.rstrip("\n").split("\t") for l in f if l.strip()]


def first_copy(path):
    """The name of a log's kept first copy: `.first` before the last `.log` (else at the end)."""
    return path[:-4] + ".first.log" if path.endswith(".log") else path + ".first"


def failed_checks(name, logs, pattern):
    """The checks the logs name as failed (`pattern`'s group 1, `<name>:` before each), else [name]."""
    found = []
    if pattern:
        rx = re.compile(pattern)
        for log in logs:
            try:
                with open(log, encoding="utf-8", errors="replace") as f:
                    for line in f:
                        m = rx.search(line.rstrip("\n"))
                        if m and m.group(1).strip():
                            c = "%s:%s" % (name, m.group(1).strip())
                            if c not in found:
                                found.append(c)
            except OSError:
                pass
    return found or [name]


def rerun(runner, jobfile, logs, pattern, env, prefix, list_path, only=(), keep=(), codes=(1,)):
    """Run every job of `logs`/summary.tsv that did not pass (and matches `only`) once more alone; write and
    print the verdicts; returns 1 when one ended FLAKY or FAIL, else 0."""
    rows = read_list(list_path)
    jobs = dict(read_jobs(jobfile))
    summ_path = os.path.join(logs, "summary.tsv")
    summary = read_summary(summ_path)
    bad = 0
    for row in summary:
        name, st = row[0], row[1]
        if st == "ok" or name not in jobs or (only and not any(fnmatch.fnmatchcase(name, g) for g in only)):
            continue
        log = os.path.join(logs, name + ".log")
        kept = []
        for k in (keep or [os.path.join(logs, "{name}.log")]):
            src = k.replace("{name}", name)
            if os.path.exists(src):
                shutil.copyfile(src, first_copy(src))
                kept.append(first_copy(src))
        first = kept[0] if kept else first_copy(log)
        checks = failed_checks(name, kept, pattern)
        odd = abnormal_end(st, codes)
        if odd and name not in checks:
            checks.append(name)
        rdir = os.path.join(logs, "retry")
        os.makedirs(rdir, exist_ok=True)
        rjobs = os.path.join(rdir, name + ".tsv")
        cmd = jobs[name]
        if env:
            cmd = "export %s; %s" % (" ".join(shlex.quote(e) for e in env), cmd)
        if prefix:
            cmd = "%s bash -c %s" % (prefix, shlex.quote(cmd))
        with open(rjobs, "w", encoding="utf-8") as f:
            f.write("%s\t%s\n" % (name, cmd))
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "par.py"), "-j", "1", "--no-slot", "*",
                        "--logs", rdir, "--title", runner + "-retry", rjobs],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        rst = "FAIL(2)"
        try:
            for r in read_summary(os.path.join(rdir, "summary.tsv")):
                if r[0] == name:
                    rst = r[1]
                    if len(r) > 2:
                        row[2] = r[2]
        except OSError:
            pass
        if os.path.exists(os.path.join(rdir, name + ".log")):
            shutil.copyfile(os.path.join(rdir, name + ".log"), log)
        v = verdict(runner, rst == "ok", checks, rows, odd)
        names = "; ".join(c[len(name) + 1:] if c.startswith(name + ":") else c for c in checks)[:200]
        firsts = ", ".join(kept) or first
        if v == "RETRIED":
            row[1] = "RETRIED"
            why = reason_for(runner, checks[0], rows)
            print("%s: RETRIED: %s (timing-bound: %s; first run failed: %s; first log %s)"
                  % (runner, name, why, names, firsts))
        elif v == "FLAKY":
            row[1] = "FLAKY"
            bad += 1
            why = ("its first run ended %s, not with the checks-failed status: never a time bound" % st
                   if odd else "not timing-bound")
            print("%s: FLAKY: %s (failed, then passed alone; %s; first run failed: %s; first log %s)"
                  % (runner, name, why, names, firsts))
        else:
            row[1] = rst if rst.startswith("FAIL") else "FAIL(1)"
            bad += 1
            print("%s: FAIL: %s (failed twice; first run failed: %s; first log %s; log %s)"
                  % (runner, name, names, firsts, log))
    with open(summ_path, "w", encoding="utf-8") as f:
        for row in summary:
            f.write("\t".join(row) + "\n")
    sys.stdout.flush()
    return 1 if bad else 0


def selftest():
    """Planted jobs through par.py and `rerun`, and every runner reading this rule; 0 when all hold."""
    d = tempfile.mkdtemp(prefix="ideil-retry-rule.")
    bad = []
    try:
        lst = os.path.join(d, "list.txt")
        with open(lst, "w", encoding="utf-8") as f:
            f.write("# planted\nplant marked:slow* reason: the planted check of the job is marked\n"
                    "plant timed reason: the job, which names no check, is marked\n"
                    "plant segv:slow* reason: marked, but its first run is killed by a signal\n"
                    "plant timeout:slow* reason: marked, but its first run times out\n"
                    "plant exit2:slow* reason: marked, but its first run ends with status 2\n"
                    "plant segv reason: the job itself is marked too: still never retried after a crash\n")
        jobs = os.path.join(d, "jobs.tsv")
        once = "if [ -e %s/$N.ran ]; then echo pass; else touch %s/$N.ran; echo 'FAIL: slow step'; exit 1; fi"
        with open(jobs, "w", encoding="utf-8") as f:
            for n in ("unmarked", "marked"):
                f.write("%s\tN=%s; %s\n" % (n, n, once % (d, d)))
            f.write("timed\tN=timed; %s\n" % (once % (d, d)).replace("echo 'FAIL: slow step'; ", ""))
            f.write("always\techo 'FAIL: always'; exit 1\n")
            # a marked check's FAIL line, then a crash, a timeout, a status that is not "checks failed"
            for n, end in (("segv", "kill -SEGV $$"), ("timeout", "exit 124"), ("exit2", "exit 2")):
                f.write("%s\tN=%s; %s\n" % (n, n, (once % (d, d)).replace("exit 1; fi", "%s; fi" % end)))
            f.write("fine\techo fine\n")
        logs = os.path.join(d, "logs")
        subprocess.run([sys.executable, "-I", os.path.join(HERE, "par.py"), "-j", "2", "--no-slot", "*",
                        "--logs", logs, "--title", "plant", jobs],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        p = subprocess.run([sys.executable, "-I", os.path.abspath(__file__), "rerun", "--runner", "plant",
                            "--jobs", jobs, "--logs", logs, "--checks", r"^FAIL: (.*)", "--list", lst],
                           capture_output=True, text=True, check=False)
        got = {r[0]: r[1] for r in read_summary(os.path.join(logs, "summary.tsv"))}
        want = {"unmarked": "FLAKY", "marked": "RETRIED", "timed": "RETRIED", "always": "FAIL(1)", "fine": "ok",
                "segv": "FLAKY", "timeout": "FLAKY", "exit2": "FLAKY"}
        for k, v in want.items():
            if got.get(k) != v:
                bad.append("%s: %s, want %s" % (k, got.get(k), v))
        if p.returncode != 1:
            bad.append("rerun exit %d with a FLAKY and a FAIL job, want 1" % p.returncode)
        for k in ("unmarked", "always"):
            if not os.path.exists(os.path.join(logs, k + ".first.log")) or ("first log %s" % os.path.join(
                    logs, k + ".first.log")) not in p.stdout:
                bad.append("%s: the first run's log is not kept and named" % k)
        if "plant: FLAKY: unmarked" not in p.stdout or "plant: RETRIED: marked" not in p.stdout:
            bad.append("the verdict lines are missing: %r" % p.stdout)
        rows = read_list(lst)
        if verdict("plant", True, ["plant"], rows) != "FLAKY" or verdict("plant", True, [], rows) != "FLAKY":
            bad.append("an unnamed or unmarked check is not FLAKY")
        if verdict("other", True, ["marked"], rows) != "FLAKY":
            bad.append("a row of another runner marks a check")
        for st, want_odd in (("FAIL(1)", False), ("FAIL(2)", True), ("FAIL(124)", True), ("FAIL(-11)", True),
                             ("FAIL(139)", True), ("", True)):
            if abnormal_end(st, (1,)) != want_odd:
                bad.append("the first status %r is %s" % (st, "abnormal" if not want_odd else "normal"))
        if "never a time bound" not in p.stdout:
            bad.append("a crashed first run's FLAKY line does not say why: %r" % p.stdout)
        bad += selftest_pty(d, lst)
        bad += pty_rows_bound(read_list(LIST))
        # planted rows: a glob over a class, a test with no bound, a test with a bound and a state check
        for row in ("test_stress.StressTest.*", "test_stress.StressTest.test_paste_10k_chars",
                    "test_stress.StressTest.test_monkey_rss_bounded"):
            if not pty_rows_bound([("pty", row, "planted")]):
                bad.append("the planted list row %s is accepted" % row)
        for r in RUNNERS:
            with open(os.path.join(os.path.dirname(HERE), r), encoding="utf-8") as f:
                if "retry_rule" not in f.read():
                    bad.append("%s retries outside scripts/retry_rule.py" % r)
    finally:
        shutil.rmtree(d, ignore_errors=True)
    for b in bad:
        print("retry-rule selftest: FAIL %s" % b)
    print("retry-rule selftest: %s" % ("PASS" if not bad else "FAIL"))
    return 0 if not bad else 1


def pty_rows_bound(rows):
    """The faults of the list's pty rows: each names one test (no glob) that exists in tests/pty and whose body
    asserts through `load_bound` and through no `assert…` or `fail` call of its own (its state checks are other
    tests); returns the faults found."""
    import ast
    bad = []
    for runner, glob, _ in rows:
        if runner != "pty":
            continue
        parts = glob.split(".")
        if len(parts) != 3 or any(c in glob for c in "*?["):
            bad.append("pty row %s: not one test (module.Class.test)" % glob)
            continue
        path = os.path.join(os.path.dirname(HERE), "tests", "pty", parts[0] + ".py")
        try:
            with open(path, encoding="utf-8") as f:
                tree = ast.parse(f.read())
        except (OSError, SyntaxError) as e:
            bad.append("pty row %s: %s" % (glob, e))
            continue
        fn = [n for c in tree.body if isinstance(c, ast.ClassDef) and c.name == parts[1]
              for n in c.body if isinstance(n, ast.FunctionDef) and n.name == parts[2]]
        if not fn:
            bad.append("pty row %s: no such test in %s" % (glob, path))
            continue
        calls = [n.func for n in ast.walk(fn[0]) if isinstance(n, ast.Call)]
        names = [c.id if isinstance(c, ast.Name) else c.attr if isinstance(c, ast.Attribute) else "" for c in calls]
        if "load_bound" not in names:
            bad.append("pty row %s: the test does not assert through load_bound" % glob)
        others = [n for n in names if n.startswith("assert") or n == "fail"]
        if others:
            bad.append("pty row %s: the test also asserts a state (%s): split it" % (glob, ", ".join(others)))
    return bad


def selftest_pty(d, lst):
    """The pty runner (tests/pty/run_par.py) on a planted suite: tests that fail once then pass: unmarked
    (FLAKY); marked, failed by a time bound (RETRIED); marked, failed by a state check, by a bound and a state
    check in two subtests, by a state check in a subtest and then a bound of the test, or by an exception that
    names a bound (each FLAKY); one that always fails (FAIL); returns the faults found."""
    bad = []
    suite = os.path.join(d, "pty")
    os.makedirs(suite)
    with open(os.path.join(suite, "test_plant.py"), "w", encoding="utf-8") as f:
        f.write("import os, unittest\n"
                "D = %r\n"
                "def once(name):\n"
                "    p = os.path.join(D, name + '.ran')\n"
                "    if os.path.exists(p):\n"
                "        return True\n"
                "    open(p, 'w').close()\n"
                "    return False\n"
                "BOUND = 'time bound exceeded: '\n"
                "class Plant(unittest.TestCase):\n"
                "    def test_unmarked(self):\n"
                "        self.assertTrue(once('unmarked'))\n"
                "    def test_marked(self):\n"
                "        if not once('marked'):\n"
                "            self.fail(BOUND + 'the planted bound')\n"
                "    def test_marked_state(self):\n"
                "        self.assertTrue(once('marked_state'), 'a state check, not a time bound')\n"
                "    def test_marked_both(self):\n"
                "        if not once('marked_both'):\n"
                "            for k in (1, 2):\n"
                "                with self.subTest(k=k):\n"
                "                    self.fail(BOUND + 'bound' if k == 1 else 'a state check')\n"
                "    def test_marked_state_then_bound(self):\n"
                "        if not once('marked_state_then_bound'):\n"
                "            with self.subTest(case='state'):\n"
                "                self.fail('a state check in a subtest')\n"
                "            self.fail(BOUND + 'then the bound of the test')\n"
                "    def test_marked_error(self):\n"
                "        if not once('marked_error'):\n"
                "            raise RuntimeError(BOUND + 'an exception is never a time bound')\n"
                "    def test_always(self):\n"
                "        self.fail('always')\n"
                "    def test_fine(self):\n"
                "        pass\n" % suite)
    with open(lst, "a", encoding="utf-8") as f:
        f.write("pty test_plant.Plant.test_marked* reason: the planted tests are marked\n")
    env = dict(os.environ, IDEIL_PTY_START=suite, IDEIL_TIMING_BOUND_LIST=lst, IDEIL_TEST_SLOTS="0")
    p = subprocess.run([sys.executable, os.path.join(os.path.dirname(HERE), "tests", "pty", "run_par.py"), "-j", "2",
                        "--log-dir", os.path.join(d, "pty-logs"), "--durations", os.path.join(d, "none.tsv")],
                       capture_output=True, text=True, env=env, check=False)
    out = p.stdout
    for want in ("test_unmarked (test_plant.Plant.test_unmarked) ... FLAKY", "pty: FLAKY: test_plant.Plant.test_unmarked",
                 "pty: RETRIED: test_plant.Plant.test_marked ", "test_always (test_plant.Plant.test_always) ... FAIL",
                 "pty: FLAKY: test_plant.Plant.test_marked_state ", "pty: FLAKY: test_plant.Plant.test_marked_both ",
                 "pty: FLAKY: test_plant.Plant.test_marked_error ",
                 "pty: FLAKY: test_plant.Plant.test_marked_state_then_bound ",
                 "FAILED (failures=1, flaky=5, retried=1)"):
        if want not in out:
            bad.append("pty runner: no %r in its output:\n%s" % (want, out[-1500:]))
    if p.returncode != 1:
        bad.append("pty runner: exit %d with a FLAKY and a FAIL test, want 1" % p.returncode)
    return bad


def main(argv):
    """Dispatch the subcommands; returns the exit status."""
    if not argv:
        print(__doc__)
        return 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "selftest":
        return selftest()
    if cmd == "verdict" and len(rest) >= 2 and rest[1] in ("ok", "fail"):
        v = verdict(rest[0], rest[1] == "ok", rest[2:], read_list())
        print(v)
        return 0 if v == "RETRIED" else 1
    if cmd == "timing-bound" and len(rest) == 2:
        why = reason_for(rest[0], rest[1], read_list())
        print(why or "not timing-bound")
        return 0 if why else 1
    if cmd == "rerun":
        opts = {"--runner": None, "--jobs": None, "--logs": None, "--checks": "", "--prefix": "", "--list": LIST,
                "--only": "", "--fail-codes": "1"}
        env, keep, i = [], [], 0
        while i < len(rest):
            k = rest[i]
            if k == "--env" and i + 1 < len(rest):
                env.append(rest[i + 1])
            elif k == "--keep" and i + 1 < len(rest):
                keep.append(rest[i + 1])
            elif k in opts and i + 1 < len(rest):
                opts[k] = rest[i + 1]
            else:
                print("retry_rule: unknown argument %s" % k, file=sys.stderr)
                return 2
            i += 2
        if not (opts["--runner"] and opts["--jobs"] and opts["--logs"]):
            print("retry_rule: rerun needs --runner, --jobs and --logs", file=sys.stderr)
            return 2
        only = [g for g in opts["--only"].split(",") if g]
        try:
            codes = tuple(int(c) for c in opts["--fail-codes"].split(",") if c)
        except ValueError:
            print("retry_rule: --fail-codes takes exit codes: %s" % opts["--fail-codes"], file=sys.stderr)
            return 2
        return rerun(opts["--runner"], opts["--jobs"], opts["--logs"], opts["--checks"], env,
                     opts["--prefix"], opts["--list"], only, keep, codes)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
