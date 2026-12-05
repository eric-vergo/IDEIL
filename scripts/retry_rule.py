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
fails) and checks that every runner above goes through this file; the Lean suites' timing stages under the list, and the
timing units of LeanTests with each bound through `boundCheck` (`lean_bounds_outside_helper`, with planted units).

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
        bad += selftest_timing_stages(d)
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


# The timing units' bounds (LeanTests/Support/Check.lean `boundCheck`). A failed timing stage of the Lean suites
# passes on its retry only when every failed check is a bound (scripts/timing-bound.txt), so a state check must
# never fail under that name, and a bound should not hide in an ordinary check.
LEAN = os.path.join(os.path.dirname(HERE), "LeanTests")
# what reads a clock: a name bound from one of these, or computed from such a name, is a measured value
CLOCKS = {"monoMsNow", "monoNanosNow", "monoMs", "cpuMs", "timed", "timedPure", "timeRuns"}
# an order comparison (not `<|`, `|>`, `<$>`, `->`, `<-`, `=>`, `>>=`, `<|>`, `>>`, `<<<`)
ORDER = re.compile(r"≤|≥|<=|>=|(?<![<|$*=-])<(?![|$*>=<-])|(?<![-=>|<])>(?![>=])")
DECL = re.compile(r"^(?:@\[|theorem |lemma |def |private |protected |partial |noncomputable |instance |"
                  r"structure |inductive |abbrev |class |namespace |end |section |open |set_option |initialize |"
                  r"macro|syntax|elab|example )")


