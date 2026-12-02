#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The API reference's generator and gate: one manual page per production module, so that a new,
# renamed or removed module or public declaration cannot be missing from the manual.
#
#   bash scripts/api-coverage.sh            regenerate into a scratch directory and fail on any
#                                           difference with the committed pages (stage `api` of
#                                           scripts/qa.sh); print the allow-list
#   bash scripts/api-coverage.sh --update   write the pages (manual/Manual/Api.lean and
#                                           manual/Manual/Api/), then check as above
#   bash scripts/api-coverage.sh --strict   as the check, and also fail while the allow-list
#                                           (manual/api-allow.txt) has an entry left
#
# Input: `lake exe ideil-doc-check --tsv` over the production modules (Ideil.lean, Ideil/,
# IdeilGui.lean, IdeilGui/, Main.lean, EngineMain.lean: every public declaration with its kind,
# its line and whether it is documented; "public" as docs/STYLE.md "Docstrings" defines it), the
# layer table scripts/layers.txt (the pages are grouped by layer, read with scripts/layer_check.py),
# the module docstrings in the sources (the one-line summaries of the index pages are their
# `# Title`s), the Architecture chapters (manual/Manual/Architecture/*.lean: a chapter that names a
# module in backticks covers it, as scripts/docs-coverage.sh reads it; the module's page links
# back to it), the allow-list manual/api-allow.txt, the `--help` text of the three programs, and
# the index of the theorems about each module, manual/proved.tsv (written by
# scripts/proofs-check.sh --update; a module with theorems gets a line linking the manual's chapter
# Proved Properties).
# Output: manual/Manual/Api.lean (the part page: the layers), manual/Manual/Api/Layer/<Layer>.lean
# (one index page per layer: its modules with their summaries), manual/Manual/Api/<module path>.lean
# (one page per importable module: `{apiModule}`, then `{apiDecl}` per public declaration in source
# order, types first, then the other definitions; fields and constructors are shown inside their
# type's block), manual/Manual/Api/Program/<name>.lean (the executables' roots `Main`,
# `EngineMain`, `IdeilGui.Main` and the product's `ProductMain`, `IdeilGui.ProductMain`, which the manual
# cannot import because each defines `main`: their
# usage text, their module docstring and their declarations' docstrings, copied from the source).
# Every page is generated: it says so in its header and is never edited by hand.
# The allow-list: one line per group of files, `<group> <selector>...` (a file, a directory
# ending in /, a glob with * within a segment and ** across), for the modules that may still lack
# docstrings. Their declarations are written `{apiDecl … +pending}`: the page shows the gap instead
# of failing the docs build. A line is deleted when its files are documented; regenerating then drops
# `pending` and a gap fails scripts/docs-build.sh. A file both on the allow-list and in
# scripts/style-enforced.txt fails the gate (enforced means documented: the entry must go). Every
# other module (the enforced directories) must be fully documented: this gate fails on an
# undocumented declaration there too.
# Environment: LAKE (default "${ELAN_HOME:-$HOME/.elan}/bin/lake"). Writes only its scratch directory (mktemp) unless
# --update, so several worktrees may run it at once.
# Exit status: 0 when the pages are current (and, with --strict, the allow-list is empty), 1 on a
# difference or a failure, 2 on a bad option.
# Shell, not Lean: it chains lake, the doc-check dump and the built programs' --help into an
# embedded python3 that writes Verso source text, like scripts/docs-reference.sh.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
lake="${LAKE:-${ELAN_HOME:-$HOME/.elan}/bin/lake}"
update=0; strict=0
for a in "$@"; do
  case "$a" in
    --update) update=1 ;;
    --strict) strict=1 ;;
    -h|--help) sed -n '4,15p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--update] [--strict]" >&2; exit 2 ;;
  esac
done
scratch="$(mktemp -d /tmp/ideil-api.XXXXXX)"
trap 'rm -rf "$scratch"' EXIT

