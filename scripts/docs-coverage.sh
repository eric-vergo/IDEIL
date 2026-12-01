#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The manual's coverage gate: every feature of docs/FEATURES.md is documented in a section of the
# manual, and the generated reference chapters are current.
#
#   bash scripts/docs-coverage.sh            check (exit 1 on a gap), print the counts
#   bash scripts/docs-coverage.sh --list     also print every row with the section it maps to
#
# 1. Every row of the FEATURES sections Commands, Menu items, Key bindings, Mouse targets, Settings
#    and environment, Behaviours (parsed by scripts/feature-coverage.py's `load_matrix`) resolves to a
#    section tag through manual/coverage.tsv (its header says how: a key or a menu entry follows its
#    command; mouse rows by area; behaviour rows by prefix), and that tag is a `tag := "…"` in
#    manual/Manual/**/*.lean. A missing mapping or a tag that does not exist fails.
# 2. Every IDEIL_* variable of the Settings rows is named (in backticks) in the User Guide's
#    Environment Variables chapter (manual/Manual/Guide/Environment.lean).
# 3. scripts/docs-reference.sh --check: the Key Reference and Command Reference are current.
# 4. Every module of Ideil/ and IdeilGui/ (and the roots `Ideil`, `IdeilGui`, `Main`, `EngineMain`) is
#    described by an Architecture chapter: its name, in backticks (`Ideil.Core.Buffer`, also as
#    {api}`Ideil.Core.Buffer`), appears in a file under manual/Manual/Architecture/ (in practice the
#    chapter's "Modules" section). --list prints each module with the chapter file that names it.
# 5. scripts/docs-ratchet.py: the chapters listed in manual/ratchet.tsv have no more plain spans that
#    could be checked roles ({file}, {env}, {cfun}, {api}, {name}) than their committed counts; every
#    other chapter is counted and reported only.
# scripts/qa.sh runs it in the `docs` stage, after scripts/docs-build.sh.
# Exit status: 0 on PASS, 1 on a gap, 2 when the repository root cannot be entered.
# Shell, not Lean: it is a gate that chains python3 and scripts/docs-reference.sh over the sources
# and must run without building IDEiL.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
fail=0
python3 -I - "$@" <<'PY' || fail=1
import importlib.util, os, re, sys
ROOT = os.getcwd()
spec = importlib.util.spec_from_file_location("fc", os.path.join(ROOT, "scripts", "feature-coverage.py"))
fc = importlib.util.module_from_spec(spec); spec.loader.exec_module(fc)
listing = "--list" in sys.argv[1:]

def strip(s):
    return fc.strip_code(s)

tags = set()
for dp, _, fs in os.walk(os.path.join(ROOT, "manual", "Manual")):
    for f in fs:
        if f.endswith(".lean"):
            tags.update(re.findall(r'tag := "([^"]+)"', open(os.path.join(dp, f), encoding="utf-8").read()))

m = {}
for n, line in enumerate(open(os.path.join(ROOT, "manual", "coverage.tsv"), encoding="utf-8"), 1):
    if line.startswith("#") or not line.strip():
        continue
    f = line.rstrip("\n").split("\t")
    if len(f) != 3:
        print(f"docs-coverage: manual/coverage.tsv:{n}: expected <kind> TAB <id> TAB <tag>"); sys.exit(1)
    m[(f[0], f[1])] = (f[2], n)

rows = fc.load_matrix(fc.FEATURES)
errors, out, counts = [], [], {}
def resolve(kind, cells):
    if kind == "command":
        return m.get(("command", strip(cells[0])))
    if kind == "menu":
        item, target = cells[0], strip(cells[1])
        return m.get(("menu", item)) or m.get(("command", target))
    if kind == "key":
        return m.get(("key", strip(cells[0]))) or m.get(("command", strip(cells[1])))
    if kind == "setting":
        s = strip(cells[0])
        return m.get(("setting", s)) or (m.get(("setting", "IDEIL_*")) if s.startswith("IDEIL_") else None)
    if kind == "mouse":
        area, target = cells[0], cells[1]
        return m.get(("mouse", f"{area} | {target}")) or m.get(("mouse", area))
    if kind == "behaviour":
        best = None
        for (k, pre), v in m.items():
            if k == "behaviour" and cells[0].startswith(pre) and (best is None or len(pre) > len(best[0])):
                best = (pre, v)
        return best[1] if best else None
