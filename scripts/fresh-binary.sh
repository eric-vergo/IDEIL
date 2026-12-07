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
# content of that folder's build. A fresh verdict is kept for the binary's modification time, the
# commit, the working tree's diff and the content of its untracked source files, and a binary's
# normalised hash for its path, size and time (/tmp/ideil-fresh-binary/), so parallel flows ask Lake
# and hash a binary once.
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

# key <binary> [root]: the cache key of a verdict: the binary, its modification time, the commit, the
# diff and the untracked sources of the checkout <root> (default this one), and for a bundle's program
# its bundle's source manifest and output manifest.
key() {
  local res="${1%/Contents/MacOS/IDEiL}/Contents/Resources" r="${2:-$root}"
  { echo "$1"; stat -f %m "$1" 2>/dev/null; git -C "$r" rev-parse HEAD 2>/dev/null
    git -C "$r" diff HEAD 2>/dev/null
    untracked "$r"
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
# follows an untracked source file's content and not an ignored file.
selftest() {
  local ok=1 d bin="$root/.lake/build/bin/ideil-gui"
  [ -f "$bin" ] || { echo "fresh-binary: selftest SKIP (no ideil-gui built)"; return 0; }
  d="$(mktemp -d /tmp/fresh-binary-selftest.XXXXXX)"
  if lake_fresh ideil-gui; then
    check "$bin" 2>/dev/null || { echo "  FAIL: the fresh build binary was refused"; ok=0; }
    cp -c "$bin" "$d/same"; touch -t 200001010000 "$d/same"
    GUI_DRIVE_STALE_OK=0 check "$d/same" 2>/dev/null \
      || { echo "  FAIL: a byte-identical copy with an older time was refused"; ok=0; }
  else echo "  (the build is not fresh here: its own case and its copy's are not checked)"; fi
  cp -c "$bin" "$d/changed"
  printf 'Z' | dd of="$d/changed" bs=1 seek=65536 conv=notrunc 2>/dev/null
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
  # the cache key: an untracked source file's content changes it, an ignored file does not
  local g="$d/repo" k0 k1 k2 k3
  mkdir -p "$g" && git -C "$g" init -q 2>/dev/null && printf 'x\n' >"$g/A.lean" && printf 'B.lean\n' >"$g/.gitignore"
  printf 'bin' >"$d/bin"
  k0="$(key "$d/bin" "$g")"; printf 'def b := 1\n' >"$g/New.lean"; k1="$(key "$d/bin" "$g")"
  printf 'def b := 2\n' >"$g/New.lean"; k2="$(key "$d/bin" "$g")"; printf 'y\n' >"$g/B.lean"; k3="$(key "$d/bin" "$g")"
  [ "$k0" != "$k1" ] && [ "$k1" != "$k2" ] && [ "$k2" = "$k3" ] \
    || { echo "  FAIL: the cache key does not follow an untracked source file's content, or follows an ignored file"; ok=0; }
  chmod -R u+w "$d"
  rm -rf "$d"
  [ $ok = 1 ] && echo "fresh-binary: selftest PASS" || { echo "fresh-binary: selftest FAIL"; return 1; }
}

case "${1:-}" in
  --selftest) selftest ;;
  "") echo "usage: fresh-binary.sh <binary> | --selftest" >&2; exit 2 ;;
  *) check "$1" ;;
esac