# the modules' environment (doc-check reads the .olean files) and the three programs
if ! "$lake" build --wfail Ideil IdeilGui ideil ideil-engine ideil-gui ideil-gui-metal ideil-product ideil-gui-product ideil-doc-check >"$scratch/build.log" 2>&1; then
  tail -20 "$scratch/build.log"; echo "api-coverage: FAIL (build)"; exit 1
fi
if ! "$lake" exe ideil-doc-check --tsv Ideil.lean Ideil/ IdeilGui.lean IdeilGui/ Main.lean ProductMain.lean EngineMain.lean \
     >"$scratch/decls.tsv" 2>"$scratch/doccheck.err"; then
  cat "$scratch/doccheck.err"; echo "api-coverage: FAIL (ideil-doc-check --tsv)"; exit 1
fi
if grep -q . "$scratch/doccheck.err"; then cat "$scratch/doccheck.err"; echo "api-coverage: FAIL (ideil-doc-check)"; exit 1; fi
for p in ideil ideil-engine ideil-gui ideil-gui-metal ideil-product ideil-gui-product; do
  IDEIL_CONFIG=off IDEIL_RECENT=off IDEIL_SESSION=off ./.lake/build/bin/$p --help >"$scratch/help-$p.txt" 2>/dev/null \
    || { echo "api-coverage: FAIL ($p --help)"; exit 1; }
done

mkdir -p "$scratch/out"
python3 -I - "$scratch" <<'PY' || { echo "api-coverage: FAIL (generator)"; exit 1; }
import collections, importlib.util, os, re, sys

scratch = sys.argv[1]
OUT = os.path.join(scratch, "out")
spec = importlib.util.spec_from_file_location("lc", os.path.join("scripts", "layer_check.py"))
lc = importlib.util.module_from_spec(spec); spec.loader.exec_module(lc)

HEADER = """/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
"""
NOTE = ("-- GENERATED by `bash scripts/api-coverage.sh --update` from `lake exe ideil-doc-check --tsv`,\n"
        "-- scripts/layers.txt and the sources. Do not edit: regenerate.\n")
ROOTS = {"Main": "ideil", "EngineMain": "ideil-engine", "IdeilGui.Main": "ideil-gui",
         "IdeilGui.MetalMain": "ideil-gui-metal",
         "ProductMain": "ideil-product", "IdeilGui.ProductMain": "ideil-gui-product"}
ROOT_TITLES = {"ideil": "the terminal editor (test build)", "ideil-engine": "the engine and its worker",
               "ideil-gui": "the macOS app (test build)",
               "ideil-gui-metal": "the macOS app on Metal (test build)", "ideil-product": "the terminal editor",
               "ideil-gui-product": "the macOS app"}
TYPES = ("inductive", "structure", "class")

# ---------------------------------------------------------------- inputs
rows, seen = [], set()
for line in open(os.path.join(scratch, "decls.tsv"), encoding="utf-8").read().splitlines()[1:]:
    f = line.split("\t")
    # `git ls-files` lists a file with a merge conflict once per stage: one row per declaration
    if len(f) == 7 and (f[0], f[3]) not in seen:
        seen.add((f[0], f[3]))
        rows.append({"file": f[0], "line": int(f[1]), "module": f[2], "name": f[3], "kind": f[4],
                     "doc": f[5] == "yes"})

def module_of(path):
    return path[:-5].replace("/", ".")

files = []
for top in ("Ideil", "IdeilGui"):
    for dp, _, fs in os.walk(top):
        files += [os.path.join(dp, x) for x in fs if x.endswith(".lean")]
files += [f for f in ("Ideil.lean", "IdeilGui.lean", "Main.lean", "ProductMain.lean", "EngineMain.lean")
          if os.path.exists(f)]
tracked = set(os.popen("git ls-files -- '*.lean'").read().split())
files = sorted(f for f in files if f in tracked)
modules = [module_of(f) for f in files]

