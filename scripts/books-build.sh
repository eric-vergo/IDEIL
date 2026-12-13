#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the Lean books IDEiL bundles, offline, with IDEiL's Verso pipeline.
#
#   bash scripts/books-build.sh [--fetch] [--force] [--fingerprint] [--sizes] [book…]
#   bash scripts/books-build.sh --selftest   the refusal of links in a copied source (scratch only)
#
# Books (default: both): `reference`, the Lean Language Reference (leanprover/reference-manual,
# tag v4.36.0), and `tpil`, Theorem Proving in Lean 4 (leanprover/theorem_proving_in_lean4,
# master at 2ef2a3e, its first revision whose generator uses the Verso and Lean 4.36 document API;
# the text is that of Lean 4.33 / 4.34: its book is built on IDEiL's 4.36.0 toolchain and the
# forks, its examples on Lean 4.34.0, an installed toolchain whose definitions match the text,
# where 4.35.0 changed `Decidable`). Both are Apache-2.0 at repository level
# (docs/design/library-and-books.md). Everything lives under IDEIL_BOOKS_DIR (default <repo>/.lake/books):
#   src/<book>    the pinned shallow source, fetched by --fetch only (the one network access);
#   build/<book>  a copy of it, patched (below), with its own .lake: the forks of verso and
#                 subverso at the manual's pins (manual/lake-manifest.json) and their dependencies,
#                 as APFS clones of manual/.lake/packages (built once by scripts/docs-build.sh),
#                 so Lake fetches nothing; a new setup keeps the .lake folders, so a rebuild is
#                 incremental;
#   site/<book>   the generated site (html-multi), with .fingerprint.
# The patches, applied to the copy only: the requires of verso and subverso point at the forks
# and the manifest at their pinned revisions; the analytics script each book's page head loads
# from the network is dropped; the root-absolute "/static/…" paths become relative (the sites
# are served under a path prefix); the Reference's links into the separate tutorials site (a
# package outside the bundle) become plain links to the published tutorials, and its remote
# cross-reference configuration is empty; TPIL's remote one too (it names no remote); TPIL's
# example extraction keeps ELAN_HOME and calls `elan run` without `--install`, so it uses the
# installed toolchain and never downloads one.
# After generating, `ideil-book-links` (manual/BookLinks.lean) adds the "Open in Scratchpad"
# links after the Lean code blocks, and the site is checked: its landing page, the links, no
# script or stylesheet from the network, no root-absolute asset path.
# Freshness: the fingerprint is the pinned revision, this script, the forks' pins and the link
# writer's sources; a site with the same fingerprint is "fresh" and not rebuilt (unless --force).
# --fingerprint prints each book's fingerprint and exits; --sizes prints each built site's size
# (apparent bytes: APFS clones share blocks, so allocated sizes mislead).
# The copy of a source keeps its symbolic links as they are, and the setup later removes and writes
# below `.lake`, `book/.lake` and `examples/.lake` of the copy: a link at one of those paths, or at
# `.lake/packages`, `book` or `examples`, is refused right after the copy (source_links), so no
# removal of the setup goes through a link that the downloaded source holds.
# Exit status: 0 when every book is fresh or built and checked, 1 on a failure, 2 on bad usage.
# Shell, not Lean: it orchestrates git, lake and the books' own generators on third-party trees,
# and must run without a built IDEiL; the one JSON edit uses Python's standard library.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
lake="${ELAN_HOME:-$IDEIL_REAL_HOME/.elan}/bin/lake"
dir="${IDEIL_BOOKS_DIR:-$root/.lake/books}"
fetch=0; force=0; printfp=0; sizes=0; selftest=0; books=""
for a in "$@"; do
  case "$a" in
    --fetch) fetch=1 ;;
    --force) force=1 ;;
    --fingerprint) printfp=1 ;;
    --sizes) sizes=1 ;;
    --selftest) selftest=1 ;;
    reference|tpil) books="$books $a" ;;
    -h|--help) sed -n '4,42p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--fetch] [--force] [--fingerprint] [--sizes] [--selftest] [reference|tpil]…" >&2; exit 2 ;;
  esac