for kind, rs in rows.items():
    c = counts.setdefault(kind, [0, 0])
    for lineno, cells, _ in rs:
        c[0] += 1
        r = resolve(kind, cells)
        label = " | ".join(cells)
        if r is None:
            errors.append(f"FEATURES.md:{lineno} ({kind}) {label}: no section in manual/coverage.tsv")
        elif r[0] not in tags:
            errors.append(f"FEATURES.md:{lineno} ({kind}) {label}: tag {r[0]!r} (coverage.tsv:{r[1]}) is not a section of the manual")
        else:
            c[1] += 1
            if listing:
                out.append(f"{kind}\t{label}\t{r[0]}")

envtext = ""
envp = os.path.join(ROOT, "manual", "Manual", "Guide", "Environment.lean")
if os.path.exists(envp):
    envtext = open(envp, encoding="utf-8").read()
envs = [strip(cells[0]) for _, cells, _ in rows.get("setting", []) if strip(cells[0]).startswith("IDEIL_")]
missing_env = [e for e in envs if f"`{e}`" not in envtext]
for e in missing_env:
    errors.append(f"{e}: not described in manual/Manual/Guide/Environment.lean")

for l in out:
    print(l)
total = sum(c[0] for c in counts.values()); ok = sum(c[1] for c in counts.values())
print("docs-coverage: FEATURES rows documented: " + ", ".join(f"{k} {c[1]}/{c[0]}" for k, c in counts.items())
      + f"; total {ok}/{total}; IDEIL_* variables described {len(envs) - len(missing_env)}/{len(envs)}")
for e in errors[:60]:
    print("   " + e)
if len(errors) > 60:
    print(f"   … and {len(errors) - 60} more")
sys.exit(1 if errors else 0)
PY
bash scripts/docs-reference.sh --check || fail=1
# 4. the Architecture part's module coverage: every module gated
python3 -I - "$@" <<'PY' || fail=1
import os, re, sys
listing = "--list" in sys.argv[1:]
arch = os.path.join("manual", "Manual", "Architecture")
texts = {}
for f in sorted(os.listdir(arch)) if os.path.isdir(arch) else []:
    if f.endswith(".lean"):
        texts[f] = open(os.path.join(arch, f), encoding="utf-8").read()
mods = []
for top in ("Ideil", "IdeilGui"):
    for dp, _, fs in os.walk(top):
        for f in fs:
            if f.endswith(".lean"):
                mods.append(os.path.join(dp, f)[:-5].replace(os.sep, "."))
mods += ["Ideil", "IdeilGui", "Main", "EngineMain"]
mods = sorted(set(m for m in mods if os.path.exists(m.replace(".", os.sep) + ".lean")))
def gated(m):
    return True
def group(m):
    if m == "EngineMain":
        return "Ideil.Engine"
    if m.startswith("IdeilGui"):
        return "IdeilGui"
    if m in ("Main", "Ideil"):
        return "roots"
    return ".".join(m.split(".")[:2])
counts, missing = {}, []
for m in mods:
    where = [f for f, t in texts.items() if f"`{m}`" in t]
    g = group(m)
    c = counts.setdefault(g, [0, 0, gated(m)])
    c[1] += 1
    if where:
        c[0] += 1
    elif gated(m):
        missing.append(m)
    if listing:
        print(f"module\t{m}\t{', '.join(where) if where else '-'}")
g_ok = sum(c[0] for c in counts.values() if c[2]); g_all = sum(c[1] for c in counts.values() if c[2])
print("docs-coverage: modules described by the Architecture part: " +
      ", ".join(f"{g} {c[0]}/{c[1]}" for g, c in sorted(counts.items()) if c[2]) +
      f"; total {g_ok}/{g_all}")
for m in missing:
    print(f"   {m}: no Architecture chapter names it (`{m}` in manual/Manual/Architecture/*.lean)")
sys.exit(1 if missing else 0)
PY
# 5. the ratchet on plain names (scripts/docs-ratchet.py): no chapter of manual/ratchet.tsv has more
#    plain spans that could be checked roles than its committed counts
python3 -I scripts/docs-ratchet.py || fail=1
if [ "$fail" = 0 ]; then echo "docs-coverage: PASS"; else echo "docs-coverage: FAIL"; exit 1; fi