table = lc.parse_table(open(os.path.join("scripts", "layers.txt"), encoding="utf-8").read())
layer_of, unassigned, _ = lc.assign(table, modules)
if unassigned:
    sys.exit(f"api-coverage: modules without a layer in scripts/layers.txt: {unassigned}")
layer_desc = {}
for line in open(os.path.join("scripts", "layers.txt"), encoding="utf-8"):
    m = re.match(r"layer\s+(\w+)\s*:[^#]*#\s*(.*)$", line)
    if m:
        layer_desc[m.group(1)] = m.group(2).strip()
layers = list(layer_desc)

def glob_match(p, s):
    if not p:
        return not s
    if p.startswith("**"):
        return any(glob_match(p[2:], s[i:]) for i in range(len(s) + 1))
    if p[0] == "*":
        seg = len(s.split("/", 1)[0])
        return any(glob_match(p[1:], s[i:]) for i in range(seg + 1))
    return bool(s) and p[0] == s[0] and glob_match(p[1:], s[1:])

def under(entry, f):
    return f.startswith(entry) if entry.endswith("/") else glob_match(entry, f)

allow = []
for line in open(os.path.join("manual", "api-allow.txt"), encoding="utf-8"):
    line = line.split("#", 1)[0].split()
    if line:
        allow.append((line[0], line[1:]))
def allowed_by(f):
    return [pkg for pkg, entries in allow if any(under(e, f) for e in entries)]

# a file the style gate enforces (scripts/style-enforced.txt) is documented: it has no place here
enforced = [l.split("#", 1)[0].strip() for l in open(os.path.join("scripts", "style-enforced.txt"), encoding="utf-8")]
enforced = [e for e in enforced if e]
stale_allow = [(f, allowed_by(f)) for f in files
               if allowed_by(f) and any(under(e, f) for e in enforced)]

# module docstrings and architecture chapters
def module_doc(path):
    text = open(path, encoding="utf-8").read()
    m = re.search(r"/-!(.*?)-/", text, re.S)
    return m.group(1).strip("\n") if m else ""

sc_spec = importlib.util.spec_from_file_location("sc", os.path.join("scripts", "style-check.py"))
sc = importlib.util.module_from_spec(sc_spec); sc_spec.loader.exec_module(sc)

def untick(s):
    """A summary without internal ticket references (the titles of modules whose style pass has
    not run yet still carry some): a parenthesis holding one goes, then any one left."""
    s = re.sub(r"\s*\([^()]*\)", lambda m: "" if sc.TICKET.search(m.group(0)) or
               sc.TICKET_BARE.search(m.group(0).strip()[1:]) else m.group(0), s)
    s = sc.TICKET.sub("", s)
    return re.sub(r"\s+", " ", s).strip(" ,;:-")

def summary(path):
    for l in module_doc(path).splitlines():
        if l.startswith("# "):
            return untick(l[2:].strip())
    return ""

arch = {}
adir = os.path.join("manual", "Manual", "Architecture")
for f in sorted(os.listdir(adir)):
    if f.endswith(".lean"):
        t = open(os.path.join(adir, f), encoding="utf-8").read()
        title = re.search(r'#doc \(Manual\) "([^"]*)"', t)
        tag = re.search(r'tag := "([^"]*)"', t)
        if title and tag:
            arch[f] = (tag.group(1), title.group(1), t)
def chapters_of(mod):
    hits = [(tag, title) for f, (tag, title, t) in arch.items() if f"`{mod}`" in t]
    specific = [h for h in hits if h[0] != "arch-overview"]
    return specific or hits

# ---------------------------------------------------------------- text helpers
def esc(s):
    """Verso text: backtick spans kept, the markup characters escaped elsewhere."""
    parts = s.split("`")
    for i in range(0, len(parts), 2):
        parts[i] = re.sub(r"([\\*_{}\[\]#<>!|~^])", r"\\\1", parts[i])
    return "`".join(parts) if len(parts) % 2 == 1 else s.replace("`", "'")