done
books="${books:-reference tpil}"
tpil_examples_toolchain="leanprover/lean4:v4.34.0"

# pin BOOK: prints "<url> <ref> <revision>" of BOOK's pinned source.
pin() {
  case "$1" in
    reference) echo "https://github.com/leanprover/reference-manual.git v4.36.0 496fa422a51fb9e721b34d08fa5f5c340f54767c" ;;
    tpil) echo "https://github.com/leanprover/theorem_proving_in_lean4.git master 2ef2a3e43cb53a141bd4ef54948ff37de6feb133" ;;
  esac
}
# fork_pins: prints the manual's pins of verso and subverso (the revisions the books build on).
fork_pins() {
  python3 -I -c 'import json,sys
for p in json.load(open(sys.argv[1]))["packages"]:
    if p["name"] in ("verso", "subverso"): print(p["name"], p["url"], p["rev"])' manual/lake-manifest.json
}
# fingerprint BOOK: the hash of everything BOOK's site depends on that is not in its source tree.
fingerprint() {
  { pin "$1"; fork_pins; cat lean-toolchain
    for f in scripts/books-build.sh manual/BookLinks.lean Ideil/Project/BookLinks.lean Ideil/Core/Url.lean \
             Ideil/UI/Scratch.lean; do shasum -a 256 "$f"; done; } | shasum -a 256 | cut -d' ' -f1
}
# setup_print BOOK: the hash of what BOOK's build tree is made from (the pin, this script, the forks).
setup_print() { { pin "$1"; fork_pins; shasum -a 256 scripts/books-build.sh; } | shasum -a 256 | cut -d' ' -f1; }
# fetch_src BOOK: a shallow clone of BOOK's pinned revision in src/BOOK (no-op when it is there).
fetch_src() {
  local url ref rev s="$dir/src/$1"; read -r url ref rev <<<"$(pin "$1")"
  if [ -d "$s/.git" ] && [ "$(git -C "$s" rev-parse HEAD)" = "$rev" ]; then return 0; fi
  if [ "$fetch" = 0 ]; then
    echo "books-build: $1: no source in $s (run with --fetch: a shallow clone of $url at $rev)" >&2; return 1
  fi
  rm -rf "$s"; mkdir -p "$s"
  git -C "$s" init -q && git -C "$s" remote add origin "$url"
  git -C "$s" fetch -q --depth 1 origin "$rev" && git -C "$s" checkout -q FETCH_HEAD
  [ "$(git -C "$s" rev-parse HEAD)" = "$rev" ] || { echo "books-build: $1: fetched the wrong revision" >&2; return 1; }
}
# patch_manifest FILE NAMES: FILE's packages become the manual's entries for NAMES (space-separated;
# `all`: every package of the manual except IDEiL's own), verso and subverso not inherited.
patch_manifest() {
  python3 -I - "$1" "$2" manual/lake-manifest.json <<'PY'
import json, sys
"""Rewrite a Lake manifest's packages from the manual's (the forks and their dependencies)."""
path, names, manual = sys.argv[1], sys.argv[2].split(), sys.argv[3]
own = {"ideil"}
pkgs = [dict(p) for p in json.load(open(manual))["packages"]
        if p["name"] not in own and ("all" in names or p["name"] in names)]
for p in pkgs:
    p["inherited"] = p["name"] not in ("verso", "subverso")
m = json.load(open(path))
m["packages"] = pkgs
with open(path, "w") as f:
    json.dump(m, f, indent=1, ensure_ascii=False)
    f.write("\n")
PY
}
# edit FILE OLD NEW: replace the exact text OLD by NEW in FILE; fails when OLD is not there.
edit() {
  python3 -I - "$@" <<'PY'
import sys
"""Replace one exact text in a file, or fail."""
path, old, new = sys.argv[1:4]
s = open(path, encoding="utf-8").read()
if old not in s:
    sys.exit(f"books-build: {path}: expected text not found: {old[:60]!r}")
open(path, "w", encoding="utf-8").write(s.replace(old, new))
PY
}
# packages DEST NAMES: APFS clones of manual/.lake/packages/<name> into DEST (a .lake/packages).
packages() {
  local d="$1"; shift; mkdir -p "$d"
  for p in "$@"; do
    [ -d "manual/.lake/packages/$p" ] || { echo "books-build: manual/.lake/packages/$p missing (run scripts/docs-build.sh once)" >&2; return 1; }
    rm -rf "${d:?}/$p"; cp -c -R "manual/.lake/packages/$p" "$d/$p"
  done
}
# source_links B: status 1, naming it, when a path of the copied source B that the setup removes or
# writes below is a symbolic link (the copy keeps the source's links).
source_links() {
  local p
  for p in .lake .lake/packages book book/.lake examples examples/.lake; do
    if [ -L "$1/$p" ]; then
      echo "books-build: $1/$p is a symbolic link in the source: refused (nothing is removed through it)" >&2
      return 1
    fi
  done
}
# selftest_links: source_links on scratch trees: a clean copy passes; a link at each checked path
# fails, and the folder the link names keeps its file.
selftest_links() {
  local t p n=0 bad=0; t="$(mktemp -d "${TMPDIR:-/tmp}/books-selftest.XXXXXX")"
  mkdir -p "$t/outside" "$t/clean/book/.lake" "$t/clean/examples" "$t/clean/.lake/packages"
  echo keep >"$t/outside/precious"
  source_links "$t/clean" || { echo "books-build selftest: FAIL a clean copy was refused"; bad=1; }
  for p in .lake .lake/packages book book/.lake examples examples/.lake; do
    n=$((n + 1)); mkdir -p "$t/c$n/$(dirname "$p")"; ln -s "$t/outside" "$t/c$n/$p"
    if source_links "$t/c$n" 2>/dev/null; then echo "books-build selftest: FAIL a link at $p passed"; bad=1; fi
  done
  [ -f "$t/outside/precious" ] || { echo "books-build selftest: FAIL the linked folder lost its file"; bad=1; }
  /bin/rm -rf "$t"
  [ "$bad" = 0 ] && echo "books-build selftest: PASS ($n planted links refused, a clean copy passed)"
  return "$bad"
}
if [ "$selftest" = 1 ]; then selftest_links; exit $?; fi
# setup BOOK: build/BOOK from src/BOOK with the patches; existing .lake folders are kept.
setup() {
  local b="$dir/build/$1" keep="$dir/build/.keep-$1" sp; sp="$(setup_print "$1")"
  if [ -f "$b/.ideil-setup" ] && [ "$(cat "$b/.ideil-setup")" = "$sp" ]; then return 0; fi
  echo "== $1: setting up $b"
  rm -rf "$keep"; mkdir -p "$keep"
  [ -d "$b/.lake" ] && mv "$b/.lake" "$keep/root"
  [ -d "$b/book/.lake" ] && mv "$b/book/.lake" "$keep/book"
  [ -d "$b/examples/.lake" ] && mv "$b/examples/.lake" "$keep/examples"
  rm -rf "$b"; mkdir -p "$dir/build"; cp -c -R "$dir/src/$1" "$b"; source_links "$b" || return 1; rm -rf "$b/.git"
  local deps="verso subverso illuminate Cli plausible MD4Lean"
  case "$1" in
    reference)
      [ -d "$keep/root" ] && mv "$keep/root" "$b/.lake"
      edit "$b/lakefile.lean" 'require versowebcomponents from git "https://github.com/leanprover/verso-web-components"@"main"
