#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The record of the manual's style sheets and scripts against the pinned packages' own files
# (docs/design/release-site-assets.md, "The trusted source"): a help for the person who reads a
# change of scripts/site-assets.txt, outside the trusted base.
#   bash tests/build/site_asset_sources.sh [--selftest]
# Every line `file <path>` of the record is of one of two lists of this script:
# - a file of Verso, copied byte for byte (`from_verso`: the site's path and the package's): the
#   record's SHA-256 must be that of the file at the revision that manual/lake-manifest.json pins,
#   read from the git objects of manual/.lake/packages/verso (`git cat-file`), not from its
#   working copy;
# - a file that Verso's Lean code writes (`written`): its bytes are read as text when the record
#   changes, and this script only names it.
# A line of neither list fails, so a new file of the site is put into one of them. Two inline
# scripts are files of Verso too (`inline_from_verso`): each must be a line `script`.
# It fetches nothing. Without the package's folder at the manifest's revision it prints why and
# ends with 0 (a checkout before its first build of the manual); scripts/docs-build.sh runs it
# after every build of the manual, where the folder is there.
# --selftest: a record with one changed digest, and one with a line of neither list, fail.
# Exit status: 0 when every line agrees (or the package is not there), 1 otherwise.
# Shell, not Lean: it compares digests of files of a git repository.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
pkg=manual/.lake/packages/verso

# from_verso: `<the site's path> <the path in Verso>` a line; the fonts are added below
from_verso() {
  cat <<'EOF'
-verso-data/katex/katex.css vendored-js/katex/katex.min.css
-verso-data/katex/katex.js vendored-js/katex/katex.min.js
-verso-data/katex/math.js static-web/math.js
-verso-data/popper.min.js vendored-js/popper/popper.min.js
-verso-data/popper.min.js.map vendored-js/popper/popper.min.js.map
-verso-data/tippy-border.css vendored-js/tippy/border.css
-verso-data/tippy-bundle.umd.min.js vendored-js/tippy/tippy-bundle.umd.min.js
-verso-data/tippy-bundle.umd.min.js.map vendored-js/tippy/tippy-bundle.umd.min.js.map.json
-verso-search/domain-mappers.d.ts static-web/search/domain-mappers.d.ts
-verso-search/elasticlunr.min.js vendored-js/elasticlunr/elasticlunr.js
-verso-search/fuzzysort.d.ts static-web/search/fuzzysort.d.ts
-verso-search/fuzzysort.min.js static-web/search/fuzzysort.min.js
-verso-search/jsconfig.json static-web/search/jsconfig.json
-verso-search/search-box.css static-web/search/search-box.css
-verso-search/search-box.js static-web/search/search-box.js
-verso-search/search-highlight.css static-web/search/search-highlight.css
-verso-search/search-highlight.js static-web/search/search-highlight.js
-verso-search/search-init.js static-web/search/search-init.js
-verso-search/search-page.css static-web/search/search-page.css
-verso-search/search-page.js static-web/search/search-page.js
-verso-search/unicode-input-component.min.js static-web/search/unicode-input-component.min.js
-verso-search/unicode-input.min.js static-web/search/unicode-input.min.js
theme-toggle.js static-web/theme-toggle.js
toc-resize.js static-web/toc-resize.js
EOF
}
# written: the files of the site that Verso's Lean code writes (from its sources and the genre's
# settings; `verso-vars.css` is Verso's static-web/verso-vars.css with a line feed more)
written() { printf '%s\n' book.css verso-vars.css -verso-search/domain-display.css -verso-search/domain-mappers.js -verso-search/search-config.js; }
# inline_from_verso: the files of Verso that a page holds as an inline script
inline_from_verso() { printf '%s\n' static-web/toc-resize-preload.js static-web/theme-preload.js; }

