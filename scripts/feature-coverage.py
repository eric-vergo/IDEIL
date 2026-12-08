#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Checker that keeps docs/FEATURES.md (the feature by test-layer matrix) complete and honest.

Run by scripts/feature-coverage.sh (which builds `ideil-features` first and pipes its dump in) and
by scripts/docs-coverage.sh, which imports it for `load_matrix`; never shipped in the app. Python
because it is text processing over Markdown tables, Lean test sources and shell scripts with the
standard library, and the gate must run without building anything.

Input: the registry dump of `lake exe ideil-features` (LeanTests/FeatureDump.lean: commands, menu
entries, key bindings, UI config keys) on stdin or `--dump FILE`, plus the `IDEIL_*` environment
variables grepped from the sources. Checks:

  1. every registered command / menu entry / key binding / config key / env var has a row in its
     section of docs/FEATURES.md, and every row of those sections names a registered feature
     (a removed command must lose its row);
  2. every test a row names exists:
       unit / stub   `File: name prefix`  a string literal starting with the prefix in
                     LeanTests/File.lean (unit: the files ideil-test / ideil-engine-test run;
                     stub: the ones ideil-gui-test runs), or `engine: text` (unit only) found in
                     tests/engine/run.sh;
       pty           `NAME` = tests/scenarios/NAME.txt, or `test_x.py::[Class.]test_name`;
       gui script    `NAME` = tests/gui/NAME.txt or .sh, or scripts/NAME.sh, run by a runner: the
                     .sh file is one the runners (RUNNER_ROOTS: scripts/qa.sh, scripts/accept.sh,
                     scripts/gate.sh) run, directly or through the scripts they run (`reached`), and
                     the .txt step script is named in one of those files;
       real QA       free text (only backticked `scripts/*.sh` / `docs/*` paths are checked);
  3. a cell is a `; `-separated list of backticked refs, or `none`, `n.a.` / `n.a. (why)`,
     `pending (who)`; anything else is a format error.

Prints the counts (rows, covered, none, pending, per layer) and exits 1 on any error. `--suggest`
instead prints matrix rows for every registered feature with heuristically found tests (the
bootstrap of the matrix; review before pasting). `--missing` prints skeleton rows for the registered
features that have no row yet.