def lean_strip(text):
    """Lean source with its comments and string literals blanked (a string is `""` and blanks), so that line
    breaks and columns are kept."""
    out, i, n = [], 0, len(text)
    while i < n:
        if text.startswith("/-", i):
            depth, j = 1, i + 2
            while j < n and depth:
                if text.startswith("/-", j):
                    depth, j = depth + 1, j + 2
                elif text.startswith("-/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append("".join(c if c == "\n" else " " for c in text[i:j]))
            i = j
        elif text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif text[i] == '"' and not (i > 0 and text[i - 1] == "'" and text.startswith("\"'", i)):
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            out.append('""' + "".join(c if c == "\n" else " " for c in text[i + 1:j]))
            i = j + 1
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


def lean_defs(top=None):
    """Every top-level `def` of LeanTests (or the folder `top`) as [file, namespace, name, first line, body lines
    (`lean_strip`ped)]."""
    top = top or LEAN
    defs = []
    for root, _, files in os.walk(top):
        for fn in sorted(files):
            if not fn.endswith(".lean"):
                continue
            path = os.path.join(root, fn)
            with open(path, encoding="utf-8") as f:
                lines = lean_strip(f.read()).split("\n")
            ns, cur = [], None
            for i, line in enumerate(lines):
                m = re.match(r"^namespace ([\w.]+)", line)
                if m:
                    ns.append(m.group(1))
                elif re.match(r"^end\b", line) and ns and line.split()[1:] in ([ns[-1]], [ns[-1].split(".")[-1]]):
                    ns.pop()
                d = re.match(r"^(?:(?:private|protected|partial|noncomputable) )*def ([\w.'!?]+)", line)
                if d:
                    cur = [os.path.relpath(path, os.path.dirname(top)), ".".join(ns), d.group(1), i + 1, []]
                    defs.append(cur)
                elif cur is not None and DECL.match(line):
                    cur = None
                if cur is not None:
                    cur[4].append(line)
    return defs


def lean_timing_units(top=None):
    """The timing units of the two `units% do` mains (LeanTests/StubUnits.lean with `ck`, LeanTests/Unit.lean with
    `r`): (the main's file, the unit's name as written), each unit whose last name component contains `timing`
    (LeanTests/Support/Units.lean `isTimingUnit`)."""
    units = []
    for main, arg in (("StubUnits.lean", "ck"), ("Unit.lean", "r")):
        path = os.path.join(top or LEAN, main)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            body = lean_strip(f.read()).split("units% do", 1)[1]
        for line in body.split("\n"):
            m = re.match(r"^\s+([A-Za-z][\w.']*)\s(.*)$", line)
            if m and re.search(r"\b%s\b" % arg, m.group(2)) and "timing" in m.group(1).split(".")[-1].lower():
                units.append((os.path.basename(top or LEAN) + "/" + main, m.group(1)))
    return units


# the defs by their last name component, for `lean_resolve` (one index for the list it was made from)
RESOLVE = {}


def lean_resolve(defs, file, ns, name):
    """The defs a name used in `file` under the namespace `ns` can mean: a qualified name by its last components,
    a bare one in the same file (the same namespace first)."""
    if id(defs) not in RESOLVE:
        index = {}
        for d in defs:
            index.setdefault(d[2].split(".")[-1], []).append(d)
        RESOLVE[id(defs)] = index
    parts = [p for p in name.split(".") if p != "LeanTests"]
    short, qual = parts[-1], parts[:-1]
    cands = RESOLVE[id(defs)].get(short, [])
    if qual:
        q = ".".join(qual)
        return [d for d in cands if d[2] == short and (d[1] == q or d[1].endswith("." + q))] or \
            [d for d in cands if d[2] == ".".join(parts) or d[2].endswith("." + ".".join(parts))]
    same = [d for d in cands if d[0] == file and d[2] == short]
    return [d for d in same if d[1] == ns] or same


def lean_split(text, sep):
    """`text` split at each `sep` outside brackets."""
    parts, depth, cur = [], 0, ""
    for ch in text:
        depth += ch in "([{⟨"
        depth -= ch in ")]}⟩"
        if ch == sep and depth == 0:
            parts.append(cur)
            cur = ""
        else:
            cur += ch
    return parts + [cur]


def lean_outer(text):
    """`text` without its outer parentheses, when one pair encloses all of it."""
    t = text.strip()
    while t.startswith("(") and t.endswith(")"):
        depth = 0
        for k, ch in enumerate(t):
            depth += ch in "([{⟨"
            depth -= ch in ")]}⟩"
            if depth == 0 and k < len(t) - 1:
                return t
        t = t[1:-1].strip()
    return t


NUMBER = re.compile(r"^(?:Nat|Int|Float|UInt\d+|(?:Array|List) (?:Nat|Float|UInt\d+)|\(?Float × Float\)?)$")


def lean_number_structures(top=None):
    """The structures of LeanTests whose fields are all numbers (`NUMBER`), such as a record of phase times (read
    once per process)."""
    top = top or LEAN
    if ("records", top) in RESOLVE:
        return RESOLVE[("records", top)]
    out = set()
    for root, _, files in os.walk(top):
        for fn in files:
            if not fn.endswith(".lean"):
                continue
            with open(os.path.join(root, fn), encoding="utf-8") as f:
                text = lean_strip(f.read())
            for m in re.finditer(r"^structure (\w+) where\n((?:[ \t]+.*\n|\n)*)", text, re.M):
                fields = re.findall(r"^[ \t]+\w+ : ([^:=\n]+?)(?: :=.*)?$", m.group(2), re.M)
                if fields and all(NUMBER.match(t.strip()) for t in fields):
                    out.add(m.group(1))
    RESOLVE[("records", top)] = out
    return out


def lean_returns(d, records=frozenset()):
    """Which components of what the def `d` returns are numbers (a time, by `lean_clock_defs`), counting a
    structure of `records` as one: a list with one flag per component of a tuple, else one flag."""
    sig = " ".join(d[4][:6]).split(":=", 1)[0]
    parts = lean_split(sig, ":")
    if len(parts) < 2:
        return [False]
    ty = re.sub(r"^(?:IO|Id|BaseIO|EIO \w+)\s+", "", parts[-1].strip())
    return [bool(NUMBER.match(lean_outer(c))) or lean_outer(c) in records
            for c in lean_split(lean_outer(ty), "×")]


def lean_clock_defs(defs, top=None):
    """The LeanTests defs that read a clock (`CLOCKS`), directly or through another such def, and return a number
    (`lean_returns`): `(file, namespace, name)` to the number flags of their components."""
    names = set(CLOCKS)
    records = lean_number_structures(top)
    out = {}
    while True:
        more = {}
        for d in defs:
            key = (d[0], d[1], d[2])
            if key in out:
                continue
            if set(re.findall(r"[\w']+", "\n".join(d[4][1:]))) & names:
                flags = lean_returns(d, records)
                if any(flags):
                    more[key] = flags
        if not more:
            break
        out.update(more)
        names |= {k[2].split(".")[-1] for k in more}
    # a component is a time only when the def's own returns build it from a measured value
    for _ in range(2):
        for d in defs:
            key = (d[0], d[1], d[2])
            if key not in out or len(out[key]) < 2:
                continue
            _, rets = lean_scan(d, defs, out, with_returns=True, top=top)
            rets = [r for r in rets if len(r) == len(out[key])]
            if rets:
                out[key] = [f and any(r[i] for r in rets) for i, f in enumerate(out[key])]
    return out


def names_of_clocks(clocks):
    """The short names of the clock defs `clocks`."""
    return {k[2].split(".")[-1] for k in clocks}


# the components of what each clock of `CLOCKS` gives that are times
CLOCK_PARTS = {"timed": [False, True, True], "timedPure": [False, True, True]}


def lean_unless_conditions(text):
    """`text` with the conditions of its `if … then` and `while … do` blanked: a comparison there chooses a
    branch (a deadline, a load limit), it is not a verdict."""
    return re.sub(r"\b(?:if|while)\b.*?\b(?:then|do)\b", " ", text)


def lean_scan(d, defs, clocks, with_returns=False, top=None):
    """The asserted conditions of the def `d` that hold a bound: an order comparison on a measured value, or a
    verdict computed from one (`lean_assertions`). A measured value is a name bound from a clock (`CLOCKS`, the
    time components of `timed`), from a component of a clock def's result that is a number (`lean_clock_defs`), or
    from an expression with a measured name; a verdict is a name bound from a comparison on a measured value
    (outside a branch's condition) or from another verdict. The body is read in order, so a name bound again from
    something else is no longer measured. Returns (line index, condition) pairs; with `with_returns`, also which
    components of each `return (…)` or `pure (…)` are measured."""
    body = d[4]
    text = "\n".join(body)
    starts = [0]
    for line in body:
        starts.append(starts[-1] + len(line) + 1)
    events = []
    for m in re.finditer(r"(?:\blet(?:\s+mut)?\s+|^[ \t]*(?=\S)(?!let\b|for\b)|\bfor\s+)([\w\s,_'()]+?)\s*(←|:=|\bin\b)\s*([^\n;]*)",
                         text, re.M):
        rhs = m.group(3)
        if rhs.rstrip().endswith(" do") or rhs.rstrip() == "do":
            # the block of a `do` on the right: its deeper-indented lines are part of the value
            k = text.count("\n", 0, m.start())
            ind = len(body[k]) - len(body[k].lstrip())
            j = k + 1
            while j < len(body) and (not body[j].strip() or len(body[j]) - len(body[j].lstrip()) > ind):
                j += 1
            rhs = rhs + " " + " ".join(body[k + 1:j])
        events.append((m.start(), "bind", m.group(1), rhs))
    for m in re.finditer(r"([\w'.]+)\.\w+[?!]?\s+fun\s+([\w\s,_'()]+?)\s*=>", text):
        events.append((m.start(), "fun", m.group(2), m.group(1)))
    # a local function (`let f args : T := …` with its indented block) that reads a clock is a clock too
    local = set(names_of_clocks(clocks))
    records = lean_number_structures(top)
    for k, line in enumerate(body):
        m = re.match(r"^([ \t]*)let\s+([\w']+)\s+(?:[^=←]*?):=", line) or \
            re.match(r"^([ \t]*)let\s+([\w']+)\s*:\s*[^=←]*?:=", line)
        if not m:
            continue
        j = k + 1
        while j < len(body) and (not body[j].strip() or len(body[j]) - len(body[j].lstrip()) > len(m.group(1))):
            j += 1
        if set(re.findall(r"[\w']+", "\n".join(body[k:j])[m.end() - len(m.group(1)):])) & (local | CLOCKS):
            flags = lean_returns([d[0], d[1], m.group(2), 0, [line.strip()]], records)
            events.append((starts[k], "clock", m.group(2), flags if any(flags) else [True]))
    # a statement `if C then x := …` (on one line or with the assignment on the next) makes `x` a verdict when
    # C compares a measured value
    for m in re.finditer(r"\bif\b([^\n]*?)\bthen\b\s*(?:\n\s*)?([\w']+)\s*:=([^\n]*)", text):
        events.append((m.start(), "cond", m.group(2), (m.group(1), m.group(3))))
    for m in re.finditer(r"\b(?:return|pure)\s+(\([^\n]*)", text):
        events.append((m.start(), "ret", m.group(1), ""))
    asserts = lean_assertions(body)
    for k, cond in asserts:
        events.append((starts[k] + len(body[k]) - 1, "assert", k, cond))
    events.sort(key=lambda e: (e[0], e[1] != "bind"))
    measured, verdict, bad, local_clocks, returns = set(), set(), [], {}, []

    def names(pat):
        """The names a binding's pattern binds (no keyword, no `_`, no number)."""
        return [v for v in re.findall(r"[\w']+", pat) if v not in ("let", "mut", "_", "for") and not v[0].isdigit()]

    def on_measured(expr):
        """Whether `expr` compares a measured value outside a branch's condition."""
        e = lean_unless_conditions(expr)
        return bool(ORDER.search(e)) and bool(set(re.findall(r"[\w']+", e)) & measured)

    def expr_parts(e):
        """Which components of the value of `e` are measured: a branch's two arms, a tuple's components, a
        clock's or a clock def's time components, else whether `e` holds a measured name."""
        e = e.strip()
        m = re.match(r"^if\b(.*?)\bthen\b(.*?)\belse\b(.*)$", e, re.S)
        if m:
            a, b = expr_parts(m.group(2)), expr_parts(m.group(3))
            if len(a) == len(b):
                return [x or y for x, y in zip(a, b)]
            return [any(a) or any(b)]
        m = re.match(r"^(?:pure|return)\s+(.*)$", e, re.S)
        if m:
            return expr_parts(m.group(1))
        inner = lean_outer(e)
        comps = lean_split(inner, ",")
        if inner != e and len(comps) > 1:
            return [bool(set(re.findall(r"[\w']+", c)) & measured) for c in comps]
        head = re.match(r"^\(?\s*(?:←\s*)?([A-Za-z][\w'.]*)", e)
        if head:
            h = head.group(1)
            short = h.split(".")[-1]
            if short in CLOCKS:
                return CLOCK_PARTS.get(short, [True])
            if h in local_clocks:
                return local_clocks[h]
            for c in lean_resolve(defs, d[0], d[1], h):
                if (c[0], c[1], c[2]) in clocks:
                    return clocks[(c[0], c[1], c[2])]
        return [bool(set(re.findall(r"[\w']+", e)) & (measured | CLOCKS | set(local_clocks)))]

    for _, kind, a, b in events:
        if kind == "assert":
            toks = set(re.findall(r"[\w']+", b))
            if on_measured(b) or toks & verdict:
                bad.append((a, b))
            continue
        if kind == "ret":
            returns.append(expr_parts(a))
            continue
        if kind == "cond":
            # (a branch that keeps the least or the largest time assigns a measured value: no verdict)
            cond, value = b
            if ORDER.search(cond) and set(re.findall(r"[\w']+", cond)) & measured and \
                    not set(re.findall(r"[\w']+", value)) & measured:
                verdict.add(a)
            continue
        if kind == "clock":
            local_clocks[a] = b
            continue
        if kind == "fun":
            if set(re.findall(r"[\w']+", b)) & measured:
                measured.update(names(a))
            continue
        pat, rhs = a, b
        parts = expr_parts(rhs)
        lhs = lean_split(lean_outer(pat), ",")
        if len(parts) > 1 and len(lhs) == len(parts):
            got = [(names(p), f) for p, f in zip(lhs, parts)]
        else:
            got = [(names(pat), any(parts))]
        is_verdict = on_measured(rhs) or bool(set(re.findall(r"[\w']+", rhs)) & verdict)
        for ns_, f in got:
            for v in ns_:
                (measured.add if f else measured.discard)(v)
                (verdict.add if is_verdict else verdict.discard)(v)
    return (bad, returns) if with_returns else bad


def lean_assertions(body):
    """The conditions a function body asserts with an ordinary check: the arguments after the name of each
    `check`, `ck`, `chk` or `checkH` call (the name may be on the next line; the call ends at the first line
    indented no deeper than the call's), and the first component of each `return (…, …)` or `pure (…, …)` (a
    verdict and its detail for the caller's check), and the states of a `Measured` record (`states := #[…]`).
    Each with the index of its first line."""
    text = "\n".join(body)
    starts = [0]
    for line in body:
        starts.append(starts[-1] + len(line) + 1)

    def line_of(pos):
        """The index of the line that holds the offset `pos` of the joined text."""
        k = 0
        while k + 1 < len(starts) and starts[k + 1] <= pos:
            k += 1
        return k

    def call_end(k):
        """The offset where the call starting on line `k` ends: the first line indented no deeper."""
        ind = len(body[k]) - len(body[k].lstrip())
        j = k + 1
        while j < len(body) and (not body[j].strip() or len(body[j]) - len(body[j].lstrip()) > ind):
            j += 1
        return starts[min(j, len(body))]

    out = []
    for m in re.finditer(r"(?<![\w.])(?:check|ck|chk|checkH)(?:\s+r)?\s+(?:s!)?\"\"", text):
        k = line_of(m.start())
        out.append((k, text[m.end():call_end(k)]))
    for m in re.finditer(r"\bstates\s*:=\s*#\[", text):
        rest, depth, j = text[m.end():], 0, 0
        while j < len(rest) and not (depth == 0 and rest[j] == "]"):
            depth += rest[j] in "([{⟨"
            depth -= rest[j] in ")]}⟩"
            j += 1
        out.append((line_of(m.start()), rest[:j]))
    for m in re.finditer(r"\b(?:return|pure)\s+\(", text):
        rest, depth, j = text[m.end():], 0, 0
        while j < len(rest) and not (depth == 0 and rest[j] in ",)"):
            depth += rest[j] in "([{⟨"
            depth -= rest[j] in ")]}⟩"
            j += 1
        if j < len(rest) and rest[j] == ",":
            out.append((line_of(m.start()), rest[:j]))
    return out


def lean_bounds_outside_helper(top=None):
    """The faults of the timing units: in each function a timing unit reaches (through the names it calls, in
    LeanTests), an ordinary check's condition (or a `(verdict, detail)` handed to one) that holds an order
    comparison on a measured value, or a verdict computed from one: such a bound belongs in `boundCheck`, and a
    state of the same run in a check of its own. Returns the faults as `file:line: …`."""
    defs = lean_defs(top)
    clocks = lean_clock_defs(defs, top)
    bad, seen, todo = [], {}, []
    for main, unit in lean_timing_units(top):
        found = lean_resolve(defs, main, "", unit)
        if not found:
            bad.append("%s: the timing unit %s has no def in LeanTests" % (main, unit))
        todo += [(d, unit) for d in found]
    while todo:
        d, unit = todo.pop()
        key = (d[0], d[1], d[2])
        if key in seen:
            continue
        seen[key] = unit
        for name in set(re.findall(r"\b[A-Za-z][\w']*(?:\.[A-Za-z][\w']*)*", "\n".join(d[4]))):
            if name not in (d[2], "check", "ck", "r"):
                todo += [(c, unit) for c in lean_resolve(defs, d[0], d[1], name) if c is not d]
    for d in defs:
        unit = seen.get((d[0], d[1], d[2]))
        if unit is None:
            continue
        for i, cond in lean_scan(d, defs, clocks, top=top):
            bad.append("%s:%d: %s (%s): a bound in an ordinary check: %s" %
                       (d[0], d[3] + i, unit, d[2], " ".join(cond.split())[:120]))
    return sorted(set(bad))


# planted timing units for `lean_bounds_outside_helper`: each `bad*` must be found, each `good*` must not
PLANT_UNITS = """def all (r : IO.Ref Result) (ck : Check) : IO Unit := units% do
  Plant.timing ck
  Plant.goodTiming ck
"""
PLANT = """namespace Plant
def twoTimes (f : Unit -> Nat) : IO (Nat × Nat) := do
  let t0 ← IO.monoNanosNow
  let n := f ()
  let t1 ← IO.monoNanosNow
  return (t1 - t0, n)
def badInCheck (check : Check) : IO Unit := do
  let (n, ms, _) ← LeanTests.Support.timedPure fun _ => 3
  check "a bound beside a state" (ms < 5 && n == 3) ""
def badReturned : IO (Bool × String) := do
  let t0 ← IO.monoMsNow
  let t1 ← IO.monoMsNow
  return (t1 - t0 ≤ 5, s!"{t1 - t0} ms")
def badVerdict (check : Check) : IO Unit := do
  let (t, n) ← twoTimes fun _ => 3
  let ok := t ≤ 5 && n == 3
  check "a verdict of a bound" ok ""
def badCollected (check : Check) : IO Unit := do
  let mut slow := #[]
  for _ in [0:3] do
    let (ms, _) ← twoTimes fun _ => 1
    if ms ≥ 50 then slow := slow.push "slow"
  check "a list of the slow runs" slow.isEmpty ""
def badRecord : IO LeanTests.Support.Measured := do
  let t0 ← IO.monoNanosNow
  let t1 ← IO.monoNanosNow
  return { states := #[("a bound among the states", t1 - t0 ≤ 5)] }
def timing (check : Check) : IO Unit := do
  badInCheck check
  let (ok, d) ← badReturned
  check "returned" ok d
  badVerdict check
  badCollected check
  (← badRecord).report check
def goodTiming (check : Check) : IO Unit := do
  let (n, ms, _) ← LeanTests.Support.timedPure fun _ => 3
  LeanTests.Support.boundCheck check "a bound" ms 5
  check "the state of the same run" (n == 3) ""
  let (t, k) ← twoTimes fun _ => 3
  LeanTests.Support.boundCheck check "a bound of a clock def" t 5
  check "the value of the clock def is no time" (k > 2) ""
  let deadline := (← IO.monoMsNow) + 100
  while (← IO.monoMsNow) < deadline do IO.sleep 10
  let mut best := 1000
  for _ in [0:3] do
    let t0 ← IO.monoMsNow
    let t1 ← IO.monoMsNow
    if t1 - t0 < best then best := t1 - t0
  LeanTests.Support.boundCheck check "the least of three" best 5
end Plant
"""


def selftest_timing_stages(d):
    """The timing stages of the Lean suites under the real list (a state check failing once in a timing stage is
    FLAKY, a bound failing once RETRIED, both together FLAKY), the timing units of LeanTests with no bound outside
    `boundCheck`, and the planted units of `PLANT` (each `bad…` found, the `good…` unit clean); returns the
    faults."""
    bad = []
    rows = read_list(LIST)
    for checks, want in (
            (["unit-timing:large file: the cursor lands on line 500001"], "FLAKY"),
            (["gui-timing:find large: the match count is 3"], "FLAKY"),
            (["unit-timing"], "FLAKY"),
            (["gui-timing:time bound exceeded: find: each key typed into the bar"], "RETRIED"),
            (["unit-timing:time bound exceeded: lex 10k lines < 200 ms"], "RETRIED"),
            (["gui-timing:time bound exceeded: a bound", "gui-timing:a state of the same run"], "FLAKY")):
        got = verdict("qa", True, checks, rows)
        if got != want:
            bad.append("timing stage: %s gave %s, want %s" % (checks, got, want))
    for f in lean_bounds_outside_helper():
        bad.append("timing unit: " + f)
    top = os.path.join(d, "LeanTests")
    os.makedirs(top)
    with open(os.path.join(top, "StubUnits.lean"), "w", encoding="utf-8") as f:
        f.write(PLANT_UNITS)
    with open(os.path.join(top, "Plant.lean"), "w", encoding="utf-8") as f:
        f.write(PLANT)
    found = lean_bounds_outside_helper(top)
    for fn in ("badInCheck", "badReturned", "badVerdict", "badCollected", "badRecord"):
        if not any("(%s)" % fn in x for x in found):
            bad.append("timing unit plant: no fault found in %s: %s" % (fn, found))
    if any("(goodTiming)" in x for x in found):
        bad.append("timing unit plant: a fault found in the clean unit: %s" % found)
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