# compare RECORD REV: the lines of RECORD against Verso at the revision REV; prints each
# difference and a last line of counts; returns 1 on a difference
compare() {
  local record="$1" rev="$2" bad=0 same=0 named=0 digest path src got
  while read -r digest kind path; do
    [ "$kind" = file ] || continue
    case "$path" in
      -verso-data/katex/fonts/*) src="vendored-js/katex/fonts/${path##*/}" ;;
      *) src="$(from_verso | awk -v p="$path" '$1 == p { print $2 }')" ;;
    esac
    if [ -n "$src" ]; then
      got="$(git -C "$pkg" cat-file blob "$rev:$src" 2>/dev/null | shasum -a 256 | cut -d' ' -f1)"
      if git -C "$pkg" cat-file -e "$rev:$src" 2>/dev/null && [ "$got" = "$digest" ]; then same=$((same + 1))
      else echo "  FAIL $path: the record has $digest; Verso's $src at $rev has ${got:-no such file}"; bad=1; fi
    elif written | grep -qxF -- "$path"; then named=$((named + 1))
    else echo "  FAIL $path: a file of the record that this script does not know (a file of Verso, or one that its Lean code writes)"; bad=1; fi
  done < <(grep -v '^#' "$record")
  while read -r src; do
    got="$(git -C "$pkg" cat-file blob "$rev:$src" 2>/dev/null | shasum -a 256 | cut -d' ' -f1)"
    if grep -qx "$got  script" "$record"; then same=$((same + 1))
    else echo "  FAIL the record has no line script for Verso's $src at $rev ($got)"; bad=1; fi
  done < <(inline_from_verso)
  echo "  $same lines of the record are files of Verso at $rev, byte for byte; $named files are written by Verso's Lean code"
  return "$bad"
}

rev="$(/usr/bin/python3 -I -S -c 'import json, sys
for p in json.load(open("manual/lake-manifest.json"))["packages"]:
    if p["name"] == "verso":
        print(p["rev"])')"
case "$rev" in *[!0-9a-f]*|"") echo "site-asset-sources: FAIL (manual/lake-manifest.json pins no revision of verso)"; exit 1 ;; esac
if ! git -C "$pkg" cat-file -e "$rev^{commit}" 2>/dev/null; then
  echo "site-asset-sources: not compared (no checkout of Verso at $rev in $pkg; scripts/docs-build.sh compares after a build of the manual)"
  exit 0
fi
if [ "${1:-}" = --selftest ]; then
  T="$(mktemp -d "${TMPDIR:-/tmp}"/ideil-site-asset-sources.XXXXXX)" || exit 2
  trap 'rm -rf "$T"' EXIT
  ok=0
  compare scripts/site-assets.txt "$rev" >/dev/null && echo "  ok   the record of the tree agrees with Verso's files" || { echo "  FAIL the record of the tree"; ok=1; }
  sed 's/^[0-9a-f]\{64\}  file theme-toggle.js$/0000000000000000000000000000000000000000000000000000000000000000  file theme-toggle.js/' scripts/site-assets.txt >"$T/changed"
  compare "$T/changed" "$rev" | grep -q "FAIL theme-toggle.js: the record has 0000" && echo "  ok   a record with another digest of a file of Verso fails" || { echo "  FAIL a changed digest passes"; ok=1; }
  { cat scripts/site-assets.txt; echo "0000000000000000000000000000000000000000000000000000000000000000  file extra.js"; } >"$T/extra"
  compare "$T/extra" "$rev" | grep -q "FAIL extra.js: a file of the record that this script does not know" && echo "  ok   a record with a file of neither list fails" || { echo "  FAIL a file of neither list passes"; ok=1; }
  grep -v '^dc48feb9.*  script$' scripts/site-assets.txt >"$T/inline"
  compare "$T/inline" "$rev" | grep -q "FAIL the record has no line script for Verso's static-web/toc-resize-preload.js" && echo "  ok   a record without the line of an inline script of Verso fails" || { echo "  FAIL a missing inline script passes"; ok=1; }
  [ "$ok" = 0 ] && echo "site-asset-sources selftest: PASS" || echo "site-asset-sources selftest: FAIL"
  exit "$ok"
fi
if compare scripts/site-assets.txt "$rev"; then echo "site-asset-sources: PASS"; else echo "site-asset-sources: FAIL"; exit 1; fi