def ident(name):
    comps = name.split(".")
    ok = re.compile(r"^[A-Za-z_Ͱ-Ͽἀ-῿][A-Za-z0-9_'!?₀-ₜͰ-Ͽ]*$")
    return ".".join(c if ok.match(c) else f"«{c}»" for c in comps)

def doc_header(imports, title, tag, short, deep=False):
    out = HEADER + "import VersoManual\nimport Manual.Meta\nimport Manual.ApiMeta\n"
    out += "".join(f"import {i}\n" for i in imports)
    out += "\n" + NOTE + "\nopen Verso.Genre Manual\nopen IdeilManual\n\n"
    if deep:
        out += "set_option maxRecDepth 32768\n\n"
    out += f'#doc (Manual) "{title}" =>\n%%%\ntag := "{tag}"\nshortTitle := "{short}"\n%%%\n\n'
    return out

def split_point(l, limit=100):
    """The last space at or before column `limit` outside backticks and brackets."""
    tick, depth, best = False, 0, None
    for i, c in enumerate(l):
        if c == "`":
            tick = not tick
        elif not tick and c in "[{(":
            depth += 1
        elif not tick and c in "]})":
            depth = max(0, depth - 1)
        elif c == " " and not tick and depth == 0 and i <= limit and l[:i].strip():
            best = i
    return best

def wrap_text(text):
    """Lines over 100 columns broken at a space (outside code and roles); list items continue
    indented under their text; code blocks are left alone."""
    out, fenced = [], False
    for l in text.split("\n"):
        if l.lstrip().startswith("```"):
            fenced = not fenced
        if fenced or len(l) <= 100 or l.startswith(("import ", "{", "-- ")):
            out.append(l)
            continue
        m = re.match(r"(\s*)([*-] |\d+\. )?", l)
        cont = " " * len(m.group(0))
        while len(l) > 100:
            p = split_point(l)
            if p is None or p <= len(cont):
                break
            out.append(l[:p].rstrip())
            l = cont + l[p + 1:].lstrip()
        out.append(l)
    return "\n".join(out)

def write(rel, text):
    text = wrap_text(text)
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w", encoding="utf-8").write(text)

def page_module(mod):
    return "Manual.Api." + ("Program." + ROOTS[mod].replace("-", "_") if mod in ROOTS else mod)

def fence(text):
    n = max([3] + [len(m) + 1 for m in re.findall(r"`{3,}", text)])
    return "`" * n

# ---------------------------------------------------------------- module pages
by_module = {}
for r in rows:
    by_module.setdefault(r["module"], []).append(r)
problems = []
stats = {"modules": 0, "decls": 0, "blocks": 0, "pending_modules": 0, "pending_missing": 0}

# the theorems about each module (manual/proved.tsv, written by scripts/proofs-check.sh --update):
# module -> {(proofs module, its title): [theorem, ...]}
proved = {}
if os.path.exists(os.path.join("manual", "proved.tsv")):
    for line in open(os.path.join("manual", "proved.tsv"), encoding="utf-8").read().splitlines():
        f = line.split("\t")
        if len(f) == 4 and not line.startswith("#"):
            proved.setdefault(f[0], {}).setdefault((f[1], f[2]), []).append(f[3])

def context_line(mod, path):
    parts = [f"*Layer:* {{ref \"api-layer-{layer_of[mod].lower()}\"}}[{layer_of[mod]}]"]
    ch = chapters_of(mod)
    if ch:
        parts.append("*Architecture:* " + ", ".join(f'{{ref "{t}"}}[{esc(n)}]' for t, n in ch))
    line = " · ".join(parts) + "\n\n"
    if mod in proved:
        line += "*Proved properties:* " + "; ".join(
            f'{{ref "proved-{pm}"}}[{esc(t)}]: ' + ", ".join(f"`{n}`" for n in ns)
            for (pm, t), ns in sorted(proved[mod].items())) + "\n\n"
    return line

