#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the blueprint site generator IDEiL ships (the Lake package generator/), offline.
#
#   bash scripts/generator-build.sh [--fetch] [--pins] [--check | --fresh]
#
# generator/lake-manifest.json pins every package the generator is built from: verso-blueprint,
# verso and subverso from the project's forks (the revisions the shared test projects use) and their
# dependencies, among them PILean (which lays out and draws the dependency graph) and LeAnTeX.
# Each must be in generator/.lake/packages/<dir> at its pinned revision; a missing one, and one that
# is there at another revision or with local changes, is filled from a checkout already on this
# machine (a folder at another revision is replaced only when such a checkout is found; otherwise
# the run fails and names the revision the folder is at), in this order:
#   1. the folders in IDEIL_GENERATOR_SOURCES (colon-separated): each holds package checkouts by
#      their Lake folder names (a .lake/packages), or is itself a git clone of one package;
#   2. the main checkout's generator/.lake/packages (when this tree is a git worktree);
#   3. manual/.lake/packages (verso, subverso and the dependencies they share with the manual);
#   4. this checkout's own .lake/packages (pilean, leantex);
#   5. the clones beside this repository (../verso, ../subverso, ../verso-blueprint, ../PILean);
#   6. the shared test projects' packages (/tmp/rok6, /tmp/noper5).
# A checkout at the pinned revision with no local changes is copied as an APFS clone (its build
# comes with it); a git repository that holds the revision is cloned locally and checked out at
# it; a partial clone (one that fetches files on demand) is never a source, and git is told not to
# fetch missing objects on demand. Nothing is fetched from the network unless --fetch is given
# (then a missing package is cloned from its manifest URL). Lake then builds `ideil-vbp-lib` with git limited to local transports and
# no build cache downloads, so a package Lake would fetch stops the build instead.
# verso-slides' copy leaves out the reveal.js theme fonts generated sites do not use (slim_slides).
# Output: generator/.lake/build/lib/libideil_vbp.dylib (printed with its size on the last line).
# --pins prints "<name> <rev>" for each pinned package and exits.
# The library's inputs (generator/lake-manifest.json, generator/lakefile.lean, generator/lean-toolchain)
# are hashed into generator/.lake/build/lib/libideil_vbp.inputs when the library is built. --check
# compares that record with the inputs as they are, without building: exit 0 when they match, 1 when the
# library or its record is missing or the inputs changed (a library built at other pins). --fresh is
# what the gate and `qa.sh --quick` run: --check, a build when it fails, then --check again.
# Exit status: 0 when the library is built, 1 when a pinned package is not on this machine or the
# build fails (the message names the package and the way out), 2 on bad usage.
# Shell, not Lean: it orchestrates git and lake over third-party checkouts and must run before
# any IDEiL binary exists; the manifest is read with Python's standard library.
set -eu
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
lake="${ELAN_HOME:-$IDEIL_REAL_HOME/.elan}/bin/lake"
gen="$root/generator"
fetch=0; pins=0; check=0; fresh=0
for a in "$@"; do
  case "$a" in
    --fetch) fetch=1 ;;
    --pins) pins=1 ;;
    --check) check=1 ;;
    --fresh) fresh=1 ;;
    -h|--help) sed -n '4,39p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--fetch] [--pins] [--check | --fresh]" >&2; exit 2 ;;
  esac
done
lib="$gen/.lake/build/lib/libideil_vbp.dylib"
stamp="$gen/.lake/build/lib/libideil_vbp.inputs"
# inputs_hash: the sha256 of the library's inputs, each file named before its bytes.
inputs_hash() {
  local f
  for f in lake-manifest.json lakefile.lean lean-toolchain; do
    printf '== %s\n' "$f"; cat "$gen/$f"
  done | /usr/bin/shasum -a 256 | awk '{ print $1 }'
}
# check_stamp: whether the library and its record exist and the record names the inputs as they are.
check_stamp() {
  if [ ! -s "$lib" ]; then echo "generator-build: stale (no $lib)"; return 1; fi
  if [ ! -f "$stamp" ]; then echo "generator-build: stale (no record of the inputs $lib was built from)"; return 1; fi
  if [ "$(cat "$stamp")" != "$(inputs_hash)" ]; then
    echo "generator-build: stale ($lib was built from other inputs than generator/'s manifest, lakefile and toolchain)"
    return 1
  fi
  echo "generator-build: fresh ($lib matches generator/'s manifest, lakefile and toolchain)"
}
if [ "$check" = 1 ]; then check_stamp; exit $?; fi
if [ "$fresh" = 1 ]; then
  check_stamp && exit 0
  bash "$0" || exit 1
  check_stamp; exit $?
