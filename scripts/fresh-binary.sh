#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Stale-binary guard of the test drivers: a flow must not run against a binary built from other
# sources than the checkout's (GUI_DRIVE_NOBUILD, GUI_DRIVE_BIN and the bundle flows skip the build).
# A binary of the checkout's build (.lake/build/bin/<target>) is fresh when Lake's own trace says the
# target needs no rebuild (`lake build --no-build <target>`, by content: a file only touched is not a
# change); any other binary (a copy in a work folder, a bundle's Contents/MacOS/IDEiL) is fresh when
# it has the content of one of the build's GUI binaries (ideil-gui, ideil-gui-product) that is itself
# fresh: the same normalised sha256 (scripts/build-manifest.py normal: the bytes before the code
# signature, the identity slot reset), so a byte-identical copy passes whatever its modification time
# and a bundle's stamped and signed copy passes, while a copy of an older build is refused however new
# its time. A bundle's GUI program (`<app>/Contents/MacOS/IDEiL`) is also fresh when its bundle was
# built from the checkout's sources as they are now (`bundle_fresh`): a bundle builds in its own copy
# of the checkout and leaves the checkout's build folder as it was, so its program need not be the
# content of that folder's build. A fresh verdict is kept (/tmp/ideil-fresh-binary/) under a key of
# every source the build can read that `git diff` does not report (`key`): the binary's modification
# time, the commit, the working tree's diff, the content of the untracked source files and of the
# ignored ones at the checkout's top and in the folders that hold its tracked sources (outside the
# .lake folders), the content of the files the index marks assume-unchanged or
# skip-worktree, and for each package of .lake/packages its revision, diff, untracked sources and
# marked files; a binary's normalised hash is kept for its path, size and time. So parallel flows ask
# Lake and hash a binary once. The key reads git's view of each tree: a change to a file of a package
# that is not a git checkout, or to a source outside the source folders the checkout tracks, does not
# change it (Lake's own trace, which the verdict asks first, still sees it).
#   bash scripts/fresh-binary.sh <binary>   exit 0 fresh, 1 stale (the reason on stderr)
#   bash scripts/fresh-binary.sh --selftest
# Environment: GUI_DRIVE_STALE_OK=1 accepts a stale binary with a note (a deliberate run against an old
# build, as the flicker check's comparison with the product before a fix).
# Shell, not Lean: it runs before the app it checks, from the drivers that are shell scripts.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

# lake_fresh <target>: whether Lake would rebuild nothing of <target> (the toolchain's own lake,
# never elan's proxy: HOME may be a scratch home here).
lake_fresh() {
  ( source "$here/env.sh" >/dev/null 2>&1 || exit 2
    cd "$root" && "${IDEIL_SUITE_TOOLCHAIN_DIR:?}/bin/lake" build --no-build "$1" >/dev/null 2>&1 )
}

# normal <file>: the file's normalised sha256 (scripts/build-manifest.py normal), kept in the cache
# for its path, size and modification time; empty when it cannot be read.
normal() {
  local k c=/tmp/ideil-fresh-binary/hash
  k="$( { echo "$1"; stat -f '%z %Fm' "$1" 2>/dev/null; } | shasum | cut -c1-40)"
  [ -s "$c/$k" ] && { cat "$c/$k"; return 0; }
  mkdir -p "$c" && python3 -I "$here/build-manifest.py" normal "$1" 2>/dev/null | tee "$c/$k.$$" \
    && mv -f "$c/$k.$$" "$c/$k" 2>/dev/null
  rm -f "$c/$k.$$"
}

# bundle_fresh <binary>: 0 when <binary> is the GUI program of a bundle of the checkout's sources as
# they are now: the bundle's BUILD-OUTPUTS.json records the program's normalised sha256, and the
# bundle's src/MANIFEST lists exactly the files, with the same sha256 and size, that
# scripts/identity.sh source lists for the checkout now (the shipped source, tracked and untracked).
bundle_fresh() {
  local bin="$1" app res t ok=1
  case "$bin" in */Contents/MacOS/IDEiL) ;; *) return 1 ;; esac
  app="${bin%/Contents/MacOS/IDEiL}"; res="$app/Contents/Resources"
  [ -f "$res/BUILD-OUTPUTS.json" ] && [ -f "$res/src/MANIFEST" ] || return 1
  python3 -I -S - "$res/BUILD-OUTPUTS.json" "$(normal "$bin")" <<'PY' || return 1
