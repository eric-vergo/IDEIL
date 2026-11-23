#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Blueprint: Create from Code with hostile text and the real Verso parser: a scratch Lake project
# whose generated-site data (code-site.json) holds text built to leave its place in the generated
# source (quotes, backslashes, `:::` lines, backtick fences, braces, `%%%`, comment brackets,
# dollars, a `$` with a backtick inside, control characters, guillemets, non-ASCII, and a module
# name with Verso-active characters). Steps:
#   1. `ideil-engine --code-site` on the project (trusted through a scratch IDEIL_HOME, its
#      cache in a scratch IDEIL_AUTOBP) makes the site's folder; its data is replaced by the
#      hostile data;
#   2. `ideil-engine --create-blueprint` writes `blueprint/` (exit 0, `created:`);
#   3. the forks' packages are put into the new folder's `.lake/packages` offline (APFS copies of
#      checkouts at the pinned revisions: the project's generator folder, else /tmp/rok6), then
#      `lake build` and `lake exe vbp build --output _out/site --reproducible` run there;
#   4. every hostile text is on the rendered pages as written (HTML unescaped, white space folded,
#      control characters dropped), formulas as TeX in their math elements, code spans as code;
#   5. the project's own files (everything outside `blueprint/` and `.lake`) are byte-identical.
# Nothing is fetched. SKIP (exit 0) when the engine is not built or a pinned package is on no
# source on this machine.
#   bash tests/build/scaffold_build.sh
# Exit status: 0 PASS or SKIP, 1 FAIL (the reason on the last line).
# Shell, not Lean: it drives the engine, Lake and Verso's site build on a scratch tree; the data
# and the page check are short Python scripts (JSON out, the built pages' HTML in).
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
source scripts/env.sh || { echo "scaffold_build: SKIP (toolchain not installed)"; exit 0; }
engine="$root/.lake/build/bin/ideil-engine"
[ -x "$engine" ] || { echo "scaffold_build: SKIP (ideil-engine not built)"; exit 0; }
tmp="$(mktemp -d /tmp/ideil-scaffold-build.XXXXXX)"; tmp="$(cd "$tmp" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
# why REASON: report the failure and stop
why() { echo "scaffold_build: FAIL ($1)"; exit 1; }
export LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-8}" GIT_ALLOW_PROTOCOL=file

# the project: a library of two modules (one with a name Verso reads as markup)
p="$tmp/hostproj"; mkdir -p "$p/Hostile"; cp lean-toolchain "$p/lean-toolchain"
printf 'name = "hostproj"\ndefaultTargets = ["Hostile"]\n\n[[lean_lib]]\nname = "Hostile"\n' >"$p/lakefile.toml"
odd='Odd{x}$y$%%%[z]#h_u_`k`é∀'
printf 'import Hostile.Basic\nimport «Hostile».«%s»\n' "$odd" >"$p/Hostile.lean"
cat >"$p/Hostile/Basic.lean" <<'EOF'
namespace Hostile

/-- A number. -/
def one : Nat := 1

/-- Its value. -/
theorem one_eq : one = 1 := rfl

/-- A pair. -/
structure Pair where
  a : Nat
  b : Nat

end Hostile
EOF
printf 'import Hostile.Basic\n\nnamespace Hostile\n\ndef odd : Nat := one + 1\n\nend Hostile\n' \
  >"$p/Hostile/$odd.lean"
(cd "$p" && lake build >"$tmp/project-build.log" 2>&1) ||
  why "the scratch project did not build; $(tail -2 "$tmp/project-build.log" | tr '\n' ' ')"

# workspace trust for the engine's children: a scratch home whose `trust` file names the project
mkdir -p "$tmp/home" "$tmp/cache"; echo "$p" >"$tmp/home/trust"
# eng ARGS…: ideil-engine with that trust and a scratch auto-blueprint cache
eng() { env -u IDEIL_TRUST HOME="$tmp/home" IDEIL_HOME="$tmp/home" IDEIL_AUTOBP="$tmp/cache" \
  "$engine" "$@"; }
