#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the IDEiL manual and check it (the docs gate).
#
#   bash scripts/docs-build.sh [--force] [--fingerprint] [--selftest]
#
# The manual is the Lake package manual/ (Verso's Manual genre on the eric-vergo forks of verso and
# subverso, on their branches `release/v4.36.0` and `release/verso-v4.36.0`, pinned by revision in
# manual/lake-manifest.json; it requires IDEiL itself by path for the docstrings of the API
# reference). This script
#   1. computes the fingerprint of its inputs: every manual/**/*.lean, the screenshots in
#      manual/static/, the licence texts in vendor/licenses/, manual/lakefile.lean,
#      manual/lake-manifest.json, manual/lean-toolchain, the root's lake-manifest.json (the PILean pin) and
#      IdeilArt/ (the logo's sources), IDEiL's Lean sources
#      (*.lean under Ideil/ IdeilGui/ and the root), whose docstrings the API reference shows and
#      whose code the excerpts quote, and what the checked roles read (docs/FEATURES.md,
#      docs/PURITY.md, the C and Objective-C sources, the list of tracked paths, and what the
#      figures are drawn from: scripts/layers.txt and LeanTests/Reach/Allow.lean); shasum of the
#      sorted (path, content hash) list and the hash of the tracked paths;
#   2. when manual/_out/.fingerprint holds that value and the site is there, says "fresh" and stops
#      (unless --force);
#   3. otherwise builds the highlighted source of the modules the manual quotes (`{declSource}`,
#      `{declSig}`: SubVerso's `highlighted` facet, `lake build +M:highlighted` in manual/, for every
#      module with a JSON in manual/.lake/build/highlighted/ and every module a page asked for in
#      manual/.lake/build/highlighted-wanted/); when what the checked roles read changed since the
#      last build (those JSONs, FEATURES, PURITY, the tracked paths, the C sources), it removes the
#      Lake traces of the pages that use {file}, {env}, {cfun}, {declSource} or {declSig}, so Lake
#      elaborates them again (Lake tracks a page's source and imports only); a build that fails
#      having asked for new modules is retried once after they are built (Manual.Meta.Excerpt says
#      why this keeps an excerpt current); after the build, elaborates manual/tests/RoleChecks.lean
#      and fails unless its broken uses give exactly their expected errors;
#      then builds (`lake build` in manual/: a warning fails the gate) and generates the site
#      (`lake exe ideil-manual --output _out`, run in manual/) into manual/_out/html-multi, and
#      writes the fingerprint; the build fails, with no fingerprint written, when the generator
#      exits non-zero or reports an error (an unresolved `{ref}`: "No destination found …",
#      "An error was encountered!");
#   4. checks the site: the landing page, each part, the logo, the dark
#      theme (theme-toggle.js, the dark rules in book.css), that no page loads a script or a
#      stylesheet from the network, that every screenshot a page shows is in the site, and that no
#      Lean example shows a warning or an error (Verso keeps an example's messages out of the
#      build log and only marks them on the page, so an unused variable would pass unseen), and
#      that every figure's page shows its code as highlighted source, not signatures, that every
#      anchor the release's chapter pages give (scripts/proved-pages.py anchors) is on the block of the
#      same theorem in the Verso chapter, so a link of the manual reaches it on a release's page, and
#      that PILean's audit agrees with the figures' labels (figure_audit: the pinned PILean's
#      pilean-audit, started from an empty environment, on clean copies of the compiled files and the
#      site's manifest of figures; every figure of Manual.Figures.Proofs must be `linked`);
#   5. runs scripts/docs-coverage.sh (every docs/FEATURES.md row documented, the generated Key and
#      Command References current, every module of Ideil/ and IdeilGui/ described by an
#      Architecture chapter; IDEIL_DOCS_COVERAGE=off skips it).
# --fingerprint prints the fingerprint and exits (bundle-app.sh uses it).
# --selftest runs the generator-log and example-message checks on planted inputs, and the ratchet's
# self-test, and exits
# (scripts/qa.sh stage docs-selftest).
# Not part of `lake build` of the app; scripts/qa.sh runs it as the stage `docs` (IDEIL_QA_DOCS=off
# skips it). The first build fetches and builds verso (~1 GB under manual/.lake, a few minutes).
# Exit status: 0 when fresh or built and every check passed, 1 on a failed build or check, 2 on a
# bad option.
# Shell, not Lean: it orchestrates lake, shasum and grep over the generated site, and must run
# without a built IDEiL.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
# generator_problems EXIT LOG: prints why a run of ideil-manual failed (its exit status, the errors
# Verso printed); prints nothing for a clean run.
generator_problems() {
  [ "$1" = 0 ] || echo "ideil-manual exited $1"
  grep -E '^(No destination found|An error was encountered!|[0-9]+ errors were encountered!|error:|ERROR)' "$2" \
    | head -20 || true
}
# example_messages SITE: prints the pages whose Lean examples show a warning or an error (Verso's
# `has-info warning` / `has-info error` marks), one per line.
example_messages() {
  grep -rlE --include='*.html' -- 'class="has-info (warning|error)' "$1" || true
}
# selftest: both checks on planted inputs, then the ratchet's self-test (scripts/docs-ratchet.py);
# exit 0 when each catches what it should and passes the rest.
selftest() {
  local d ok=0; d="$(mktemp -d)"
  printf 'Building pages\n' >"$d/clean.log"
  printf "No destination found for tag 'x' in Verso.Genre.Manual.section\nAn error was encountered!\n" >"$d/ref.log"
  mkdir -p "$d/s1/a" "$d/s2/a"
  printf '<code class="hl lean block"><span class="has-info information">x</span></code>\n' >"$d/s1/a/index.html"
  printf '<code class="hl lean block"><span class="has-info warning">x</span></code>\n' >"$d/s2/a/index.html"
  [ -z "$(generator_problems 0 "$d/clean.log")" ] && echo "  ok   a clean generator run passes" || { echo "  FAIL a clean run"; ok=1; }
  [ -n "$(generator_problems 0 "$d/ref.log")" ] && echo "  ok   an unresolved {ref} fails (exit 0)" || { echo "  FAIL an unresolved {ref}"; ok=1; }
  [ -n "$(generator_problems 1 "$d/clean.log")" ] && echo "  ok   a non-zero exit fails" || { echo "  FAIL a non-zero exit"; ok=1; }
  [ -z "$(example_messages "$d/s1")" ] && echo "  ok   an example with an information message passes" || { echo "  FAIL information"; ok=1; }
  [ -n "$(example_messages "$d/s2")" ] && echo "  ok   an example with a warning fails" || { echo "  FAIL a warning"; ok=1; }
  rm -rf "$d"
  python3 -I scripts/docs-ratchet.py --selftest | sed 's/^/  /' && [ "${PIPESTATUS[0]}" = 0 ] || ok=1
  [ "$ok" = 0 ] && echo "docs-build selftest: PASS" || echo "docs-build selftest: FAIL"
  return "$ok"
}
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
# shellcheck disable=SC1091
source scripts/env.sh
force=0; printfp=0
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    --fingerprint) printfp=1 ;;
    --selftest) selftest; exit $? ;;
    -h|--help) sed -n '4,40p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--force] [--fingerprint] [--selftest]" >&2; exit 2 ;;
  esac