' ''
      edit "$b/lakefile.lean" 'require verso from git "https://github.com/leanprover/verso.git"@"main"' \
        'require subverso from git "https://github.com/eric-vergo/subverso"@"release/verso-v4.36.0"
require verso from git "https://github.com/eric-vergo/verso"@"release/v4.36.0"'
      patch_manifest "$b/lake-manifest.json" all
      edit "$b/Main.lean" 'extraHead := #[plausible, staticJs, staticCss]' 'extraHead := #[staticJs, staticCss]'
      edit "$b/Main.lean" 'logo := some "/static/lean_logo.svg"' 'logo := some "static/lean_logo.svg"'
      # the tutorials are a separate site: plain links to the published one
      python3 -I - "$b/Manual" <<'PY'
import pathlib, re, sys
"""Turn the Reference's cross-references into the tutorials site into plain links."""
pat = re.compile(r'\{ref "[^"]*" \(remote := "tutorials"\)\}\[([^\]]*)\]')
for f in pathlib.Path(sys.argv[1]).rglob("*.lean"):
    s = f.read_text(encoding="utf-8")
    t = pat.sub(r"[\1](https://lean-lang.org/doc/tutorials/4.36.0/)", s)
    if t != s:
        f.write_text(t, encoding="utf-8")
PY
      echo '{"version":0,"sources":{}}' >"$b/ideil-remotes.json"
      packages "$b/.lake/packages" $deps ;;
    tpil)
      [ -d "$keep/book" ] && mv "$keep/book" "$b/book/.lake"
      [ -d "$keep/examples" ] && mv "$keep/examples" "$b/examples/.lake"
      cp lean-toolchain "$b/book/lean-toolchain"; echo "$tpil_examples_toolchain" >"$b/examples/lean-toolchain"
      [ -d "${ELAN_HOME:-$IDEIL_REAL_HOME/.elan}/toolchains/$(echo "$tpil_examples_toolchain" | sed 's|/|--|; s|:|---|')" ] || {
        echo "books-build: tpil: the toolchain $tpil_examples_toolchain is not installed" >&2; return 1; }
      # Lake does not track the examples' toolchain or their extracted JSON: a new setup rebuilds the book
      rm -rf "$b/book/.lake/build" "$b/examples/.lake/build"
      edit "$b/book/lakefile.toml" '[[require]]
