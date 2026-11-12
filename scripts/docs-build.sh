#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Build the IDEiL manual and check it (the docs gate).
#
#   bash scripts/docs-build.sh [--force] [--fingerprint]
#
# The manual is the Lake package manual/ (Verso's Manual genre on the eric-vergo forks of verso and
# subverso at `sbs`, pinned in manual/lake-manifest.json; it requires IDEiL itself by path for the
# docstrings of the API reference). This script
#   1. computes the fingerprint of its inputs: every manual/**/*.lean, the screenshots in
#      manual/static/, manual/lakefile.lean,
#      manual/lake-manifest.json, manual/lean-toolchain, mac/logo.png, and IDEiL's Lean sources
#      (*.lean under Ideil/ IdeilGui/ and the root), whose docstrings the API
#      reference shows; shasum of the sorted (path, content hash) list;
#   2. when manual/_out/.fingerprint holds that value and the site is there, says "fresh" and stops
#      (unless --force);
#   3. otherwise builds (`lake build` in manual/: a warning fails the gate) and generates the site
#      (`lake exe ideil-manual --output _out`, run in manual/) into manual/_out/html-multi, and
#      writes the fingerprint;
#   4. checks the site: the landing page, each part, the logo, the local copy of `marked`, the dark
#      theme (theme-toggle.js, the dark rules in book.css), and that no page loads a script or a
#      stylesheet from the network other than Verso's CDN tag for `marked` (harmless: the local copy
#      defines the same global, so the manual works offline),
#      and that every screenshot a page shows is in the site;
#   5. runs scripts/docs-coverage.sh (every docs/FEATURES.md row documented, the generated Key and
#      Command References current, every module outside Ideil/UI and IdeilGui described by an
#      Architecture chapter; IDEIL_DOCS_COVERAGE=off skips it).
# --fingerprint prints the fingerprint and exits (bundle-app.sh uses it).
# Not part of `lake build` of the app; scripts/qa.sh runs it as the stage `docs` (IDEIL_QA_DOCS=off
# skips it). The first build fetches and builds verso (~1 GB under manual/.lake, a few minutes).
# Exit status: 0 when fresh or built and every check passed, 1 on a failed build or check, 2 on a
# bad option.
# Shell, not Lean: it orchestrates lake, shasum and grep over the generated site, and must run
# without a built IDEiL.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
# shellcheck disable=SC1091
source scripts/env.sh
force=0; printfp=0
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    --fingerprint) printfp=1 ;;
    -h|--help) sed -n '5,36p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--force] [--fingerprint]" >&2; exit 2 ;;
  esac
done

# fingerprint: the inputs' paths and content hashes, sorted (LC_ALL=C: the same order everywhere)
fingerprint() {
  {
    find manual -name '*.lean' -not -path 'manual/.lake/*' -not -path 'manual/_out/*'
    find manual/static -type f 2>/dev/null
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
  if ! (cd manual && ~/.elan/bin/lake build) >"$log" 2>&1; then
    grep -v '^✔' "$log" | tail -40; rm -f "$log"; echo "docs-build: FAIL (lake build in manual/)"; exit 1
  fi
  if grep -qE '^(⚠|warning:)' "$log"; then
    grep -E -A4 '^(⚠|warning:)' "$log" | head -40; rm -f "$log"; echo "docs-build: FAIL (warnings in the manual's build)"; exit 1
  fi
  rm -f "$log"
  echo "== ideil-manual --output _out"
  rm -rf manual/_out
  (cd manual && ~/.elan/bin/lake exe ideil-manual --output _out) | tail -3
  echo "$fp" >"$stamp"
  echo "   built in $(( $(date +%s) - t0 )) s"
fi

echo "== checks ($site)"
fail=0
for f in index.html User-Guide/index.html User-Guide/Getting-Started/index.html Architecture/index.html \
         API-Reference/index.html Non-Lean-Surface/index.html -verso-data/ideil-logo.png -verso-data/marked.min.js \
         theme-toggle.js book.css; do
  [ -s "$site/$f" ] || { echo "   FAIL: $f missing"; fail=1; }
done
grep -q 'data-theme="dark"' "$site/book.css" || { echo "   FAIL: book.css has no dark theme (verso fork without the Manual dark theme?)"; fail=1; }
grep -q 'ideil-hero' "$site/index.html" || { echo "   FAIL: the landing page has no banner"; fail=1; }
grep -q -- '-verso-data/marked.min.js' "$site/index.html" || { echo "   FAIL: the pages do not load the local marked.min.js"; fail=1; }
ext="$(grep -rhoE '<(script|link)[^>]*(src|href)="https?://[^"]*"' "$site" --include='*.html' | grep -v 'cdn.jsdelivr.net/npm/marked@' | sort -u || true)"
if [ -n "$ext" ]; then echo "   FAIL: pages load from the network:"; echo "$ext" | sed 's/^/     /'; fail=1; fi
# every screenshot a page names is in the site (`:::shot`, from manual/static/shots/)
for img in $(grep -rhoE 'src="shots/[^"]+"' "$site" --include='*.html' | sed 's/^src="//; s/"$//' | sort -u); do
  [ -s "$site/$img" ] || { echo "   FAIL: $img missing"; fail=1; }
done
pages="$(find "$site" -name index.html | wc -l | tr -d ' ')"
[ "$fail" = 0 ] || { echo "docs-build: FAIL"; exit 1; }
# the coverage gate (every FEATURES row has a section; the generated references are current);
# IDEIL_DOCS_COVERAGE=off skips it
if [ "${IDEIL_DOCS_COVERAGE:-on}" != off ]; then
  bash scripts/docs-coverage.sh | sed 's/^/   /' ; [ "${PIPESTATUS[0]}" = 0 ] || { echo "docs-build: FAIL (docs-coverage)"; exit 1; }
fi
echo "docs-build: PASS ($pages pages, $(du -sh "$site" | cut -f1), fingerprint $fp)"