# exit 2 is expected: there is no generator here, and the data is written all the same
eng --code-site "$p" >"$tmp/code-site.out" 2>&1
site_data="$(ls "$tmp"/cache/*/code-site.json 2>/dev/null | head -1)"
[ -n "$site_data" ] || why "no site data was written: $(tr '\n' ' ' <"$tmp/code-site.out")"

# the hostile data (the declarations are the project's own, so each `(lean := …)` resolves)
cat >"$tmp/data.py" <<'PY'
import json, sys
odd = 'Hostile.Odd{x}$y$%%%[z]#h_u_`k`é∀'
def decl(name, kind, **kw):
    d = {"name": name, "kind": kind, "isPrivate": False, "uses": kw.pop("uses", [])}
    d.update(kw)
    return d
one = decl("Hostile.one", "def", doc=(
    'Quote " and back\\slash C:\\dir here.\n:::\n:::note "x"\n\n```\n{x} {include 0 A} %%% -/ /- -- end'
    '\n\n#doc (Manual) "t" =>\n\n'
    'esc \\$5 and \\` tick; a $ then `tick` costs $x`y`z; '
    'tab\there\u0007bell\u001b[2Jesc\u007fdel\u0085nel «guil» é∀𝔸'))
eq = decl("Hostile.one_eq", "theorem", uses=[{"name": "Hostile.one", "kind": "statement"}], statement={
    "text": 'Math $a_1 < b \\le c$ and $$\\sum_{i} x^{2} = "q"$$ and code `x := {y} "z"` and $5 ` $ stuff'
            '\n\n::: *emph* _u_ [l](u) ![i](j) # h'
            '\n\nadjacent $pp$`qq` and `rr``ss` and `tt`$uu$ end',
    "proof": 'By `rfl` with "quotes" \\ and ::: %%% -/ {x}\n\n$$ \\int f $$'})
pair = decl("Hostile.Pair", "structure",
            doc='1. one\n- two\n> three\n  multi\n    line   text «x» $$ y $$')
mods = [{"module": "Hostile.Basic", "declarations": [one, eq, pair]},
        {"module": odd, "declarations": [decl("Hostile.odd", "def", doc="Odd one.")]}]
sys.stdout.write(json.dumps({"format": "verso-blueprint-code-1", "modules": mods}))
PY
python3 -I "$tmp/data.py" >"$site_data" || why "the hostile data was not written"

# the project's files: every file and folder outside blueprint/ and .lake, files with their hash
snapshot() {
  (cd "$p" && find . \( -path ./blueprint -o -path ./.lake \) -prune -o -print | LC_ALL=C sort |
    while IFS= read -r f; do if [ -f "$f" ]; then shasum "$f"; else echo "dir $f"; fi; done)
}
snapshot >"$tmp/before.txt"

eng --create-blueprint "$p" >"$tmp/create.out" 2>&1; code=$?
[ "$code" = 0 ] || why "create exit $code: $(tr '\n' ' ' <"$tmp/create.out")"
grep -q "^created: $p/blueprint\$" "$tmp/create.out" || why "no created line: $(cat "$tmp/create.out")"
grep -q "^message: Blueprint created in blueprint/: 2 chapters, 4 nodes\." "$tmp/create.out" ||
  why "the message line: $(tr '\n' ' ' <"$tmp/create.out")"
bp="$p/blueprint"

# the forks' packages, offline: each at the revision the new manifest pins
mkdir -p "$bp/.lake/packages"
python3 -I - "$bp/lake-manifest.json" "$bp/.lake/packages" "$root" <<'PY' ||
import json, os, subprocess, sys
manifest, dest, root = sys.argv[1:4]
common = subprocess.run(["git", "-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir"],
                        capture_output=True, text=True).stdout.strip()
main = os.path.dirname(common) if common else root
sources = [os.path.join(main, "generator", ".lake", "packages"),
           os.path.join(root, "generator", ".lake", "packages"), "/tmp/rok6/.lake/packages"]