name = "verso"
git = "https://github.com/leanprover/verso.git"
rev = "main"' '[[require]]
name = "subverso"
git = "https://github.com/eric-vergo/subverso"
rev = "release/verso-v4.36.0"

[[require]]
name = "verso"
git = "https://github.com/eric-vergo/verso"
rev = "release/v4.36.0"'
      edit "$b/examples/lakefile.toml" 'git = "https://github.com/leanprover/subverso.git"
rev = "main"' 'git = "https://github.com/eric-vergo/subverso"
rev = "release/verso-v4.36.0"'
      patch_manifest "$b/book/lake-manifest.json" all
      patch_manifest "$b/examples/lake-manifest.json" subverso
      edit "$b/book/Main.lean" '  extraHead := #[plausible]
' ''
      sed -i '' 's|"/static/|"static/|g' "$b/book/Main.lean"
      echo '{"version":0,"sources":{}}' >"$b/book/verso-sources.json"
      sed -i '' 's/"ELAN", "ELAN_HOME", //; s/"run", "--install", toolchain/"run", toolchain/g' "$b/book/TPiL/Examples.lean"
      ! grep -q -- '--install\|"ELAN_HOME"' "$b/book/TPiL/Examples.lean" || { echo "books-build: tpil: the Examples patch did not apply" >&2; return 1; }
      packages "$b/book/.lake/packages" $deps
      packages "$b/examples/.lake/packages" subverso ;;
  esac
  rm -rf "$keep"
  echo "$sp" >"$b/.ideil-setup"
}
# generate BOOK: build BOOK and write its HTML to build/BOOK/<…>/_out/html-multi; prints that path.
# Status 1, with Lake's output on stderr and no path printed, as soon as a step fails (`set -e` does
# not act inside a function whose status is tested, so each step's status is checked here).
generate() {
  local b="$dir/build/$1"
  case "$1" in
    reference)
      (cd "$b" && "$lake" build generate-manual >&2 && rm -rf _out &&
        "$lake" --quiet exe generate-manual --depth 2 --remote-config ideil-remotes.json --output _out >&2) ||
        return 1
      echo "$b/_out/html-multi" ;;
    tpil)
      (cd "$b/examples" && "$lake" build >&2 && "$lake" build subverso-extract-mod subverso-helper >&2) ||
        return 1
      (cd "$b/book" && "$lake" build >&2 && rm -rf _out && "$lake" exe tpil >&2) || return 1
      echo "$b/book/_out/html-multi" ;;
  esac
}
# check SITE: the generated site is whole and loads nothing from the network; prints the problems.
check() {
  [ -s "$1/index.html" ] || echo "no index.html"
  grep -rhoE '<(script|link)[^>]*(src|href)="(https?:)?//[^"]*"' "$1" --include='*.html' | sort -u | head -5 \
    | sed 's/^/loads from the network: /' || true
  grep -rhoE '<(script|link|img)[^>]*(src|href)="/[^/][^"]*"' "$1" --include='*.html' | sort -u | head -5 \
    | sed 's/^/root-absolute asset path: /' || true
  grep -rhoE '@import[^;]*https?://[^;]*|url\((["'"'"'])?https?://[^)]*\)' "$1" --include='*.css' | sort -u | head -5 \
    | sed 's/^/stylesheet loads from the network: /' || true
  grep -rqF 'class="ideil-scratch-link"' "$1" --include='*.html' || echo "no Open in Scratchpad link"
}