def module_page(mod, path):
    rs = by_module.get(mod, [])
    pkgs = allowed_by(path)
    pending = bool(pkgs)
    flag = " +pending" if pending else ""
    stats["modules"] += 1
    stats["pending_modules"] += pending
    missing = [r for r in rs if not r["doc"]]
    if missing and not pending:
        for r in missing:
            problems.append(f"{r['file']}:{r['line']}: undocumented public {r['kind']} `{r['name']}` (enforced)")
    if not module_doc(path) and not pending:
        problems.append(f"{path}: no module docstring (enforced)")
    if pending:
        stats["pending_missing"] += len(missing)
    names = {r["name"] for r in rs}
    types = [r for r in rs if r["kind"] in TYPES]
    # fields and constructors appear in their type's block; one whose type is not listed gets its own
    inner = [r for r in rs if r["kind"] in ("field", "constructor")]
    defs = [r for r in rs if r["kind"] not in TYPES + ("field", "constructor")]
    defs += [r for r in inner if r["name"].rsplit(".", 1)[0] not in names]
    defs.sort(key=lambda r: (r["line"], r["name"]))
    short = mod[len("Ideil."):] if mod.startswith("Ideil.") else mod
    # a type with many constructors (AppJob, Cmd) or fields (State) is one deep block term to
    # elaborate
    ctors = collections.Counter(r["name"].rsplit(".", 1)[0] for r in inner if r["kind"] == "constructor")
    fields = collections.Counter(r["name"].rsplit(".", 1)[0] for r in inner if r["kind"] == "field")
    deep = max(ctors.values(), default=0) >= 40 or max(fields.values(), default=0) >= 120
    out = doc_header([mod], mod, f"api-{mod}", short, deep=deep)
    out += context_line(mod, path)
    out += f"{{apiModule {ident(mod)}{flag}}}\n"
    for title, group, sfx in (("Types", types, "types"), ("Definitions", defs, "defs")):
        if not group:
            continue
        out += f'\n# {title}\n%%%\ntag := "api-{mod}-{sfx}"\n%%%\n'
        for r in group:
            out += f"\n{{apiDecl {ident(r['name'])}{flag}}}\n"
            stats["blocks"] += 1
    stats["decls"] += len(rs)
    write(os.path.join("Api", *mod.split(".")) + ".lean", out)

def docstring_before(lines, line):
    """The docstring written above the declaration whose name is on 1-based `line`."""
    i = line - 2
    while i >= 0 and (lines[i].strip().startswith("@[") or lines[i].strip() == ""):
        i -= 1
    if i < 0 or not lines[i].rstrip().endswith("-/"):
        return ""
    j = i
    while j >= 0 and "/--" not in lines[j]:
        j -= 1
    if j < 0:
        return ""
    text = "\n".join(lines[j:i + 1])
    text = text[text.index("/--") + 3:text.rindex("-/")]
    return "\n".join(l[2:] if l.startswith("  ") else l for l in text.strip("\n").splitlines()).strip()