import json, sys
entry = json.load(open(sys.argv[1])).get("files", {}).get("Contents/MacOS/IDEiL", {})
sys.exit(0 if sys.argv[2] and entry.get("sha256") == sys.argv[2] else 1)
PY
  t="$(mktemp -d /tmp/fresh-binary-src.XXXXXX)"
  if ( cd "$root" && bash scripts/identity.sh source "$t/src" >/dev/null 2>&1 ) \
      && cmp -s <(sed 1d "$t/src/MANIFEST") <(sed 1d "$res/src/MANIFEST"); then ok=0; fi
  chmod -R u+w "$t" 2>/dev/null; rm -rf "$t"
  return $ok
}

# verdict <binary>: 0 fresh, 1 stale with the reason on stdout.
verdict() {
  local bin="$1" t tb h
  [ -f "$bin" ] || { echo "no binary at $bin"; return 1; }
  case "$bin" in
    "$root"/.lake/build/bin/*)
      t="$(basename "$bin")"
      lake_fresh "$t" && return 0
      echo "$bin is older than its sources (lake build $t would rebuild it)"; return 1 ;;
  esac
  h="$(normal "$bin")"
  [ -n "$h" ] || { echo "$bin could not be read"; return 1; }
  for t in ideil-gui ideil-gui-product; do
    tb="$root/.lake/build/bin/$t"
    [ -f "$tb" ] && [ "$(normal "$tb")" = "$h" ] || continue
    lake_fresh "$t" && return 0
    echo "$bin is this checkout's $t, which is older than its sources (lake build $t would rebuild it)"
    return 1
  done
  bundle_fresh "$bin" && return 0
  echo "$bin is not the content of this checkout's GUI build (ideil-gui, ideil-gui-product), nor the program of a bundle of its sources as they are now"
  return 1
}

# untracked <root>: the path and sha256 of each untracked, not ignored source file of the checkout
# <root> (Lean, C and Objective-C sources, lakefiles, manifests), sorted: a module a tracked file
# imports can be such a file, and its content changes the build as much as a tracked file's.
untracked() {
  ( cd "$1" && git ls-files -z --others --exclude-standard -- '*.lean' '*.c' '*.h' '*.m' \
      'lakefile.lean' 'lakefile.toml' 'lake-manifest.json' 'lean-toolchain' 2>/dev/null \
    | LC_ALL=C sort -z | xargs -0 shasum -a 256 -- 2>/dev/null )
}

# ignored <root>: the path and sha256 of each ignored source file of the checkout <root> (Lean, C and
# Objective-C sources at its top and in the folders that hold its tracked sources), outside every
# .lake folder, sorted: an ignored module can be imported as well as a tracked one.
ignored() {
  local r specs=(':(glob)*.lean' ':(glob)*.c' ':(glob)*.h' ':(glob)*.m') e
  for r in $(cd "$1" && git ls-files -- '*.lean' '*.c' '*.h' '*.m' 2>/dev/null | awk -F/ 'NF > 1 { print $1 }' | sort -u); do
    for e in lean c h m; do specs+=(":(glob)$r/**/*.$e"); done
  done
  ( cd "$1" && git ls-files -z --others --ignored --exclude-standard -- "${specs[@]}" 2>/dev/null \
    | tr '\0' '\n' | grep -v '\(^\|/\)\.lake/' | LC_ALL=C sort | while IFS= read -r p; do shasum -a 256 -- "$p"; done )
}

# marked <root>: the path and sha256 of each file the index of the checkout <root> marks
# assume-unchanged (a lower-case tag of `git ls-files -v`) or skip-worktree (`S`): `git diff` does not
# look at their content.
marked() {
  ( cd "$1" && git ls-files -v -z 2>/dev/null | while IFS= read -r -d '' rec; do
      case "${rec%% *}" in [a-z]|S) p="${rec#* }"; echo "$p"; shasum -a 256 -- "$p" 2>/dev/null ;; esac
    done )
}

# tree_state <root>: what `key` reads of one git checkout: its commit, its diff, its untracked and
# ignored sources and its marked files.
tree_state() {
  git -C "$1" rev-parse HEAD 2>/dev/null
  git -C "$1" diff HEAD 2>/dev/null
  untracked "$1"; ignored "$1"; marked "$1"
}