def head(d):
    r = subprocess.run(["git", "-C", d, "rev-parse", "HEAD"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None
for e in json.load(open(manifest))["packages"]:
    if e.get("type") != "git":
        continue
    name = e["name"].strip("«»")
    for s in sources:
        d = os.path.join(s, name)
        if os.path.isdir(d) and head(d) == e["rev"]:
            subprocess.run(["cp", "-c", "-R", d, os.path.join(dest, name)], check=True)
            break
    else:
        print(f"{name} at {e['rev']}", file=sys.stderr)
        sys.exit(1)
PY
  { echo "scaffold_build: SKIP (a pinned package is on no source on this machine)"; exit 0; }

(cd "$bp" && lake build >"$tmp/lake-build.log" 2>&1); code=$?
[ "$code" = 0 ] || why "lake build in blueprint/ exit $code; $(grep -A3 'error:' "$tmp/lake-build.log" | head -8 | tr '\n' ' ')"
(cd "$bp" && lake exe vbp build --output _out/site --reproducible >"$tmp/vbp.log" 2>&1); code=$?
[ "$code" = 0 ] || why "vbp build exit $code; $(tail -3 "$tmp/vbp.log" | tr '\n' ' ')"
site="$bp/_out/site/html-multi"
[ -f "$site/index.html" ] || why "no site was built"

# the rendered pages
reason="$(python3 -I - "$site" 2>&1 <<'PY'
import glob, html, re, sys
site = sys.argv[1]
raw = ""
for f in glob.glob(site + "/**/index.html", recursive=True):
    raw += open(f, encoding="utf-8").read() + "\n"
body = re.sub(r"<script.*?</script>", "", raw, flags=re.S)
whole = " ".join(html.unescape(re.sub(r"<[^>]+>", "", body)).split())
want = [
    # a docstring: quotes, backslashes, colon fences, a code fence, braces, comment brackets
    'Quote " and back\\slash C:\\dir here. ::: :::note "x"',
    '``` {x} {include 0 A} %%% -/ /- -- end',
    '#doc (Manual) "t" =>',
    # Markdown escapes, a pair of dollars around a backtick (stays text), a code span, control
    # characters dropped, a tab folded, guillemets and non-ASCII
    'esc $5 and ` tick; a $ then `tick` costs $xyz; tab herebell[2Jescdelnel «guil» é∀𝔸',
    # a statement and its proof
    'and code x := {y} "z" and $5 ` $ stuff',
    '::: *emph* _u_ [l](u) ![i](j) # h',
    'By rfl with "quotes" \\ and ::: %%% -/ {x}',
    '1. one - two > three multi line text «x»',
    # a module name with Verso-active characters, a chapter title and a list entry
    'Hostile.Odd{x}$y$%%%[z]#h_u_`k`é∀',
]
bad = [w for w in want if w not in whole]
maths = {html.unescape(m) for m in re.findall(r'<code class="bp_math (?:inline|display)">(.*?)</code>', raw)}
bad += ["formula " + t for t in ('a_1 < b \\le c', '\\sum_{i} x^{2} = "q"', '\\int f', 'y', 'pp', 'uu')
        if t not in maths]
# adjacent spans (a formula then code, two codes, code then a formula): each its own element
bad += ["code span " + t for t in ("qq", "rr", "ss", "tt") if f"<code>{t}</code>" not in raw]
if "<code>rfl</code>" not in raw:
    bad.append("code span rfl")
for kind in ("note", "include"):
    if "bp_kind_" + kind in raw:
        bad.append("a " + kind + " block from text")
if bad:
    print("missing or unexpected on the pages: " + "; ".join(bad))
    sys.exit(1)
PY
)" || why "$reason"

snapshot >"$tmp/after.txt"
cmp -s "$tmp/before.txt" "$tmp/after.txt" ||
  why "the project's own files changed: $(diff "$tmp/before.txt" "$tmp/after.txt" | head -4 | tr '\n' ' ')"
echo "scaffold_build: PASS"