if [ "$printfp" = 1 ]; then for bk in $books; do echo "$bk $(fingerprint "$bk")"; done; exit 0; fi
if [ "$sizes" = 1 ]; then
  for bk in $books; do
    s="$dir/site/$bk"; [ -d "$s" ] || { echo "$bk: not built"; continue; }
    echo "$bk: $(du -skA "$s" | cut -f1) KiB, $(find "$s" -type f | wc -l | tr -d ' ') files, $(find "$s" -name '*.html' | wc -l | tr -d ' ') pages"
  done; exit 0
fi
fail=0
for bk in $books; do
  fp="$(fingerprint "$bk")"; site="$dir/site/$bk"
  if [ "$force" = 0 ] && [ -s "$site/index.html" ] && [ "$(cat "$site/.fingerprint" 2>/dev/null)" = "$fp" ]; then
    echo "books-build: $bk fresh ($fp)"; continue
  fi
  t0=$(date +%s)
  if ! fetch_src "$bk" || ! setup "$bk"; then fail=1; continue; fi
  echo "== $bk: building"
  log="$(mktemp "${TMPDIR:-/tmp}"/ideil-books-$bk.XXXXXX)"
  if ! out="$(generate "$bk" 2>"$log")"; then
    grep -v '^✔' "$log" | tail -30; echo "books-build: $bk: FAIL (build; log $log)"; fail=1; continue
  fi
  (cd manual && "$lake" build ideil-book-links >/dev/null && "$lake" exe ideil-book-links "$out") || {
    echo "books-build: $bk: FAIL (ideil-book-links)"; fail=1; continue; }
  problems="$(check "$out")"
  if [ -n "$problems" ]; then
    echo "$problems" | sed 's/^/   /'; echo "books-build: $bk: FAIL (checks; log $log)"; fail=1; continue
  fi
  rm -f "$log"; rm -rf "$site"; mkdir -p "$dir/site"; cp -c -R "$out" "$site"; echo "$fp" >"$site/.fingerprint"
  echo "books-build: $bk built in $(( $(date +%s) - t0 )) s: $(du -skA "$site" | cut -f1) KiB"
done
[ "$fail" = 0 ] && echo "books-build: PASS" || echo "books-build: FAIL"
exit "$fail"