fi

# packages: prints "<name> <folder> <rev> <url>" for each package of generator/lake-manifest.json.
packages() {
  python3 -I -c 'import json, sys
for p in json.load(open(sys.argv[1]))["packages"]:
    n = p["name"].strip("«»")
    print(n, n, p["rev"], p["url"])' "$gen/lake-manifest.json"
}
if [ "$pins" = 1 ]; then packages | awk '{ print $1, $3 }'; exit 0; fi

# candidates DIR: prints the places a package in folder DIR may be found (see the header).
candidates() {
  local d="$1" s common
  if [ -n "${IDEIL_GENERATOR_SOURCES:-}" ]; then
    IFS=: read -r -a srcs <<<"$IDEIL_GENERATOR_SOURCES"
    for s in "${srcs[@]}"; do [ -n "$s" ] && echo "$s/$d" && echo "$s"; done
  fi
  common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  if [ -n "$common" ] && [ "$(dirname "$common")" != "$root" ]; then
    echo "$(dirname "$common")/generator/.lake/packages/$d"
  fi
  echo "$root/manual/.lake/packages/$d"
  echo "$root/.lake/packages/$d"
  case "$d" in
    verso|subverso) echo "$(dirname "$root")/$d" ;;
    VersoBlueprint) echo "$(dirname "$root")/verso-blueprint" ;;
    pilean) echo "$(dirname "$root")/PILean" ;;
  esac
  echo "/tmp/rok6/.lake/packages/$d"; echo "/tmp/noper5/.lake/packages/$d"
}
# at_rev DIR REV: whether DIR is a git checkout at REV with no local changes.
at_rev() {
  [ -e "$1/.git" ] && [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" = "$2" ] &&
    [ -z "$(git -C "$1" status --porcelain --untracked-files=no 2>/dev/null)" ]
}
# fill NAME DIR REV URL: generator/.lake/packages/DIR at REV, from a local source (or --fetch).
# A folder that is there at another revision (or with local changes) is replaced once a source
# with REV is found, and said so; when none is found it is left as it is and the failure names the
# revision it is at, so a stale folder is never built from and never silently kept.
fill() {
  local name="$1" d="$2" rev="$3" url="$4" dest="$gen/.lake/packages/$2" c had="" was=""
  if at_rev "$dest" "$rev"; then return 0; fi
  if [ -e "$dest" ]; then
    had="$(git -C "$dest" rev-parse HEAD 2>/dev/null || echo "no git revision")"
    [ "$had" = "$rev" ] && had="$rev with local changes"
    was=" (the folder was at $had)"
  fi
  mkdir -p "$gen/.lake/packages"
  while IFS= read -r c; do
    [ -d "$c" ] || continue
    [ "$c" = "$dest" ] && continue
    if at_rev "$c" "$rev" && [ "$(basename "$c")" = "$d" ]; then
      # the copy's remote becomes the manifest's URL, which Lake compares (another spelling, such
      # as a trailing .git, would make it clone the package again)
      rm -rf "$dest"
      cp -c -R "$c" "$dest" && git -C "$dest" remote set-url origin "$url" &&
        { echo "   $name $rev: copied from $c$was"; return 0; }
      rm -rf "$dest"
    fi
    # a partial clone may lack the files of a revision and would fetch them: not a source
    if [ "$(git -C "$c" config --get remote.origin.promisor 2>/dev/null)" = true ]; then continue; fi
    if git -C "$c" rev-parse --git-dir >/dev/null 2>&1 &&
        GIT_NO_LAZY_FETCH=1 git -C "$c" cat-file -e "$rev^{commit}" 2>/dev/null; then
      rm -rf "$dest"
      GIT_NO_LAZY_FETCH=1 git clone -q --no-checkout "$c" "$dest" &&
        GIT_NO_LAZY_FETCH=1 git -C "$dest" checkout -q --detach "$rev" &&
        git -C "$dest" remote set-url origin "$url" &&
        { echo "   $name $rev: cloned from $c$was"; return 0; }
      rm -rf "$dest"
    fi
  done < <(candidates "$d")
  if [ "$fetch" = 1 ]; then
    rm -rf "$dest"
    git clone -q --no-checkout "$url" "$dest" && git -C "$dest" checkout -q --detach "$rev" &&
      { echo "   $name $rev: fetched from $url$was"; return 0; }
    rm -rf "$dest"
  fi
  if [ -n "$had" ] && [ -e "$dest" ]; then
    echo "generator-build: $name: generator/.lake/packages/$d is at $had, generator/lake-manifest.json pins $rev, and no checkout on this machine holds that revision: the folder is left as it is and nothing is built from it" >&2
  fi
  echo "generator-build: $name at $rev is not on this machine (IDEIL_GENERATOR_SOURCES names folders of checkouts; --fetch clones it from $url; scripts/bundle-app.sh --no-generator builds the app without the generator)" >&2
  return 1
}

# The reveal.js theme fonts that verso-slides compiles into the generator and that generated sites do
# not use (they style slide decks; no generated page loads them): left out of the generator's copy of
# verso-slides by a sparse checkout, each folder kept empty so the font list compiles to nothing.
# The bundle's check (scripts/bundle-app.sh, slide_font_problems) fails if any of their files is in
# the library. Source Sans Pro, whose licence text the bundle ships, stays.
slide_fonts="lato montserrat open-sans news-cycle quicksand ubuntu league-gothic"
# slim_slides: the generator's verso-slides without the fonts of $slide_fonts (no change to the
# checkout's revision; `git status` stays clean).
slim_slides() {
  local d="$gen/.lake/packages/verso-slides" f pats=('/*')
  [ -d "$d/.git" ] || [ -f "$d/.git" ] || return 0
  for f in $slide_fonts; do pats+=("!/vendor/reveal.js/dist/theme/fonts/$f/"); done
  # an APFS clone has fresh file times, so git sees every file as possibly changed and refuses to drop
  # one: refresh the index first (its status is of no interest)
  git -C "$d" update-index --refresh >/dev/null 2>&1 || true
  local before after
  before="$(git -C "$d" sparse-checkout list 2>/dev/null | cksum)"
  GIT_NO_LAZY_FETCH=1 git -C "$d" sparse-checkout set --no-cone "${pats[@]}" >/dev/null 2>&1 || {
    echo "generator-build: FAIL (could not leave the slide fonts out of $d)" >&2; return 1; }
  after="$(git -C "$d" sparse-checkout list 2>/dev/null | cksum)"
  # a build made before the fonts were dropped holds them: forget it when the sparse set changed
  [ "$before" = "$after" ] || rm -rf "$d/.lake/build"
  for f in $slide_fonts; do mkdir -p "$d/vendor/reveal.js/dist/theme/fonts/$f"; done
  # self-check: none of the left-out fonts' files is in the folder
  for f in $slide_fonts; do
    if [ -n "$(find "$d/vendor/reveal.js/dist/theme/fonts/$f" -type f 2>/dev/null | head -1)" ]; then
      echo "generator-build: FAIL (slide font $f still in $d)" >&2; return 1; fi
  done
  echo "   verso-slides: theme fonts left out ($slide_fonts)"
}

fail=0
while read -r name d rev url; do fill "$name" "$d" "$rev" "$url" || fail=1; done < <(packages)
[ "$fail" = 0 ] || exit 1
slim_slides || exit 1
echo "== lake build ideil-vbp-lib (generator/, offline)"
log="$(mktemp "${TMPDIR:-/tmp}"/ideil-generator-build.XXXXXX)"
if ! (cd "$gen" && GIT_ALLOW_PROTOCOL=file "$lake" build --no-cache ideil-vbp-lib >"$log" 2>&1); then
  grep -E 'error|cloning|fetching|failed' "$log" | head -20
  echo "generator-build: FAIL (the build; log $log; scripts/bundle-app.sh --no-generator builds the app without the generator)" >&2
  exit 1
fi
rm -f "$log"
[ -s "$lib" ] || { echo "generator-build: FAIL (no $lib)" >&2; exit 1; }
inputs_hash >"$stamp"
echo "generator-build: PASS ($lib, $(stat -f %z "$lib") bytes)"