done

# fingerprint: the inputs' paths and content hashes, sorted (LC_ALL=C: the same order everywhere)
fingerprint() {
  { {
    find manual -name '*.lean' -not -path 'manual/.lake/*' -not -path 'manual/_out/*'
    find manual/static -type f 2>/dev/null
    find vendor/licenses -type f
    printf '%s\n' manual/lakefile.lean manual/lake-manifest.json manual/lean-toolchain lake-manifest.json
    find Ideil/ IdeilGui/ IdeilArt/ -name '*.lean'
    ls ./*.lean | sed 's|^\./||'
    # what the checked roles read: the registries ({env}, {cfun}), the C sources ({cfun}'s lines)
    printf '%s\n' docs/FEATURES.md docs/PURITY.md
    # what the figures are drawn from (manual/Manual/Figures/Data.lean)
    printf '%s\n' scripts/layers.txt LeanTests/Reach/Allow.lean
    find c mac -name '*.[cmh]'
  } | LC_ALL=C sort -u | while read -r f; do printf '%s %s\n' "$(shasum -a 256 "$f" | cut -d' ' -f1)" "$f"; done
    git ls-files | shasum -a 256 | cut -d' ' -f1   # the tracked paths {file} accepts
  } | shasum -a 256 | cut -d' ' -f1
}
hl=manual/.lake/build/highlighted
wanted=manual/.lake/build/highlighted-wanted
# hl_modules: the modules to highlight, one per line: those with a JSON whose source still exists,
# and those the pages asked for (Manual.Meta.Excerpt leaves an empty file named after the module)
hl_modules() {
  {
    [ -d "$hl" ] && find "$hl" -name '*.json' | sed "s|^$hl/||; s|\.json\$||; s|/|.|g"
    [ -d "$wanted" ] && ls "$wanted"
  } | LC_ALL=C sort -u | while read -r m; do
    [ -f "$(echo "$m" | tr . /).lean" ] && echo "$m"
  done
  return 0
}
# hl_stamp: the content hashes of the highlighted JSONs (one line)
hl_stamp() {
  [ -d "$hl" ] || return 0
  find "$hl" -name '*.json' | LC_ALL=C sort | xargs shasum -a 256 2>/dev/null | shasum -a 256 | cut -d' ' -f1
}
# checking_pages: the manual's pages that use a checked role or quote code ({file}, {env}, {cfun},
# {declSource …}, {declSig …}), and the figure modules that read files, as Lean files
checking_pages() {
  grep -rlE '(^|[^`])\{(file|env|cfun|declSource|declSig)[ }]' manual/Manual manual/Manual.lean \
    --include='*.lean' 2>/dev/null | grep -v '^manual/Manual/Meta/' || true
  # the figure modules whose terms read files (manual/Manual/Figures/Data.lean)
  grep -rlE '(module_imports|layer_table|spawn_sites|shot_targets)%' manual/Manual/Figures \
    --include='*.lean' 2>/dev/null | grep -v '^manual/Manual/Figures/Data.lean' || true
}
# checks_stamp: a hash of what the checked roles and the figures read besides the pages
# themselves: the highlighted JSONs, the two registries, the tracked paths, the C sources, the
# layer table, the start sites, the shots' targets and the executables' roots
checks_stamp() {
  {
    hl_stamp
    cat docs/FEATURES.md docs/PURITY.md
    git ls-files
    find c mac -name '*.[cmh]' | LC_ALL=C sort | xargs cat
    # what the figures read: the layer table, the start sites, the shots' targets, the headers of
    # the modules the manual cannot import
    cat scripts/layers.txt LeanTests/Reach/Allow.lean Main.lean ProductMain.lean EngineMain.lean \
      IdeilGui/Main.lean IdeilGui/ProductMain.lean
    find manual/static/shots -name '*.targets.txt' | LC_ALL=C sort | xargs cat
  } | shasum -a 256 | cut -d' ' -f1
}
# figure_audit SITE: runs PILean's audit (pilean-audit of the PILean that the root pins, built in
# .lake/packages/pilean) on the manual's figures: the standings that it establishes again from the
# compiled files must be those of the site's manifest of figures and of every file that it lists
# (exit status 0), and every figure of Manual.Figures.Proofs must be `linked`. The audit reads only
# .olean files of this Lean, so the folders that it reads are APFS copies, made for the run, of the
# current files of the build folders (an older Lean's leftover file would make it refuse); a module
# in two folders is taken from the first. It runs with --self-check: the PILean is the one this
# workspace pins, so the run is the build's own check, not the audit that PILean's "Establish a label
# yourself" asks a reader to run. It is started from an empty environment (`env -i`), as the audit
# refuses Lake's and Lean's variables, on a copy of the site's figures folder, as it refuses a
# manifest in a home folder other than its own (this script runs under a scratch home).
figure_audit() {
  local site="$1" pl=.lake/packages/pilean man out ref i src dst mods out_file st=0
  local -a args=()
  man="$site/-verso-data/pilean-figures/manifest.json"
  [ -s "$man" ] || { echo "   FAIL: no manifest of figures ($man)"; return 1; }
  (cd "$pl" && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build pilean-audit) >/dev/null 2>&1 ||
    { echo "   FAIL: lake build pilean-audit in $pl"; return 1; }
  out="$(mktemp -d /tmp/ideil-figure-audit.XXXXXX)"; out="$(cd "$out" && pwd -P)"
  ref="$(head -c 80 "$IDEIL_SUITE_TOOLCHAIN_DIR/lib/lean/Init.olean" | xxd -p | tr -d '\n')"
  i=0; : >"$out/seen"
  for src in .lake/build/lib/lean proofs/.lake/build/lib/lean manual/.lake/build/lib/lean \
      manual/.lake/packages/pilean-verso-manual/verso/manual/.lake/build/lib/lean \
      manual/.lake/packages/{verso,subverso,MD4Lean,illuminate,leantex,plausible,Cli}/.lake/build/lib/lean; do
    [ -d "$src" ] || continue
    i=$((i+1)); dst="$out/f$i/lib/lean"; mkdir -p "$dst"; args+=(--lib "$dst")
    (cd "$src" && find . -name '*.olean') | while read -r f; do
      [ "$(head -c 80 "$src/$f" | xxd -p | tr -d '\n')" = "$ref" ] || continue
      b="${f%.olean}"; grep -qxF "$b" "$out/seen" && continue; echo "$b" >>"$out/seen"
      mkdir -p "$dst/$(dirname "$f")"
      for p in "$b.olean" "$b.olean.server" "$b.olean.private" "$b.ir"; do
        if [ -f "$src/$p" ]; then cp -c "$src/$p" "$dst/$p"; fi
      done
    done
  done
  mods="$(python3 -I -c 'import json,sys; print("\n".join(sorted({e["module"] for e in json.load(open(sys.argv[1]))["files"]})))' "$man")"
  for m in $mods; do args+=(--module "$m"); done
  # the figures folder copied beside them: the audit reads a manifest only outside every home folder
  # but the one it runs under, and this script runs under a scratch home
  cp -c -R "$(dirname "$man")" "$out/figures"
  out_file="$out/audit.txt"
  env -i HOME="$HOME" PATH=/usr/bin:/bin "$pl/.lake/build/bin/pilean-audit" "${args[@]}" \
    --manifest "$out/figures/manifest.json" --self-check >"$out_file" 2>&1 || st=$?
  grep '^summary:' "$out_file" | sed 's/^/   pilean-audit /'
  if [ "$st" != 0 ]; then
    echo "   FAIL: pilean-audit exit $st:"; grep -E '^(refused|not established|difference|not registered|not listed|refused link):' "$out_file" | cut -c1-400 | sed 's/^/     /'
  else
    # every figure of the module of the proved properties is established as linked
    python3 -I - "$out_file" <<'PY' || st=1
import re, sys
lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
figs = [m.group(1) for l in lines if (m := re.match(r'figure: "(IdeilManual\.Figures\.Proofs\.[^"]+)"', l))]
ok = {m.group(1) for l in lines if (m := re.match(r'ok: "([^"]+)" linked$', l))}
weak = [f for f in figs if f not in ok]
if len(figs) < 7 or weak:
    print(f"   FAIL: figures of Manual.Figures.Proofs not established as linked: {weak} ({len(figs)} found)")
    sys.exit(1)
PY
  fi
  [ "$st" = 0 ] && rm -rf "$out"
  [ "$st" = 0 ] || echo "   (the audit's output: $out_file)"
  return "$st"
}
# verso_manual_alias: makes manual/.lake/packages/«pilean-verso-manual» a link to the folder
# pilean-verso-manual. PILean's trust check of the site's renderer (`workspacePackages` in
# PILean.Trust.Attr) looks for a package's folder under the name that lake-manifest.json writes,
# which has guillemets around a name with a hyphen, while Lake clones the package into the folder
# without them; without the link the check refuses the renderer and the build of any figure with a
# linked theorem fails. The link points into the same package folder, so it trusts nothing more.
verso_manual_alias() {
  local pkgs=manual/.lake/packages
  [ -d "$pkgs/pilean-verso-manual" ] || return 0
  [ -L "$pkgs/«pilean-verso-manual»" ] && [ "$(readlink "$pkgs/«pilean-verso-manual»")" = pilean-verso-manual ] && return 0
  [ -e "$pkgs/«pilean-verso-manual»" ] && { echo "docs-build: $pkgs/«pilean-verso-manual» exists and is not the link" >&2; return 1; }
  ln -s pilean-verso-manual "$pkgs/«pilean-verso-manual»"
}
# highlight: builds the highlighted JSON of every module of hl_modules (dropping the JSON of a
# module whose source is gone); then, when what the checked roles read changed since the last
# build, removes the Lake traces of the pages that use them, so Lake elaborates them again (Lake
# tracks a page's source and imports, not the files a role reads)
highlight() {
  local mods targets m stamp
  [ -d "$hl" ] && find "$hl" -name '*.json' | while read -r j; do
    m="${j#"$hl"/}"; [ -f "${m%.json}.lean" ] || rm -f "$j" "$j.trace" "$j.hash"
  done
  mods="$(hl_modules)"
  rm -rf "$wanted"
  if [ -n "$mods" ]; then
    targets="$(echo "$mods" | sed 's/^/+/; s/$/:highlighted/' | tr '\n' ' ')"
    echo "== highlighted sources of $(echo "$mods" | wc -l | tr -d ' ') quoted modules"
    # shellcheck disable=SC2086
    (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" build $targets) >"$hl.log" 2>&1 || {
      grep -v '^✔' "$hl.log" | tail -30; return 1; }
  fi
  stamp="$(checks_stamp)"
  if [ "$stamp" != "$(cat manual/.lake/build/checked-roles.stamp 2>/dev/null)" ]; then
    for f in $(checking_pages); do
      rel="${f#manual/}"; rm -f "manual/.lake/build/lib/lean/${rel%.lean}.trace"
    done
    mkdir -p manual/.lake/build && echo "$stamp" >manual/.lake/build/checked-roles.stamp
  fi
  return 0
}
# role_checks: elaborates manual/tests/RoleChecks.lean (in manual/, with the manual's build) and
# passes when its errors are exactly one for each of its `expect:` lines, each containing that text
role_checks() {
  local out
  out="$(cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" env lean tests/RoleChecks.lean 2>&1)"
  python3 -I - "$out" manual/tests/RoleChecks.lean <<'PY'
import re, sys
out, fixture = sys.argv[1], sys.argv[2]
expects = [l[len("expect: "):].strip() for l in open(fixture, encoding="utf-8") if l.startswith("expect: ")]
blocks, cur = [], None
for line in out.split("\n"):
    if re.match(r"^\S+\.lean:\d+:\d+: (error|warning)", line):
        cur = [line]; blocks.append(cur)
    elif cur is not None:
        cur.append(line)
texts = ["\n".join(b) for b in blocks]
bad = [e for e in expects if sum(e in t for t in texts) != 1]
extra = [t for t in texts if not any(e in t for e in expects)]
for e in bad:
    print(f"   FAIL: no single error containing: {e}")
for t in extra:
    print("   FAIL: unexpected message:\n     " + t.replace("\n", "\n     "))
print(f"   {len(expects)} broken uses, {len(texts)} errors" + ("" if bad or extra else ", each as expected"))
sys.exit(1 if bad or extra else 0)
PY
}
fp="$(fingerprint)"
if [ "$printfp" = 1 ]; then echo "$fp"; exit 0; fi

site=manual/_out/html-multi
stamp=manual/_out/.fingerprint
if [ "$force" = 0 ] && [ -f "$site/index.html" ] && [ "$(cat "$stamp" 2>/dev/null)" = "$fp" ]; then
  echo "docs-build: fresh ($fp)"
else
  t0=$(date +%s)
  verso_manual_alias || { echo "docs-build: FAIL (the link of the Verso adapter's package folder)"; exit 1; }
  highlight || { echo "docs-build: FAIL (highlighted sources)"; exit 1; }
  # the logo the manual shows, drawn by PILean into the root's build folder (IdeilArt)
  echo "== lake build ideil-art-logo (the manual's logo)"
  "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-art-logo >/dev/null || { echo "docs-build: FAIL (lake build ideil-art-logo)"; exit 1; }
  echo "== lake build (manual/)"
  log="$(mktemp "${TMPDIR:-/tmp}"/ideil-docs-build.XXXXXX)"
  if ! (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" build) >"$log" 2>&1; then
    if [ -n "$(ls "$wanted" 2>/dev/null)" ]; then
      echo "   pages asked for new highlighted modules: $(ls "$wanted" | tr '\n' ' ')"
      highlight || { rm -f "$log"; echo "docs-build: FAIL (highlighted sources)"; exit 1; }
      echo "== lake build (manual/), again"
      (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" build) >"$log" 2>&1 || {
        grep -v '^✔' "$log" | tail -40; rm -f "$log"; echo "docs-build: FAIL (lake build in manual/)"; exit 1; }
    else
      grep -v '^✔' "$log" | tail -40; rm -f "$log"; echo "docs-build: FAIL (lake build in manual/)"; exit 1
    fi
  fi
  if grep -qE '^(⚠|warning:)' "$log"; then
    grep -E -A4 '^(⚠|warning:)' "$log" | head -40; rm -f "$log"; echo "docs-build: FAIL (warnings in the manual's build)"; exit 1
  fi
  rm -f "$log"
  echo "== role checks (manual/tests/RoleChecks.lean)"
  role_checks || { echo "docs-build: FAIL (role checks)"; exit 1; }
  echo "== ideil-manual --output _out"
  rm -rf manual/_out
  (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" exe ideil-manual --output _out) | tail -3
  glog="$(mktemp "${TMPDIR:-/tmp}"/ideil-docs-gen.XXXXXX)"; code=0
  (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" exe ideil-manual --output _out) >"$glog" 2>&1 || code=$?
  tail -3 "$glog"
  why="$(generator_problems "$code" "$glog")"; rm -f "$glog"
  if [ -n "$why" ]; then
    echo "$why" | sed 's/^/   /'
    # where each unresolved tag is used (Verso names the tag, not the file)
    echo "$why" | sed -n "s/^No destination found for tag '\([^']*\)'.*/\1/p" | sort -u | while read -r t; do
      grep -rnF -- "\"$t\"" manual/Manual manual/Manual.lean | sed 's/^/   used at /' | head -5
    done
    echo "docs-build: FAIL (ideil-manual reported errors; no fingerprint written)"; exit 1
  fi
  echo "$fp" >"$stamp"
  echo "   built in $(( $(date +%s) - t0 )) s"
fi

echo "== checks ($site)"
fail=0
for f in -verso-data/pilean-figures/manifest.json Figures/index.html index.html User-Guide/index.html User-Guide/Getting-Started/index.html Architecture/index.html \
         API-Reference/index.html Non-Lean-Surface/index.html -verso-data/ideil-logo.png \
         theme-toggle.js book.css Licences/index.html licenses/README.md licenses/IDEiL-Apache-2.0.txt; do
  [ -s "$site/$f" ] || { echo "   FAIL: $f missing"; fail=1; }
done
grep -q 'data-theme="dark"' "$site/book.css" || { echo "   FAIL: book.css has no dark theme (verso fork without the Manual dark theme?)"; fail=1; }
grep -q 'ideil-hero' "$site/index.html" || { echo "   FAIL: the landing page has no banner"; fail=1; }
ext="$(grep -rhoE '<(script|link)[^>]*(src|href)="https?://[^"]*"' "$site" --include='*.html' | sort -u || true)"
if [ -n "$ext" ]; then echo "   FAIL: pages load from the network:"; echo "$ext" | sed 's/^/     /'; fail=1; fi
# every screenshot a page names is in the site (`:::shot`, from manual/static/shots/)
for img in $(grep -rhoE 'src="shots/[^"]+"' "$site" --include='*.html' | sed 's/^src="//; s/"$//' | sort -u); do
  [ -s "$site/$img" ] || { echo "   FAIL: $img missing"; fail=1; }
done
# every figure's page shows its code as highlighted source: a page that fell back to signatures says
# "Shown by its signature" (PILean's `signatureOnlyText`), as when SubVerso could not find a module's source
figpages="$(find "$site/Figures" -mindepth 2 -name index.html 2>/dev/null | wc -l | tr -d ' ')"
[ "$figpages" -gt 0 ] || { echo "   FAIL: no figure pages under Figures/"; fail=1; }
sigpages="$(grep -rl 'Shown by its signature' "$site/Figures" --include=index.html 2>/dev/null || true)"
if [ -n "$sigpages" ]; then
  echo "   FAIL: figure pages that show signatures instead of highlighted source:"; echo "$sigpages" | sed 's/^/     /'; fail=1
fi
figure_audit "$site" || fail=1
# the release's chapter pages carry the anchors Verso gives the same blocks (proved-pages.py anchors)
/usr/bin/python3 -I -S scripts/proved-pages.py anchors "$site" manual/proved-chapter.json | sed 's/^/   /'
[ "${PIPESTATUS[0]}" = 0 ] || { echo "   FAIL: an anchor of the release's chapter pages is not on its block in the Verso chapter"; fail=1; }
bad="$(example_messages "$site")"
if [ -n "$bad" ]; then echo "   FAIL: Lean examples with a warning or an error:"; echo "$bad" | sed 's/^/     /'; fail=1; fi
pages="$(find "$site" -name index.html | wc -l | tr -d ' ')"
[ "$fail" = 0 ] || { echo "docs-build: FAIL"; exit 1; }
# the coverage gate (every FEATURES row has a section; the generated references are current);
# IDEIL_DOCS_COVERAGE=off skips it
if [ "${IDEIL_DOCS_COVERAGE:-on}" != off ]; then
  bash scripts/docs-coverage.sh | sed 's/^/   /' ; [ "${PIPESTATUS[0]}" = 0 ] || { echo "docs-build: FAIL (docs-coverage)"; exit 1; }
fi
echo "docs-build: PASS ($pages pages, $(du -sh "$site" | cut -f1), fingerprint $fp)"
