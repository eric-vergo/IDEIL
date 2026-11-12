#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the IDEiL manual and check it (the docs gate).
#
#   bash scripts/docs-build.sh [--force] [--fingerprint] [--selftest]
#
# The manual is the Lake package manual/ (Verso's Manual genre on the eric-vergo forks of verso and
# subverso at `sbs`, pinned in manual/lake-manifest.json; it requires IDEiL itself by path for the
# docstrings of the API reference). This script
#   1. computes the fingerprint of its inputs: every manual/**/*.lean, the screenshots in
#      manual/static/, the licence texts in vendor/licenses/, manual/lakefile.lean,
#      manual/lake-manifest.json, manual/lean-toolchain, mac/logo.png, and IDEiL's Lean sources
#      (*.lean under Ideil/ IdeilGui/ and the root), whose docstrings the API
#      reference shows; shasum of the sorted (path, content hash) list;
#   2. when manual/_out/.fingerprint holds that value and the site is there, says "fresh" and stops
#      (unless --force);
#   3. otherwise builds (`lake build` in manual/: a warning fails the gate) and generates the site
#      (`lake exe ideil-manual --output _out`, run in manual/) into manual/_out/html-multi, and
#      writes the fingerprint; the build fails, with no fingerprint written, when the generator
#      exits non-zero or reports an error (an unresolved `{ref}`: "No destination found …",
#      "An error was encountered!");
#   4. checks the site: the landing page, each part, the logo, the local copy of `marked`, the dark
#      theme (theme-toggle.js, the dark rules in book.css), that no page loads a script or a
#      stylesheet from the network, that every screenshot a page shows is in the site, and that no
#      Lean example shows a warning or an error (Verso keeps an example's messages out of the
#      build log and only marks them on the page, so an unused variable would pass unseen);
#   5. runs scripts/docs-coverage.sh (every docs/FEATURES.md row documented, the generated Key and
#      Command References current, every module of Ideil/ and IdeilGui/ described by an
#      Architecture chapter; IDEIL_DOCS_COVERAGE=off skips it).
# --fingerprint prints the fingerprint and exits (bundle-app.sh uses it).
# --selftest runs the generator-log and example-message checks on planted inputs and exits
# (scripts/qa.sh stage docs-selftest; the full mutation, a broken `{ref}` in a chapter, is in
# docs/status/WP6-F5.md).
# Not part of `lake build` of the app; scripts/qa.sh runs it as the stage `docs` (IDEIL_QA_DOCS=off
# skips it). The first build fetches and builds verso (~1 GB under manual/.lake, a few minutes).
# Exit status: 0 when fresh or built and every check passed, 1 on a failed build or check, 2 on a
# bad option.
# Shell, not Lean: it orchestrates lake, shasum and grep over the generated site, and must run
# without a built IDEiL.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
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
# selftest: both checks on planted inputs; exit 0 when each catches what it should and passes the rest.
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
  {
    find manual -name '*.lean' -not -path 'manual/.lake/*' -not -path 'manual/_out/*'
    find manual/static -type f 2>/dev/null
    find vendor/licenses -type f
    printf '%s\n' manual/lakefile.lean manual/lake-manifest.json manual/lean-toolchain mac/logo.png
    find Ideil/ IdeilGui/ -name '*.lean'
    ls ./*.lean | sed 's|^\./||'
  } | LC_ALL=C sort -u | while read -r f; do printf '%s %s\n' "$(shasum -a 256 "$f" | cut -d' ' -f1)" "$f"; done \
    | shasum -a 256 | cut -d' ' -f1
}
fp="$(fingerprint)"
if [ "$printfp" = 1 ]; then echo "$fp"; exit 0; fi

site=manual/_out/html-multi
stamp=manual/_out/.fingerprint
if [ "$force" = 0 ] && [ -f "$site/index.html" ] && [ "$(cat "$stamp" 2>/dev/null)" = "$fp" ]; then
  echo "docs-build: fresh ($fp)"
else
  echo "== lake build (manual/)"
  t0=$(date +%s)
  log="$(mktemp /tmp/ideil-docs-build.XXXXXX)"
  if ! (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" build) >"$log" 2>&1; then
    grep -v '^✔' "$log" | tail -40; rm -f "$log"; echo "docs-build: FAIL (lake build in manual/)"; exit 1
  fi
  if grep -qE '^(⚠|warning:)' "$log"; then
    grep -E -A4 '^(⚠|warning:)' "$log" | head -40; rm -f "$log"; echo "docs-build: FAIL (warnings in the manual's build)"; exit 1
  fi
  rm -f "$log"
  echo "== ideil-manual --output _out"
  rm -rf manual/_out
  (cd manual && "${ELAN_HOME:-$HOME/.elan}/bin/lake" exe ideil-manual --output _out) | tail -3
  glog="$(mktemp /tmp/ideil-docs-gen.XXXXXX)"; code=0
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
for f in index.html User-Guide/index.html User-Guide/Getting-Started/index.html Architecture/index.html \
         API-Reference/index.html Non-Lean-Surface/index.html -verso-data/ideil-logo.png -verso-data/marked.min.js \
         theme-toggle.js book.css Licences/index.html licenses/README.md licenses/IDEiL-Apache-2.0.txt; do
  [ -s "$site/$f" ] || { echo "   FAIL: $f missing"; fail=1; }
done
grep -q 'data-theme="dark"' "$site/book.css" || { echo "   FAIL: book.css has no dark theme (verso fork without the Manual dark theme?)"; fail=1; }
grep -q 'ideil-hero' "$site/index.html" || { echo "   FAIL: the landing page has no banner"; fail=1; }
grep -q -- '-verso-data/marked.min.js' "$site/index.html" || { echo "   FAIL: the pages do not load the local marked.min.js"; fail=1; }
ext="$(grep -rhoE '<(script|link)[^>]*(src|href)="https?://[^"]*"' "$site" --include='*.html' | sort -u || true)"
if [ -n "$ext" ]; then echo "   FAIL: pages load from the network:"; echo "$ext" | sed 's/^/     /'; fail=1; fi
# every screenshot a page names is in the site (`:::shot`, from manual/static/shots/)
for img in $(grep -rhoE 'src="shots/[^"]+"' "$site" --include='*.html' | sed 's/^src="//; s/"$//' | sort -u); do
  [ -s "$site/$img" ] || { echo "   FAIL: $img missing"; fail=1; }
done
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