A unit test cited in the Unit column must also be about the row's feature: its name has to contain
(case-insensitively, plural `s` ignored) a word of the row's identifying cells (stop words and
words under three letters dropped, the command id split at its capitals), or, for a command row,
one of the key labels the Key bindings section binds to the command (whole token, so `Ctrl-R` is not
found in `Ctrl-Right`), or, on a key row, the word `keymap`. A citation that fails this is an error
unless UNIT_NAME_EXCEPTIONS lists it with a reason (a test that exercises the feature without
naming it). `--selftest` runs that rule on two in-memory rows, and the runner rule on an in-memory
tree with a planted script that no runner runs, and exits 1 on a wrong answer; it needs no dump.
"""
import os
import re
import sys
from collections import OrderedDict, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FEATURES = os.path.join(ROOT, "docs", "FEATURES.md")
LAYERS = ["unit", "stub", "pty", "gui script", "real QA"]
UNIT_FILES = {"Unit", "Engine", "Kernel", "Rt", "Interp", "SpawnClass", "LakeReuse", "LakeServerSetup",
              "SharedRuntime", "NotBuiltImports", "ProjectToolchain", "WorkerStop", "ToolchainSources",
              "KeptEngines", "ExternalProbe", "GoalsSlowTail", "WorkerPreamble"}
# SpawnClass, LakeReuse, LakeServerSetup, SharedRuntime, ProjectToolchain, WorkerStop, ToolchainSources,
# KeptEngines, ExternalProbe, GoalsSlowTail, WorkerPreamble: run by Engine; NotBuiltImports by LakeServerSetup
# the runners of the gates: a test in the gui script column must be run by one of them
RUNNER_ROOTS = ["scripts/qa.sh", "scripts/accept.sh", "scripts/gate.sh"]
SECTIONS = OrderedDict([
    ("Commands", "command"), ("Menu items", "menu"), ("Key bindings", "key"),
    ("Mouse targets", "mouse"), ("Settings and environment", "setting"), ("Behaviours", "behaviour"),
])


def join_string_gaps(text):
    """`text` with every string gap (a `\\` at the end of a line and the next line's indentation)
    joined, so a check name broken over lines for the 100-column limit reads as one string."""
    return re.sub(r"(?<!\\)((?:\\\\)*)\\\n[ \t]*", r"\1", text)


def read(p):
    """The text of the UTF-8 file `p`."""
    with open(p, encoding="utf-8") as f:
        return f.read()


# ---------------------------------------------------------------- registry

def load_registry(dump_text):
    """Parse the registry dump `dump_text` (tab-separated lines) into commands, menu entries, key
    bindings and config keys, and add the IDEIL_* environment variable names found in the sources.
    """
    reg = {"command": OrderedDict(), "menu": OrderedDict(), "key": OrderedDict(), "config": [], "env": []}
    for line in dump_text.splitlines():
        f = line.split("\t")
        if f[0] == "command":
            reg["command"][f[1]] = {"title": f[2], "flags": f[3]}
        elif f[0] == "menu":
            reg["menu"][f"{f[1]} > {f[2]}"] = {"target": f[3], "shell": f[4]}
        elif f[0] == "key":
            reg["key"][(f[1], f[2])] = {"scope": f[3], "shell": f[4]}
        elif f[0] == "config":
            reg["config"].append(f[1])
    env = set()
    for d in ["Ideil", "IdeilGui", "c"]:
        for dp, _, fs in os.walk(os.path.join(ROOT, d)):
            for fn in fs:
                if fn.endswith((".lean", ".c", ".m", ".h")):
                    env.update(re.findall(r'"(IDEIL_[A-Z0-9_]+)"', read(os.path.join(dp, fn))))
    for fn in ["Main.lean", "EngineMain.lean"]:
        p = os.path.join(ROOT, fn)
        if os.path.exists(p):
            env.update(re.findall(r'"(IDEIL_[A-Z0-9_]+)"', read(p)))
    reg["env"] = sorted(env)
    return reg


# ---------------------------------------------------------------- matrix

def strip_code(s):
    """`s` without its surrounding Markdown code-span backticks (kept as is when it has none)."""
    s = s.strip()
    m = re.fullmatch(r"(`+)\s?(.*?)\s?\1", s)
    return m.group(2) if m else s


def split_row(line):
    """The cells of a Markdown table row, split on `|` outside code spans and stripped."""
    # cells split on `|` outside code spans
    cells, cur, tick = [], "", 0
    i = 0
    body = line.strip()
    if body.startswith("|"):
        body = body[1:]
    if body.endswith("|"):
        body = body[:-1]
    while i < len(body):
        ch = body[i]
        if ch == "`":
            j = i
            while j < len(body) and body[j] == "`":
                j += 1
            n = j - i
            if tick == 0:
                tick = n
            elif tick == n:
                tick = 0
            cur += body[i:j]
            i = j
            continue
        if ch == "|" and tick == 0:
            cells.append(cur.strip())
            cur = ""
        else:
            cur += ch
        i += 1
    cells.append(cur.strip())
    return cells


def load_matrix(path):
    """Parse the feature sections of the Markdown file `path` into {section kind: [(line number,
    identifying cells, the five layer cells)]}, skipping headers and separator rows.
    """
    rows = defaultdict(list)  # section kind -> [(lineno, id cells, layer cells)]
    kind = None
    for n, line in enumerate(read(path).splitlines(), 1):
        if line.startswith("## "):
            title = line[3:].strip()
            kind = next((k for s, k in SECTIONS.items() if title.startswith(s)), None)
            continue
        if kind is None or not line.startswith("|"):
            continue
        cells = split_row(line)
        if len(cells) < 6 or set(cells[0]) <= set("-: ") or cells[-5:] == LAYERS:
            continue
        rows[kind].append((n, cells[:-5], cells[-5:]))
    return rows


STOP_WORDS = {"the", "and", "for", "with", "lean", "env"}  # grammar words and the menu prefix `Lean:`

# (first 40 characters of the row's first cell, cited unit name) -> why the name does not say it
UNIT_NAME_EXCEPTIONS = {
    ("toggleSidebar", "hidden at 80 columns"): "the check presses Ctrl-B at 80 columns: the sidebar refuses",
    ("Ctrl-B", "hidden at 80 columns"): "the same check",
    ("toggleInfoview", "auto-show does not come back"): "F9 hides the infoview, which stays hidden",
    ("F9", "auto-show does not come back"): "the same check",
    ("hover", "an unanswered request keeps the slot"): "the slot is the hover request's",
    ("completion", "answer opens the popup"): "the popup is the completion popup",
    ("gitRefresh", "status on a temp repo"): "Git: Refresh reads this status",
    ("Ctrl-`", "Ctrl-"): "a prefix of a check whose name goes on with the backtick",
    ("IDEIL_FAULT", "a worker without hello is reported (label)"): "the fault the check injects",
    ("IDEIL_FAULT_HANG_MS", "a worker without hello is reported (label)"): "the fault the check injects",
    ("Scheduling classes: builds the user star", "SpawnClass: a child spawned"):
        "spawns children in each scheduling class",
    ("Control files read before trust (a FIFO,", "find?:"): "the toolchain lookup that reads those files",
    ("A stopped file is never shown as checked", "worker stop: imports that do not build"):
        "the stopped worker of that name",
    ("The cursor line's outline on the text's ", "dirFg?"): "the folder colour of its changes",
}


def name_words(text):
    """The lower-case words of `text` worth matching: the identifier split at its capitals, plural
    `s` dropped, stop words and words under three letters left out."""
    text = re.sub(r"([a-z])([A-Z])", r"\1 \2", text)
    ws = (re.sub(r"s$", "", w.lower()) for w in re.findall(r"[A-Za-z0-9]+", text))
    return {w for w in ws if len(w) >= 3 and w not in STOP_WORDS}


def unit_name_error(kind, ids, name, keys_of):
    """None if the unit test name `name` names the feature of the row (`kind`, identifying cells
    `ids`; `keys_of` maps a command id to the key labels bound to it), else the reason it does not.
    """
    low = name.lower().strip()
    cells = [strip_code(i) for i in ids]
    if (cells[0][:40], name.strip()) in UNIT_NAME_EXCEPTIONS:
        return None
    words = set()
    for c in (cells[1:] if kind == "key" else cells):
        words |= name_words(c)
    keys = [k.lower() for c in cells for k in keys_of.get(c, [])]
    if kind == "key":
        keys += [cells[0].lower(), "keymap"]
    if any(w in low for w in words) or \
            any(re.search(r"(?<![a-z0-9])" + re.escape(k) + r"(?![a-z0-9])", low) for k in keys):
        return None
    return f"unit test {name!r} names none of the row's words ({', '.join(sorted(words)) or 'none'}) " \
           f"or keys ({', '.join(keys) or 'none'})"


def reached(roots, read_file, exists):
    """The files the runners `roots` run, directly or through the files they run, roots included: in
    each reached file, every `scripts/...` or `tests/...` path of a .sh, .py or .mjs file, and every
    bare `NAME.sh` that lies in the same folder. `read_file(path)` gives a file's text, `exists(path)`
    whether it is there (paths relative to the checkout)."""
    seen, todo = set(), list(roots)
    while todo:
        p = todo.pop()
        if p in seen or not exists(p):
            continue
        seen.add(p)
        text = read_file(p)
        todo += re.findall(r"((?:scripts|tests)/[A-Za-z0-9_./-]+\.(?:sh|py|mjs))", text)
        for name in re.findall(r"[\"/ ]([A-Za-z0-9_-]+\.sh)\b", text):
            q = os.path.join(os.path.dirname(p), name)
            if exists(q):
                todo.append(q)
    return seen


def unrun_error(path, ref, runs, runner_text):
    """None if the gui script `path` (tests/gui/NAME.txt or .sh, scripts/NAME.sh; `ref` is NAME) is
    run by a runner, else the error text: a .sh file must be in `runs` (`reached`), a .txt step
    script must be named in `runner_text` (the text of those files)."""
    if path.endswith(".txt"):
        return None if ref in runner_text else \
            f"{path} is run by no runner (named in no file that {', '.join(RUNNER_ROOTS)} run)"
    return None if path in runs else f"{path} is run by no runner ({', '.join(RUNNER_ROOTS)} or a script they run)"


def selftest():
    """Run `unit_name_error` on two in-memory rows (a related citation, an unrelated one), and the
    runner rule on an in-memory tree (a runner that runs one script, which runs a second beside it; a
    third that nothing runs, and a step script nothing names, must be refused); 1 if it answers
    wrongly, else 0."""
    g = os.path.join("tests", "gui")  # the stand-in files' folder (they exist only in memory)
    tree = {"scripts/qa.sh": f"bash {g}/run_a.sh\n", f"{g}/run_a.sh": 'bash "$here/run_b.sh" flow_a\n',
            f"{g}/run_b.sh": "", f"{g}/planted.sh": "", "scripts/accept.sh": "", "scripts/gate.sh": ""}
    runs = reached(RUNNER_ROOTS, tree.get, lambda p: p in tree)
    text = "".join(tree[p] for p in runs)
    plant = [unrun_error(f"{g}/run_a.sh", "run_a", runs, text), unrun_error(f"{g}/run_b.sh", "run_b", runs, text),
             unrun_error(f"{g}/flow_a.txt", "flow_a", runs, text) is None,
             unrun_error(f"{g}/planted.sh", "planted", runs, text) is not None,
             unrun_error(f"{g}/flow_z.txt", "flow_z", runs, text) is not None]
    if plant != [None, None, True, True, True]:
        print(f"selftest: FAIL (runner rule: {plant!r})")
        return 1
    keys_of = {"quit": ["Ctrl-Q"]}
    ids = ["`quit`", "Quit"]
    good = unit_name_error("command", ids, "quit: with unsaved changes the first Ctrl-Q asks", keys_of)
    bad = unit_name_error("command", ids, "replace in files: the confirm dialog opens (", keys_of)
    near = unit_name_error("command", ["`restartEngine`", "Lean: Restart Engine"],
                           "motion: Ctrl-Right moves a word", {"restartEngine": ["Ctrl-R"]})
    if good is None and bad is not None and near is not None:
        print("selftest: PASS")
        return 0
    print(f"selftest: FAIL (related {good!r}, unrelated {bad!r}, key prefix {near!r})")
    return 1


def split_refs(cell):
    """`; `-separated tokens, code spans kept whole."""
    toks, cur, tick = [], "", 0
    i = 0
    while i < len(cell):
        ch = cell[i]
        if ch == "`":
            j = i
            while j < len(cell) and cell[j] == "`":
                j += 1
            n = j - i
            tick = n if tick == 0 else (0 if tick == n else tick)
            cur += cell[i:j]
            i = j
            continue
        if ch == ";" and tick == 0:
            toks.append(cur.strip())
            cur = ""
        else:
            cur += ch
        i += 1
    if cur.strip():
        toks.append(cur.strip())
    return toks


class Tests:
    def __init__(self):
        """Read every file the references can name: the LeanTests sources, tests/engine/run.sh, the
        gui runner scripts and step files, and the tests/pty modules.
        """
        self.lean = {}
        d = os.path.join(ROOT, "LeanTests")
        for fn in os.listdir(d):
            if fn.endswith(".lean"):
                self.lean[fn[:-5]] = join_string_gaps(read(os.path.join(d, fn)))
        self.engine = read(os.path.join(ROOT, "tests", "engine", "run.sh"))
        # the files the runners run, and their text (for the stricter checks)
        self.runs = reached(RUNNER_ROOTS, lambda p: read(os.path.join(ROOT, p)),
                            lambda p: os.path.isfile(os.path.join(ROOT, p)))
        self.runners = "".join(read(os.path.join(ROOT, f)) + "\n" for f in sorted(self.runs))
        self.guitext = {}
        gd = os.path.join(ROOT, "tests", "gui")
        for fn in os.listdir(gd):
            if fn.endswith(".txt"):
                self.guitext[fn[:-4]] = read(os.path.join(gd, fn))
        self.pyfiles = {}
        pd = os.path.join(ROOT, "tests", "pty")
        for fn in os.listdir(pd):
            if fn.startswith("test_") and fn.endswith(".py"):
                self.pyfiles[fn] = read(os.path.join(pd, fn))

    def lean_ok(self, ref, layer):
        """None if `ref` (`File: name prefix`) names a check in LeanTests/<File>.lean that the given
        `layer` (unit or stub) runs, else the error text.
        """
        m = re.fullmatch(r"([A-Za-z0-9]+): (.+)", ref)
        if not m:
            return f"not `File: name prefix`: {ref}"
        f, prefix = m.group(1), m.group(2)
        if f not in self.lean:
            return f"no LeanTests/{f}.lean"
        if layer == "unit" and f not in UNIT_FILES:
            return f"LeanTests/{f}.lean is not run by ideil-test / ideil-engine-test (put it under stub)"
        if layer == "stub" and f in UNIT_FILES:
            return f"LeanTests/{f}.lean is run by ideil-test (put it under unit)"
        if ('"' + prefix) not in self.lean[f]:
            return f"no check named `{prefix}…` in LeanTests/{f}.lean"
        return None

    def check(self, layer, ref):
        """None if the test reference `ref` exists for `layer`, else the error text."""
        if layer in ("unit", "stub"):
            if layer == "unit" and ref.startswith("engine: "):
                return None if ref[8:] in self.engine else f"`{ref[8:]}` not in tests/engine/run.sh"
            return self.lean_ok(ref, layer)
        if layer == "pty":
            if "::" in ref:
                f, t = ref.split("::", 1)
                if f not in self.pyfiles:
                    return f"no tests/pty/{f}"
                meth = t.split(".")[-1]
                return None if re.search(rf"def {re.escape(meth)}\(", self.pyfiles[f]) else f"no {meth} in tests/pty/{f}"
            return None if os.path.exists(os.path.join(ROOT, "tests", "scenarios", ref + ".txt")) \
                else f"no tests/scenarios/{ref}.txt"
        if layer == "gui script":
            for p in [("tests", "gui", ref + ".txt"), ("tests", "gui", ref + ".sh"), ("scripts", ref + ".sh")]:
                if os.path.exists(os.path.join(ROOT, *p)):
                    # a test that no runner runs tests nothing
                    return unrun_error("/".join(p), ref, self.runs, self.runners)
            return f"no tests/gui/{ref}.txt|.sh or scripts/{ref}.sh"
        if layer == "real QA":
            if re.fullmatch(r"(scripts|docs|tests)/\S+", ref):
                return None if os.path.exists(os.path.join(ROOT, ref)) else f"no {ref}"
            return None
        return "unknown layer"


PLAIN = re.compile(r"none|n\.a\.( \(.*\))?|pending \(.*\)")


def asserting(tests, ref):
    """A gui step script asserts when it has `expect` steps or its runner checks something after it
    (a trace grep / png probe / file check naming the script's shots or the script)."""
    t = tests.guitext.get(ref)
    if t is None:
        return True  # a .sh runner: its own checks
    if re.search(r"^\s*expect\b", t, re.M):
        return True
    shots = re.findall(r"^\s*shot\s+(\S+?)(?:\.png)?\s*$", t, re.M)
    return any(re.search(re.escape(sh) + r"\.png", tests.runners) and "png_probe" in tests.runners for sh in shots) or \
        bool(re.search(r"FAIL \(" + re.escape(ref) + r"[:)]", tests.runners))


WEAK = []


def check_cells(tests, kind, n, cells, errors, ids=(), keys_of=None):
    """-> 'covered' | 'pending' | 'none', per-layer bools."""
    has = {}
    # a backticked `@name` in the feature's text must be addressed by a cited gui step script
    want = [w for w in re.findall(r"`@([^`\s]+)`", " ".join(ids)) if w != "name"]
    scripts = [strip_code(t) for t in split_refs(cells[3]) if t.startswith("`") and strip_code(t) in tests.guitext]
    for w in want:  # some cited step script must press / move at that target
        if not any("@" + w in tests.guitext[r] for r in scripts):
            errors.append(f"FEATURES.md:{n}: gui script: no cited step script addresses @{w} ({', '.join(scripts) or 'none cited'})")
    for ref in scripts:
        if not asserting(tests, ref):
            WEAK.append((n, ref))
    pending = False
    for layer, cell in zip(LAYERS, cells):
        refs = 0
        for tok in split_refs(cell):
            if tok.startswith("`"):
                ref = strip_code(tok)
                err = tests.check(layer, ref)
                if not err and layer == "unit" and not ref.startswith("engine: ") and ids:
                    err = unit_name_error(kind, ids, ref.split(": ", 1)[1], keys_of or {})
                if err:
                    errors.append(f"FEATURES.md:{n}: {layer}: {err}")
                else:
                    refs += 1
            elif PLAIN.fullmatch(tok):
                pending = pending or tok.startswith("pending")
            elif layer == "real QA":
                pass
            else:
                errors.append(f"FEATURES.md:{n}: {layer}: bad cell token {tok!r} (refs go in backticks)")
        has[layer] = refs > 0
    covered = any(has[l] for l in LAYERS[:4])
    # a row whose four test cells all say `n.a.` has a written reason (not a gap)
    na = all(c.strip().startswith("n.a.") for c in cells[:4])
    return ("covered" if covered else "pending" if pending else "na" if na else "none"), has


def check_matrix(reg, rows):
    """Compare the matrix `rows` with the registry `reg` in both directions and check every test
    reference; returns (error strings, per-section statistics).
    """
    tests = Tests()
    errors = []
    # completeness, both ways
    want = {
        "command": set(reg["command"]),
        "menu": set(reg["menu"]),
        "key": set(reg["key"]),
        "setting": set(f"config:{k}" for k in reg["config"]) | set(f"env:{e}" for e in reg["env"]),
    }
    got = defaultdict(dict)
    for kind, rs in rows.items():
        for n, ids, _ in rs:
            if kind == "command":
                key = strip_code(ids[0])
            elif kind == "menu":
                key = strip_code(ids[0])
                cmd = strip_code(ids[1]) if len(ids) > 1 else ""
                tgt = reg["menu"].get(key, {}).get("target")
                if tgt is not None and cmd != tgt:
                    errors.append(f"FEATURES.md:{n}: menu row {key!r} names `{cmd}`, the menu runs `{tgt}`")
            elif kind == "key":
                key = (strip_code(ids[0]), strip_code(ids[1]) if len(ids) > 1 else "")
            elif kind == "setting":
                key = f"{strip_code(ids[1]) if len(ids) > 1 else ''}:{strip_code(ids[0])}"
            else:
                key = (n,)
            if key in got[kind]:
                errors.append(f"FEATURES.md:{n}: duplicate row {key!r} (also line {got[kind][key]})")
            got[kind][key] = n
    for kind, keys in want.items():
        for k in sorted(keys, key=str):
            if k not in got[kind]:
                errors.append(f"missing row in FEATURES.md ({kind}): {k!r}")
        for k, n in got[kind].items():
            if kind == "setting" and not (k.startswith("config:") or k.startswith("env:")):
                continue  # config files and other documented settings
            if k not in keys:
                errors.append(f"FEATURES.md:{n}: row {k!r} names no registered {kind}")
    # tests
    stats = OrderedDict()
    keys_of = defaultdict(list)  # command id -> the key labels bound to it
    for _, ids, _ in rows.get("key", []):
        if len(ids) > 1:
            keys_of[strip_code(ids[1])].append(strip_code(ids[0]))
    for kind, rs in rows.items():
        st = {"rows": 0, "covered": 0, "none": 0, "na": 0, "pending": 0, **{l: 0 for l in LAYERS}}
        for n, ids, cells in rs:
            status, has = check_cells(tests, kind, n, cells, errors, ids, keys_of)
            st["rows"] += 1
            st[status] += 1
            for l in LAYERS:
                st[l] += has[l]
        stats[kind] = st
    return errors, stats


# ---------------------------------------------------------------- suggest

def harness_tokens(label):
    """Key label -> the tests/pty harness / gui script key names it is typed as (a sequence)."""
    special = {"Esc b": ["A-b"], "Esc f": ["A-f"], "Alt-Shift-F": ["A-F"], "Alt-D": ["A-d"]}
    if label in special:
        return special[label]
    seq = []
    for part in label.split(" "):
        mods, key = part.split("-")[:-1], part.split("-")[-1]
        if part.endswith("--"):
            mods, key = part[:-2].split("-"), "Minus"
        pre = ""
        for m in mods:
            pre += {"Ctrl": "C-", "Shift": "S-", "Alt": "A-"}.get(m, "")
        key = {"Backspace": "BS", "Delete": "Del", "`": "Grave", "/": "Slash", "\\": "Backslash",
               "=": "Equal", "0": "0"}.get(key, key)
        if pre.startswith("C-") and len(key) == 1 and key.isalpha() and "S-" not in pre:
            key = key.lower()
        seq.append(pre + key)
    return seq


def scan_lean_checks(tests):
    """[(file, prefix, block text)] in source order."""
    out = []
    pat = re.compile(r'\b(?:check|chk|ck)\w*\s+(?:r\s+)?(?:s!)?"([^"\n]*)"?')
    for f, txt in tests.lean.items():
        last = 0
        for m in pat.finditer(txt):
            name = m.group(1).split("{")[0].rstrip(" (:,`")
            if "`" in name:
                name = name.split("`")[0].rstrip(" (:,")
            if len(name) < 6 or "|" in name:
                last = m.end()
                continue
            out.append((f, name, txt[last:m.end()]))
            last = m.end()
    return out


CMD_PATS = [re.compile(p) for p in [
    r"Command\.(?:run\s+)?\(?\.?([a-zA-Z][a-zA-Z0-9]*)\b", r"\.command\s+\.([a-zA-Z][a-zA-Z0-9]*)\b",
    r"\bcmd\s+[a-z0-9_']+\s+\.([a-zA-Z][a-zA-Z0-9]*)\b", r"\(\.([a-zA-Z][a-zA-Z0-9]*)\s*:\s*Command\)",
    r"\bmenuId\s+\.([a-zA-Z][a-zA-Z0-9]*)\b", r"\bidOf\s+\.([a-zA-Z][a-zA-Z0-9]*)\b"]]


def cmd_refs_in(block, keys):
    """The command keys from `keys` that appear in the last 40 lines of the source text `block`."""
    found = set()
    # only the last 40 lines before the check (arrange, act, assert)
    for line in block.splitlines()[-40:]:
        for p in CMD_PATS:
            for k in p.findall(line):
                if k in keys and k not in ("run", "all", "title", "key", "ofKey"):
                    found.add(k)
    return found


def suggest(reg):
    """Print matrix rows for every registered command, menu entry and key binding, with the tests
    found by heuristics (the bootstrap of the matrix).
    """
    tests = Tests()
    checks = scan_lean_checks(tests)
    keys = set(reg["command"])
    by_cmd = defaultdict(lambda: {"unit": [], "stub": []})
    for f, name, block in checks:
        layer = "unit" if f in UNIT_FILES else "stub"
        hits = cmd_refs_in(block, keys)
        for k, info in reg["command"].items():
            if info["title"] in name and len(info["title"]) > 5:
                hits.add(k)
        for k in hits:
            lst = by_cmd[k][layer]
            ref = f"{f}: {name}"
            if ref not in lst:
                lst.append(ref)
    # scenarios / gui scripts
    scen = {}
    sd = os.path.join(ROOT, "tests", "scenarios")
    for fn in sorted(os.listdir(sd)):
        if fn.endswith(".txt"):
            scen[fn[:-4]] = read(os.path.join(sd, fn))
    guis = {}
    gd = os.path.join(ROOT, "tests", "gui")
    for fn in sorted(os.listdir(gd)):
        if fn.endswith(".txt"):
            guis[fn[:-4]] = read(os.path.join(gd, fn))

    def typed(text, seq):
        """Whether the scenario text types the key sequence `seq` (consecutive `key` or `type`
        steps).
        """
        steps = []
        for line in text.splitlines():
            if line.startswith("key "):
                steps += line[4:].split()
            elif line.startswith("type "):
                steps += [t for t in re.findall(r"<([^<>]+)>|(.)", line[5:]) for t in [t[0] or t[1]]]
        for i in range(len(steps) - len(seq) + 1):
            if steps[i:i + len(seq)] == seq:
                return True
        return False

    key_pty, key_gui = defaultdict(list), defaultdict(list)
    for (label, cmd) in reg["key"]:
        seq = harness_tokens(label)
        for n, t in scen.items():
            if typed(t, seq):
                key_pty[(label, cmd)].append(n)
        for n, t in guis.items():
            if not n.endswith("_mouse") and typed(t, seq):
                key_gui[(label, cmd)].append(n)
    menu_gui = defaultdict(list)
    for n, t in guis.items():
        for line in t.splitlines():
            m = re.match(r"menu (\S+) (.+)$", line.strip())
            if m:
                k = f"{m.group(1)} > {m.group(2).strip()}"
                if n not in menu_gui[k]:
                    menu_gui[k].append(n)
    cmd_pty, cmd_gui = defaultdict(list), defaultdict(list)
    for (label, cmd), ns in key_pty.items():
        for n in ns:
            if n not in cmd_pty[cmd]:
                cmd_pty[cmd].append(n)
    for (label, cmd), ns in key_gui.items():
        for n in ns:
            if n not in cmd_gui[cmd]:
                cmd_gui[cmd].append(n)
    for k, ns in menu_gui.items():
        tgt = reg["menu"].get(k, {}).get("target")
        if tgt:
            for n in ns:
                if n not in cmd_gui[tgt]:
                    cmd_gui[tgt].append(n)
    for cmd, info in reg["command"].items():
        t = info["title"]
        for n, txt in scen.items():
            if re.search(r"^type .*" + re.escape(t[:max(8, len(t) // 2)].lower()), txt, re.M | re.I):
                if n not in cmd_pty[cmd]:
                    cmd_pty[cmd].append(n)

    def cell(refs, k=3):
        """A matrix cell for the first `k` references in `refs` (backticked, `; `-separated), or
        `none`.
        """
        return "; ".join(f"`{r}`" for r in refs[:k]) if refs else "none"

    print("## Commands\n")
    print("| Command | Title | " + " | ".join(LAYERS) + " |")
    print("|---|---|---|---|---|---|---|")
    for k, info in reg["command"].items():
        print(f"| `{k}` | {info['title']} | {cell(by_cmd[k]['unit'], 2)} | {cell(by_cmd[k]['stub'])} | "
              f"{cell(cmd_pty[k])} | {cell(cmd_gui[k])} | none |")
    print("\n## Menu items\n")
    print("| Menu item | Command | " + " | ".join(LAYERS) + " |")
    print("|---|---|---|---|---|---|---|")
    for k, info in reg["menu"].items():
        print(f"| {k} | `{info['target']}` | none | none | none | {cell(menu_gui[k])} | none |")
    print("\n## Key bindings\n")
    print("| Key | Command | " + " | ".join(LAYERS) + " |")
    print("|---|---|---|---|---|---|---|")
    for (label, cmd), info in reg["key"].items():
        lab = f"`` {label} ``" if "`" in label else f"`{label}`"
        print(f"| {lab} | `{cmd}` | none | none | {cell(key_pty[(label, cmd)])} | "
              f"{cell(key_gui[(label, cmd)])} | none |")


def missing(reg, rows):
    """Print one `missing row` line for each registered feature that has no row in the matrix
    `rows`.
    """
    errors, _ = check_matrix(reg, rows)
    for e in errors:
        if e.startswith("missing row"):
            print(e)


def main():
    """Command-line entry: read the registry dump, then check the matrix, or with `--suggest` or
    `--missing` print rows; returns the exit status (1 on any error).
    """
    args = sys.argv[1:]
    if "--selftest" in args:
        return selftest()
    dump = None
    if "--dump" in args:
        dump = read(args[args.index("--dump") + 1])
    else:
        dump = sys.stdin.read()
    reg = load_registry(dump)
    if "--suggest" in args:
        suggest(reg)
        return 0
    rows = load_matrix(FEATURES)
    if "--missing" in args:
        missing(reg, rows)
        return 0
    errors, stats = check_matrix(reg, rows)
    tot = defaultdict(int)
    for kind, st in stats.items():
        print(f"{kind:8} rows {st['rows']:4}  covered {st['covered']:4}  none {st['none']:4}  n.a. {st['na']:3}  pending {st['pending']:3}  "
              + "  ".join(f"{l} {st[l]}" for l in LAYERS))
        for k, v in st.items():
            tot[k] += v
    print(f"{'total':8} rows {tot['rows']:4}  covered {tot['covered']:4}  none {tot['none']:4}  n.a. {tot['na']:3}  pending {tot['pending']:3}  "
          + "  ".join(f"{l} {tot[l]}" for l in LAYERS))
    print(f"registry: {len(reg['command'])} commands, {len(reg['menu'])} menu entries, {len(reg['key'])} key bindings, "
          f"{len(reg['config'])} config keys, {len(reg['env'])} env vars")
    weak_rows = sorted(set(n for n, _ in WEAK))
    print(f"gui refs without an assertion (shots only): {len(WEAK)} refs on {len(weak_rows)} rows"
          + (" (--weak lists them)" if WEAK and "--weak" not in sys.argv else ""))
    if "--weak" in sys.argv:
        for n, r in WEAK:
            print(f"WEAK FEATURES.md:{n}: {r}")
    for e in errors:
        print("ERROR " + e)
    if errors:
        print(f"feature-coverage: FAIL ({len(errors)} errors)")
        return 1
    print("feature-coverage: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
