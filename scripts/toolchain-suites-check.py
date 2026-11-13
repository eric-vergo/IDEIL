#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Toolchain gate: no suite can pick up the toolchain `elan default` names.

The toolchain a suite runs under is fixed in one place (docs/decisions/WP7-TR5-suite-toolchain.md):
`scripts/env.sh`, sourced by `scripts/home-isolate.sh`, and its Python twin `home_isolate.pin_toolchain`
read this checkout's `lean-toolchain` and put that toolchain's own bin first on PATH, without asking
elan. This check fails, naming the file and line, when a suite could still reach elan's default:

  A. a bare `lean` or `lake` (a shell command, or the program of a Python / JavaScript process call)
     in a file that does not go through that set-up (sources env.sh or home-isolate.sh, imports
     home_isolate or the pty harness); a full path (`"$ELAN_HOME/bin/lake"`, `"$tc/bin/lean"`) is fine;
  B. a bare `elan` other than `elan --version` (`elan toolchain list` and the like read elan's state:
     ask `ideil_toolchain_dir <name>` / `home_isolate.toolchain_dir(name)` instead);
  C. a Lake project under tests/ or docs/qa/ (a folder with a lakefile) without a `lean-toolchain`
     that names one toolchain; another toolchain than the checkout's is fine (its tests run it by full
     path and skip, naming it, when it is not installed);
  D. a script that writes a lakefile but never a `lean-toolchain`;
  E. elan's proxies put on PATH ahead of the pinned toolchain (a PATH that names elan's bin without
     IDEIL_SUITE_TOOLCHAIN_DIR before it), outside the set-up itself;
  F. the set-up itself: with a fake ELAN_HOME whose default is another toolchain and whose `lean`
     proxy answers for that default, sourcing env.sh (and calling the Python twin) from a folder with
     no lean-toolchain must give the checkout's toolchain first on PATH; home-isolate.sh must source
     env.sh and `home_isolate.isolate` must call `pin_toolchain`.

The Lean test mains run the product's own resolution (IDEiL's toolchain by its folder, another one
by its path) under the PATH their runner pinned; they are not scanned here.

Python, not Lean: a gate over plain source text and two shell probes that must run without a build;
it writes only in a temporary folder.

    toolchain-suites-check.py [--root DIR]   check; exit 0 when nothing is found, 1 otherwise, 2 usage
    toolchain-suites-check.py --selftest     plant one case per rule; exit 0 iff each is caught