# key <binary> [root]: the cache key of a verdict: the binary, its modification time, the state of the
# checkout <root> (default this one) and of each package of its .lake/packages (`tree_state`), and
# for a bundle's program its bundle's source manifest and output manifest.
key() {
  local res="${1%/Contents/MacOS/IDEiL}/Contents/Resources" r="${2:-$root}" p
  { echo "$1"; stat -f %m "$1" 2>/dev/null
    tree_state "$r"
    for p in "$r"/.lake/packages/*/; do
      [ -e "$p/.git" ] || { echo "$p: not a git checkout"; continue; }
      echo "$p"; tree_state "$p"
    done
    case "$1" in */Contents/MacOS/IDEiL) cat "$res/src/MANIFEST" "$res/BUILD-OUTPUTS.json" 2>/dev/null ;; esac
  } | shasum | cut -c1-40
}

# check <binary>: the guard itself (cache, verdict, override); its exit status.
check() {
  local bin="$1" k why cache=/tmp/ideil-fresh-binary
  k="$(key "$bin")"
  [ -f "$cache/$k" ] && return 0
  if why="$(verdict "$bin")"; then mkdir -p "$cache" && : >"$cache/$k"; return 0; fi
  if [ "${GUI_DRIVE_STALE_OK:-0}" = 1 ]; then
    echo "fresh-binary: note: running a stale binary on purpose (GUI_DRIVE_STALE_OK=1): $why" >&2
    return 0
  fi
  echo "fresh-binary: REFUSED: $why; build it, or set GUI_DRIVE_STALE_OK=1 to run it on purpose" >&2
  return 1
}