def program_page(mod, path):
    prog = ROOTS[mod]
    rs = by_module.get(mod, [])
    stats["modules"] += 1
    stats["decls"] += len(rs)
    lines = open(path, encoding="utf-8").read().splitlines()
    for r in rs:
        if not r["doc"] and not allowed_by(path):
            problems.append(f"{r['file']}:{r['line']}: undocumented public {r['kind']} `{r['name']}` (enforced)")
    out = HEADER + "import VersoManual\nimport Manual.Meta\nimport Manual.ApiMeta\n\n" + NOTE
    out += "-- The module defines `main`, as the manual's own Main.lean does, so it cannot be imported:\n"
    out += "-- its docstrings are copied from the source and its usage text from `--help`.\n"
    out += "\nopen Verso.Genre Manual\nopen IdeilManual\n\n"
    out += f'#doc (Manual) "{prog}: {ROOT_TITLES[prog]}" =>\n%%%\ntag := "api-{mod}"\nshortTitle := "{prog}"\n%%%\n\n'
    out += context_line(mod, path)
    out += f"The program `{prog}`, built from the module `{mod}` (`{path}`). A module that defines `main` "
    out += "cannot be imported by the manual, whose own `Main.lean` defines one too, so this page is "
    out += "generated from the source and from the program's `--help` output instead of from Lean's "
    out += "environment: its declarations have no signatures here, only their docstrings.\n\n"
    out += f'{{apiSource "{path}" 1}}\n\n'
    doc = module_doc(path)
    doc = "\n".join(l for l in doc.splitlines() if not l.startswith("# "))
    fz = fence(doc)
    out += f"{fz}apiMarkdown\n{doc.strip()}\n{fz}\n\n"
    out += f'# Usage\n%%%\ntag := "api-{mod}-usage"\n%%%\n\n`{prog} --help` prints (lines over 100 columns continue indented):\n\n'
    help_text = open(os.path.join(scratch, f"help-{prog}.txt"), encoding="utf-8").read().rstrip("\n")
    wrapped = []
    for l in help_text.splitlines():  # long usage lines continue, indented, below 100 columns
        while len(l) > 100 and l.rfind(" ", 5, 100) > 4:
            p = l.rfind(" ", 5, 100)
            wrapped.append(l[:p].rstrip())
            l = "    " + l[p + 1:].lstrip()
        wrapped.append(l)
    help_text = "\n".join(wrapped)
    fz = fence(help_text)
    out += f"{fz}\n{help_text}\n{fz}\n"
    out += f'\n# Declarations\n%%%\ntag := "api-{mod}-defs"\n%%%\n'
    for r in rs:
        d = docstring_before(lines, r["line"])
        body = f"**`{r['name']}`** ({r['kind']})" + (f"\n\n{d}" if d else "")
        fz = fence(body)
        out += f'\n{{apiSource "{path}" {r["line"]}}}\n\n{fz}apiMarkdown\n{body}\n{fz}\n'
    write(os.path.join("Api", "Program", prog.replace("-", "_") + ".lean"), out)

for mod, path in zip(modules, files):
    if mod in ROOTS:
        program_page(mod, path)
    else:
        module_page(mod, path)

# ---------------------------------------------------------------- layer pages and the part page
LAYER_TITLE = {"UI": "The UI Core", "Rt": "Runtime", "App": "Programs and Umbrella Modules"}
for layer in layers:
    mods = [(m, p) for m, p in zip(modules, files) if layer_of[m] == layer]
    title = LAYER_TITLE.get(layer, layer)
    out = HEADER + "import VersoManual\nimport Manual.Meta\n"
    out += "".join(f"import {page_module(m)}\n" for m, _ in mods)
    out += "\n" + NOTE + "\nopen Verso.Genre Manual\nopen IdeilManual\n\n"
    out += f'#doc (Manual) "{esc(title)}" =>\n%%%\ntag := "api-layer-{layer.lower()}"\nshortTitle := "{layer}"\n%%%\n\n'
    out += f"The {layer} layer: {esc(layer_desc[layer])}. Its modules, with the title of each module's docstring:\n\n"
    for m, p in mods:
        s = summary(p)
        if m in ROOTS:
            s = f"the `{ROOTS[m]}` program" + (f": {s}" if s else "")
        out += f'* {{ref "api-{m}"}}[`{m}`]' + (f" — {esc(s)}" if s else "") + "\n"
    out += "\n"
    for m, _ in mods:
        out += f"{{include 1 {page_module(m)}}}\n\n"
    write(os.path.join("Api", "Layer", layer + ".lean"), out.rstrip("\n") + "\n")