"""
import os
import re
import subprocess
import sys
import tempfile

SCAN = ("tests", "scripts", "docs/qa")
FIXTURE_SCAN = ("tests", "docs/qa")
SKIP_DIRS = {"node_modules", "shots", ".lake", "__pycache__", ".git"}
EXTS = (".sh", ".py", ".mjs", ".js")
# The set-up itself, and this check (its texts name every pattern).
CENTRAL = {"scripts/env.sh", "scripts/home-isolate.sh", "scripts/home_isolate.py",
           "scripts/toolchain-suites-check.py"}
# Files outside the rules, with the reason.
EXEMPT = {
    "scripts/bootstrap.sh": "sets up a new machine (installs elan and the toolchain); not a suite",
    "scripts/trust-suites-check.py": "plants a lakefile for its own static self-test; runs no Lake",
}
# Lake projects without a lean-toolchain, with the reason.
EXEMPT_FIXTURES = {
    "tests/fixtures/v3review": "the golden reference folder: a lean-toolchain would add a row to the "
                               "explorer every golden shows; it runs no Lake build, and the app's "
                               "`lean` in a project without one is the pinned toolchain on PATH",
}
# Going through the toolchain set-up.
SETUP = re.compile(r"\benv\.sh\b|home-isolate\.sh|\bhome_isolate\b|\bharness_py\b")
# A shell command word: after a separator or a keyword, past `VAR=value` prefixes.
SH_CMD = re.compile(
    r"(?:^|[;&|(!{`]|\$\(|\b(?:then|do|else|elif|if|while|until|exec|time|xargs|command|nice)\s)"
    r"\s*(?:[A-Za-z_]\w*=(?:\"[^\"]*\"|'[^']*'|[^\s\"';|&]*)\s+)*"
    r"(lean|lake|elan)(?=\s|$|[;&>])(\s+--version\b)?")
# A variable set to a bare program name (`lake=lake`), run later as "$lake".
SH_ASSIGN = re.compile(r"\b[A-Za-z_]\w*=(lean|lake|elan)(?=\s|$|[;&])()")
# A process call whose program is a bare name (Python subprocess, Node child_process, which()).
PY_CALL = re.compile(
    r"\b(?:run|Popen|call|check_call|check_output|spawn|spawnSync|execFile|execFileSync|execSync|"
    r"exec|which)\(\s*\[?\s*[\"'](lean|lake|elan)(?=[\"'\s])((?:[\"']\s*,\s*[\"']|\s)--version)?")
# A double-quoted shell string with no command substitution in it (its words are text).
SH_TEXT = re.compile(r'"(?:[^"\\$]|\\.|\$(?!\())*"')
# A PATH that names elan's bin.
ELAN_PATH = re.compile(r"\bPATH=\S*?(?:ELAN_HOME|\.elan)\}?/bin")
# A shell or Python write of a lakefile.
LAKEFILE_WRITE = re.compile(r">\s*[\"']?[^\s\"';|&]*lakefile\.(?:toml|lean)|tee\s+\S*lakefile\.")
PY_LAKEFILE_WRITE = re.compile(r"lakefile\.(?:toml|lean).*(?:[\"']w[\"']|write_text|writeFileSync)|"
                               r"(?:write_text|writeFileSync).*lakefile\.(?:toml|lean)")
TOOLCHAIN_TEXT = re.compile(r"^[A-Za-z0-9._:/+-]+$")


def strip_comment(line):
    """`line` without a trailing shell comment (a `#` after a blank, outside quotes)."""
    q = None
    for i, c in enumerate(line):
        if q:
            if c == q:
                q = None
        elif c in "\"'":
            q = c
        elif c == "#" and (i == 0 or line[i - 1] in " \t"):
            return line[:i]
    return line


HEREDOC = re.compile(r"<<-?\s*[\"']?(\w+)[\"']?")


def code_lines(text, shell):
    """(line number, code, words) for each line of `text` that is not a comment: `code` without a
    trailing shell comment, `words` also without the text of plain double-quoted strings (in shell),
    and `None` for `words` on the lines of a shell here-document (data, or a Python program)."""
    out, end = [], None
    for n, ln in enumerate(text.splitlines(), 1):
        if end is not None:
            if ln.strip() == end:
                end = None
            elif not ln.lstrip().startswith(("#", "//")):
                out.append((n, ln, None))
            continue
        if ln.lstrip().startswith(("#", "//", "*")):
            continue
        if not shell:
            out.append((n, ln, ln))
            continue
        code = strip_comment(ln)
        out.append((n, code, SH_TEXT.sub('""', code)))
        m = HEREDOC.search(code)
        if m:
            end = m.group(1)
    return out


def bare_calls(rel, text):
    """[(line, program, is `--version`)] of the bare program calls in file `rel` (a here-document's
    lines are read as a Python program)."""
    shell = rel.endswith(".sh")
    found = []
    for n, code, words in code_lines(text, shell):
        rxs = (SH_CMD, SH_ASSIGN) if shell and words is not None else (PY_CALL,)
        for rx in rxs:
            for m in rx.finditer(code if words is None else words):
                found.append((n, m.group(1), bool(m.group(2))))
    return found


def scripts(root):
    """{relative path: text} of every script under SCAN."""
    out = {}
    for top in SCAN:
        for dp, dn, fn in os.walk(os.path.join(root, top)):
            dn[:] = sorted(d for d in dn if d not in SKIP_DIRS)
            for f in sorted(fn):
                if f.endswith(EXTS):
                    p = os.path.join(dp, f)
                    with open(p, encoding="utf-8", errors="replace") as fh:
                        out[os.path.relpath(p, root)] = fh.read()
    return out


def script_findings(root):
    """(the findings of rules A, B, D and E as `path:line: reason`, number of files with a bare call)."""
    bad, callers = [], 0
    for rel, text in scripts(root).items():
        if rel in CENTRAL or rel in EXEMPT:
            continue
        shell = rel.endswith(".sh")
        lines = code_lines(text, shell)
        code = "\n".join(c for _, c, _ in lines)
        setup = SETUP.search(code) is not None
        calls = bare_calls(rel, text)
        callers += bool(calls)
        for n, prog, version in calls:
            if prog == "elan" and not version:
                bad.append(f"{rel}:{n}: bare `elan` reads elan's own state (ask ideil_toolchain_dir)")
            elif prog != "elan" and not setup:
                bad.append(f"{rel}:{n}: bare `{prog}` without the toolchain set-up "
                           "(source scripts/env.sh, or a full path)")
        for n, ln, _ in lines:
            m = ELAN_PATH.search(ln)
            if m and "IDEIL_SUITE_TOOLCHAIN_DIR" not in ln[:m.end()]:
                bad.append(f"{rel}:{n}: elan's proxies ahead of the pinned toolchain on PATH")
        writes = LAKEFILE_WRITE if shell else PY_LAKEFILE_WRITE
        if any(writes.search(ln) for _, ln, _ in lines) and "lean-toolchain" not in code:
            bad.append(f"{rel}: writes a lakefile but no lean-toolchain")
    return bad, callers


def fixture_findings(root):
    """(the findings of rule C, number of Lake projects, number on another toolchain than the checkout's)."""
    with open(os.path.join(root, "lean-toolchain"), encoding="utf-8") as fh:
        own = fh.read().strip()
    bad, n, other = [], 0, 0
    for top in FIXTURE_SCAN:
        for dp, dn, fn in os.walk(os.path.join(root, top)):
            dn[:] = sorted(d for d in dn if d not in SKIP_DIRS)
            if "lakefile.lean" not in fn and "lakefile.toml" not in fn:
                continue
            rel = os.path.relpath(dp, root)
            n += 1
            if rel in EXEMPT_FIXTURES:
                continue
            try:
                with open(os.path.join(dp, "lean-toolchain"), encoding="utf-8") as fh:
                    lines = [ln.strip() for ln in fh.read().strip().splitlines()]
            except OSError:
                bad.append(f"{rel}: a Lake project without a lean-toolchain")
                continue
            if len(lines) != 1 or not TOOLCHAIN_TEXT.match(lines[0]) or ".." in lines[0]:
                bad.append(f"{rel}/lean-toolchain: does not name one toolchain")
            elif lines[0] != own:
                other += 1
    return bad, n, other


def write(path, text, mode=0o644):
    """Write `text` to `path` (parents made) with permission bits `mode`."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.chmod(path, mode)


def setup_findings(root):
    """The findings of rule F (the central set-up), from two probes under a fake ELAN_HOME."""
    if sys.platform != "darwin":
        return []
    bad = []
    hi = os.path.join(root, "scripts", "home-isolate.sh")
    if os.path.exists(hi):
        with open(hi, encoding="utf-8") as fh:
            if not re.search(r"^\s*(?:source|\.)\s.*env\.sh", fh.read(), re.M):
                bad.append("scripts/home-isolate.sh: does not source env.sh")
    with open(os.path.join(root, "lean-toolchain"), encoding="utf-8") as fh:
        own = fh.read().strip()
    own_dir = (own if ":" in own else "leanprover/lean4:" + own).replace("/", "--").replace(":", "---")
    with tempfile.TemporaryDirectory(prefix="ideil-toolchain-check.") as d:
        elan = os.path.join(d, "elan")
        default = os.path.join(elan, "toolchains", "leanprover--lean4---v0.0.0-default")
        write(os.path.join(default, "bin", "lean"), "#!/bin/sh\necho default\n", 0o755)
        write(os.path.join(elan, "toolchains", own_dir, "bin", "lean"), "#!/bin/sh\necho pinned\n", 0o755)
        write(os.path.join(elan, "bin", "lean"),  # elan's proxy, answering for its default
              f'#!/bin/sh\n[ "$1" = --print-prefix ] && {{ echo "{default}"; exit 0; }}\n'
              f'exec "{default}/bin/lean" "$@"\n', 0o755)
        write(os.path.join(elan, "settings.toml"),
              'default_toolchain = "leanprover/lean4:v0.0.0-default"\nversion = "12"\n')
        cwd = os.path.join(d, "elsewhere")
        os.makedirs(cwd)
        env = {"HOME": os.path.join(d, "home"), "PATH": "/usr/bin:/bin", "ELAN_HOME": elan}
        probe = ('source "$1" >/dev/null 2>&1; printf "%s|" "${IDEIL_SUITE_TOOLCHAIN:-}"; lean')
        sh = subprocess.run(["bash", "-c", probe, "probe", os.path.join(root, "scripts", "env.sh")],
                            cwd=cwd, env=env, capture_output=True, text=True, timeout=60)
        if sh.stdout.strip() != f"{own}|pinned":
            bad.append(f"scripts/env.sh: under a default of another toolchain gives "
                       f"{sh.stdout.strip() or sh.stderr.strip()[-200:]!r}, want {own}|pinned")
        twin = os.path.join(root, "scripts", "home_isolate.py")
        if os.path.exists(twin):
            py = ("import os, subprocess, sys; sys.path.insert(0, sys.argv[1]); import home_isolate; "
                  "home_isolate.pin_toolchain(); "
                  "print(os.environ.get('IDEIL_SUITE_TOOLCHAIN', '') + '|' + "
                  "subprocess.run(['lean'], capture_output=True, text=True).stdout.strip())")
            p = subprocess.run([sys.executable, "-I", "-c", py, os.path.join(root, "scripts")],
                               cwd=cwd, env=env, capture_output=True, text=True, timeout=60)
            if p.stdout.strip() != f"{own}|pinned":
                bad.append(f"scripts/home_isolate.py: pin_toolchain under a default of another toolchain "
                           f"gives {p.stdout.strip() or p.stderr.strip()[-200:]!r}, want {own}|pinned")
            with open(twin, encoding="utf-8") as fh:
                body = fh.read().split("def isolate", 1)[-1].split("\ndef ", 1)[0]
            if "pin_toolchain()" not in body:
                bad.append("scripts/home_isolate.py: isolate() does not call pin_toolchain()")
    return bad


def check(root):
    """(all findings, a summary of what was counted)."""
    s_bad, callers = script_findings(root)
    f_bad, n, other = fixture_findings(root)
    c_bad = setup_findings(root)
    summary = (f"{callers} scripts call lean, lake or elan, {n} Lake projects in the fixtures "
               f"({other} on their own toolchain, {len(EXEMPT_FIXTURES)} exempt), set-up pinned")
    return s_bad + f_bad + c_bad, summary


OLD_ENV_SH = ('export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"\n'
              'p="$(lean --print-prefix 2>/dev/null)"; [ -n "$p" ] && export PATH="$p/bin:$PATH"\n')


def selftest():
    """A tree with one planted case per rule beside lines that must not count: the check must name
    exactly the planted ones."""
    with tempfile.TemporaryDirectory(prefix="ideil-toolchain-selftest.") as d:
        files = {
            "lean-toolchain": "leanprover/lean4:v4.35.0\n",
            "scripts/env.sh": OLD_ENV_SH,                       # F: asks elan's proxy
            "scripts/home-isolate.sh": "export HOME=/tmp/x\n",    # F: does not source env.sh
            "tests/a_ok.sh": 'source scripts/home-isolate.sh\nlake build x\n(cd "$p" && lake build)\n',
            "tests/b_bare.sh": 'cd /tmp && lake build\n',                                   # A
            "tests/c_elan.sh": 'source scripts/env.sh\nif elan toolchain list | grep -q v4; then :; fi\n',  # B
            "tests/d_version.sh": 'source scripts/env.sh\nelan --version\n',
            "tests/e_text.sh": ('echo "== lake build (manual/)"\ncase x in\n  lean) ;;\nesac\n'
                                "grep -E '^(lake|lean)$' f\n# lake build\nx=1  # then lake build\n"),
            "tests/f_full.sh": '"$ELAN_HOME/bin/lake" build\n"$tc/bin/lean" --version\n',
            "tests/g_path.sh": 'source scripts/env.sh\nexport PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"\n',  # E
            "tests/h_path_ok.sh": 'source scripts/env.sh\nP="PATH=$w:$IDEIL_SUITE_TOOLCHAIN_DIR/bin:$ELAN_HOME/bin"\n',
            "tests/i_test.py": 'import subprocess\nsubprocess.run(["lean", "--print-prefix"])\n',  # A
            "tests/j_test.py": 'import harness_py\nsubprocess.run(["lake", "build"], cwd=r)\n',
            "tests/k_mk.sh": 'source scripts/env.sh\nprintf \'name = "x"\\n\' > "$d/lakefile.toml"\n',  # D
            "tests/l_mk.sh": ('source scripts/env.sh\nprintf \'name = "x"\\n\' > "$d/lakefile.toml"\n'
                              'cp lean-toolchain "$d/lean-toolchain"\n'),
            "tests/m_assign.sh": 'command -v "$lake" || lake=lake\n',                       # A
            "tests/fixtures/good/lakefile.toml": 'name = "g"\n',
            "tests/fixtures/good/lean-toolchain": "leanprover/lean4:v4.35.0\n",
            "tests/fixtures/other/lakefile.toml": 'name = "o"\n',
            "tests/fixtures/other/lean-toolchain": "leanprover/lean4:v4.36.0-rc2\n",
            "tests/fixtures/bad/lakefile.lean": "import Lake\n",                            # C
            "tests/fixtures/garbage/lakefile.toml": 'name = "x"\n',                         # C
            "tests/fixtures/garbage/lean-toolchain": "two\nlines\n",
        }
        for rel, text in files.items():
            write(os.path.join(d, rel), text)
        found, _ = check(d)
        got = sorted({f.split(":")[0] for f in found})
        want = sorted(["tests/b_bare.sh", "tests/c_elan.sh", "tests/g_path.sh", "tests/i_test.py",
                       "tests/k_mk.sh", "tests/m_assign.sh", "tests/fixtures/bad",
                       "tests/fixtures/garbage/lean-toolchain", "scripts/env.sh",
                       "scripts/home-isolate.sh"])
        if sys.platform != "darwin":
            want = [w for w in want if not w.startswith("scripts/")]
        if got != want:
            print(f"toolchain-suites selftest: FAIL (named {got}, want {want})")
            for f in found:
                print(f"  {f}")
            return 1
    print("toolchain-suites selftest: PASS")
    return 0


def main(argv):
    """Parse the arguments, run the check or the selftest, print one summary line."""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    args = list(argv)
    if args == ["--selftest"]:
        return selftest()
    if len(args) == 2 and args[0] == "--root":
        root = args[1]
    elif args:
        print(__doc__.strip().splitlines()[-2], file=sys.stderr)
        return 2
    found, summary = check(root)
    for f in found:
        print(f"could pick up elan's default: {f}")
    print(f"toolchain-suites: {'FAIL' if found else 'PASS'} ({summary})")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