# selftest: a fresh build binary passes; a byte-identical copy of it passes with an older time; a
# copy with one byte of its code changed is refused with a newer time; another file is refused; the
# override lets a refused one run; a bundle's program is judged by its bundle's sources; the cache key
# follows the content of an untracked source file, of an ignored source file, of a file marked
# assume-unchanged or skip-worktree, and a package's commit and edits, and not an ignored file that
# is no source.
selftest() {
  local ok=1 d c bin="$root/.lake/build/bin/ideil-gui"
  [ -f "$bin" ] || { echo "fresh-binary: selftest SKIP (no ideil-gui built)"; return 0; }
  d="$(mktemp -d /tmp/fresh-binary-selftest.XXXXXX)"
  if lake_fresh ideil-gui; then
    check "$bin" 2>/dev/null || { echo "  FAIL: the fresh build binary was refused"; ok=0; }
    cp -c "$bin" "$d/same"; touch -t 200001010000 "$d/same"
    GUI_DRIVE_STALE_OK=0 check "$d/same" 2>/dev/null \
      || { echo "  FAIL: a byte-identical copy with an older time was refused"; ok=0; }
  else echo "  (the build is not fresh here: its own case and its copy's are not checked)"; fi
  cp -c "$bin" "$d/changed"
  # one byte of its code made different (Z, or Y where the program already holds a Z)
  if [ "$(dd if="$d/changed" bs=1 skip=65536 count=1 2>/dev/null)" = Z ]; then c=Y; else c=Z; fi
  printf '%s' "$c" | dd of="$d/changed" bs=1 seek=65536 conv=notrunc 2>/dev/null
  touch "$d/changed"
  GUI_DRIVE_STALE_OK=0 check "$d/changed" 2>/dev/null \
    && { echo "  FAIL: a copy with other content and a newer time was accepted"; ok=0; }
  printf 'x' >"$d/IDEiL"; touch -t 200001010000 "$d/IDEiL"
  GUI_DRIVE_STALE_OK=0 check "$d/IDEiL" 2>/dev/null && { echo "  FAIL: an old binary was accepted"; ok=0; }
  GUI_DRIVE_STALE_OK=1 check "$d/IDEiL" 2>/dev/null || { echo "  FAIL: the override did not let it run"; ok=0; }
  # a bundle of the checkout's sources as they are now (its program built elsewhere) is fresh; one
  # whose source manifest differs, or whose outputs record another program, is not
  local app="$d/T.app" h
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  printf 'a program built in a copy of the checkout %s\n' "$$" >"$app/Contents/MacOS/IDEiL"
  ( cd "$root" && bash scripts/identity.sh source "$app/Contents/Resources/src" >/dev/null 2>&1 )
  h="$(normal "$app/Contents/MacOS/IDEiL")"
  printf '{"files": {"Contents/MacOS/IDEiL": {"sha256": "%s"}}}\n' "$h" >"$app/Contents/Resources/BUILD-OUTPUTS.json"
  GUI_DRIVE_STALE_OK=0 check "$app/Contents/MacOS/IDEiL" 2>/dev/null \
    || { echo "  FAIL: the program of a bundle of the current sources was refused"; ok=0; }
  chmod u+w "$app/Contents/Resources/src/MANIFEST"; echo "0  0  Ideil.lean" >>"$app/Contents/Resources/src/MANIFEST"
  GUI_DRIVE_STALE_OK=0 check "$app/Contents/MacOS/IDEiL" 2>/dev/null \
    && { echo "  FAIL: a bundle of other sources was accepted"; ok=0; }
  printf '{"files": {"Contents/MacOS/IDEiL": {"sha256": "0"}}}\n' >"$app/Contents/Resources/BUILD-OUTPUTS.json"
  bundle_fresh "$app/Contents/MacOS/IDEiL" && { echo "  FAIL: a bundle that records another program was accepted"; ok=0; }
  # the cache key: each source the build can read that git diff does not report changes it (an
  # untracked source, an ignored source, a file marked assume-unchanged or skip-worktree, a package's
  # commit and its edits), and an ignored file that is no source does not
  local g="$d/repo" pk k0 k1 k2 k3 k4 k5 k6 k7 k8 k9 gq=(git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false)
  mkdir -p "$g/Src" && git -C "$g" init -q 2>/dev/null && printf 'x\n' >"$g/A.lean" && printf 'y\n' >"$g/Src/C.lean" \
    && printf 'B.lean\nSrc/Gen.lean\nnotes.txt\n.lake/\n' >"$g/.gitignore" && "${gq[@]}" -C "$g" add -A \
    && "${gq[@]}" -C "$g" commit -q -m t
  pk="$g/.lake/packages/dep"
  mkdir -p "$pk" && git -C "$pk" init -q && printf 'p\n' >"$pk/P.lean" && "${gq[@]}" -C "$pk" add -A \
    && "${gq[@]}" -C "$pk" commit -q -m t
  printf 'bin' >"$d/bin"
  k0="$(key "$d/bin" "$g")"; printf 'def b := 1\n' >"$g/New.lean"; k1="$(key "$d/bin" "$g")"
  printf 'def b := 2\n' >"$g/New.lean"; k2="$(key "$d/bin" "$g")"
  printf 'notes\n' >"$g/notes.txt"; k3="$(key "$d/bin" "$g")"
  printf 'def g := 1\n' >"$g/Src/Gen.lean"; k4="$(key "$d/bin" "$g")"
  git -C "$g" update-index --assume-unchanged A.lean; printf 'changed\n' >"$g/A.lean"; k5="$(key "$d/bin" "$g")"
  git -C "$g" update-index --skip-worktree Src/C.lean; printf 'changed\n' >"$g/Src/C.lean"; k6="$(key "$d/bin" "$g")"
  printf 'edited\n' >"$pk/P.lean"; k7="$(key "$d/bin" "$g")"
  "${gq[@]}" -C "$pk" commit -q -am t2; k8="$(key "$d/bin" "$g")"
  printf 'new\n' >"$pk/Q.lean"; k9="$(key "$d/bin" "$g")"
  [ "$k0" != "$k1" ] && [ "$k1" != "$k2" ] || { echo "  FAIL: the cache key does not follow an untracked source file's content"; ok=0; }
  [ "$k2" = "$k3" ] || { echo "  FAIL: the cache key follows an ignored file that is no source"; ok=0; }
  [ "$k3" != "$k4" ] || { echo "  FAIL: the cache key does not follow an ignored source file"; ok=0; }
  [ "$k4" != "$k5" ] || { echo "  FAIL: the cache key does not follow a file marked assume-unchanged"; ok=0; }
  [ "$k5" != "$k6" ] || { echo "  FAIL: the cache key does not follow a file marked skip-worktree"; ok=0; }
  [ "$k6" != "$k7" ] || { echo "  FAIL: the cache key does not follow an edit in a package"; ok=0; }
  [ "$k7" != "$k8" ] || { echo "  FAIL: the cache key does not follow a package's commit"; ok=0; }
  [ "$k8" != "$k9" ] || { echo "  FAIL: the cache key does not follow an untracked source in a package"; ok=0; }
  chmod -R u+w "$d"
  rm -rf "$d"
  [ $ok = 1 ] && echo "fresh-binary: selftest PASS" || { echo "fresh-binary: selftest FAIL"; return 1; }
}

case "${1:-}" in
  --selftest) selftest ;;
  "") echo "usage: fresh-binary.sh <binary> | --selftest" >&2; exit 2 ;;
  *) check "$1" ;;
esac