out = HEADER + "import VersoManual\nimport Manual.Meta\n"
out += "".join(f"import Manual.Api.Layer.{l}\n" for l in layers)
out += "\n" + NOTE + "\nopen Verso.Genre Manual\nopen IdeilManual\n\n"
out += '#doc (Manual) "API Reference" =>\n%%%\ntag := "api-reference"\n%%%\n\n'
out += """This part documents the modules of IDEiL, with one page for each module. A page starts with the
docstring of the module. Then it gives each public declaration with its signature and docstring.
The manual build takes this text from the source. Names in signatures link to their definitions.
When you hover over a name, its type comes into view. Each module and each declaration has a
*source* link. In IDEiL, this link opens the file read-only at that line, from the source that the
app includes. In an ordinary browser, it shows the file and the line.

A script generates the pages (`scripts/api-coverage.sh`). Thus the reference cannot fall behind
the code. A new or renamed module or public declaration makes a check fail until the script
generates its page again. A public declaration without a docstring makes the manual build fail.

The modules are in groups by layer, with the bottom layer first. A module can use the modules of
its own layer and of the layers below it. The layer table is `scripts/layers.txt`, and the
{ref "arch-overview"}[Architecture overview] explains it. The page of each layer lists its modules,
each with a summary of one line.

"""
for l in layers:
    out += f'* {{ref "api-layer-{l.lower()}"}}[{esc(LAYER_TITLE.get(l, l))}] — {esc(layer_desc[l])}\n'
out += "\n"
for l in layers:
    out += f"{{include 1 Manual.Api.Layer.{l}}}\n\n"
write("Api.lean", out.rstrip("\n") + "\n")

# ---------------------------------------------------------------- report
open(os.path.join(scratch, "stats.txt"), "w").write(
    f"{stats['modules']} modules, {len(rows)} public declarations "
    f"({stats['blocks']} declaration blocks; fields and constructors inside their types), "
    f"{len(layers)} layer pages; allow-listed: {stats['pending_modules']} modules with "
    f"{stats['pending_missing']} undocumented declarations\n")
with open(os.path.join(scratch, "allow.txt"), "w") as fh:
    for pkg, entries in allow:
        fs = [f for f in files if any(under(e, f) for e in entries)]
        miss = sum(1 for r in rows if r["file"] in fs and not r["doc"])
        nodoc = sum(1 for f in fs if not module_doc(f))
        unused = [e for e in entries if not any(under(e, f) for f in files)]
        state = "documented: delete this line" if miss == 0 and nodoc == 0 else f"{miss} undocumented declarations, {nodoc} modules without a module docstring"
        fh.write(f"{pkg}: {len(fs)} modules; {state}" + (f"; entries matching nothing: {' '.join(unused)}" if unused else "") + "\n")
for f, pkgs in stale_allow:
    problems.append(f"{f}: on the allow-list ({', '.join(pkgs)}) but enforced by scripts/style-enforced.txt: "
                    "delete it from manual/api-allow.txt")
if problems:
    print("\n".join(problems))
    sys.exit(1)
PY

echo "api-coverage: $(cat "$scratch/stats.txt")"
echo "api-coverage: allow-list (manual/api-allow.txt; meant to be empty):"
if [ -s "$scratch/allow.txt" ]; then sed 's/^/   /' "$scratch/allow.txt"; else echo "   (empty)"; fi
if [ "$update" = 1 ]; then
  rm -rf manual/Manual/Api manual/Manual/Api.lean
  cp -R "$scratch/out/Api" manual/Manual/Api
  cp "$scratch/out/Api.lean" manual/Manual/Api.lean
  echo "api-coverage: wrote manual/Manual/Api.lean and manual/Manual/Api/"
fi
if ! diff -r -q "$scratch/out/Api" manual/Manual/Api >"$scratch/diff.txt" 2>&1 \
   || ! diff -q "$scratch/out/Api.lean" manual/Manual/Api.lean >>"$scratch/diff.txt" 2>&1; then
  sed 's/^/   /' "$scratch/diff.txt" | head -40
  echo "api-coverage: FAIL (the API pages are not current: bash scripts/api-coverage.sh --update)"
  exit 1
fi
if [ "$strict" = 1 ] && [ -s "$scratch/allow.txt" ]; then
  echo "api-coverage: FAIL (--strict: the allow-list is not empty)"; exit 1
fi
echo "api-coverage: PASS"
