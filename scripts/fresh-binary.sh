#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Stale-binary guard of the test drivers: a flow must not run against a binary built from other
# sources than the checkout's (GUI_DRIVE_NOBUILD, GUI_DRIVE_BIN and the bundle flows skip the build).
# A binary of the checkout's build (.lake/build/bin/<target>) is fresh when Lake's own trace says the
# target needs no rebuild (`lake build --no-build <target>`, by content: a file only touched is not a
# change); any other binary (a copy in a work folder, a bundle's Contents/MacOS/IDEiL) is fresh when
# it has the content of one of the build's GUI binaries (ideil-gui, ideil-gui-product, ideil-gui-metal) that is itself
# fresh: the same normalised sha256 (scripts/build-manifest.py normal: the bytes before the code
# signature, the identity slot reset), so a byte-identical copy passes whatever its modification time
# and a bundle's stamped and signed copy passes, while a copy of an older build is refused however new
# its time. A fresh verdict is kept for the binary's modification time, the commit and the working
# tree's diff, and a binary's normalised hash for its path, size and time (/tmp/ideil-fresh-binary/),
# so parallel flows ask Lake and hash a binary once.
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
  for t in ideil-gui ideil-gui-product ideil-gui-metal; do
    tb="$root/.lake/build/bin/$t"
    [ -f "$tb" ] && [ "$(normal "$tb")" = "$h" ] || continue
    lake_fresh "$t" && return 0
    echo "$bin is this checkout's $t, which is older than its sources (lake build $t would rebuild it)"
    return 1
  done
  echo "$bin is not the content of this checkout's GUI build (ideil-gui, ideil-gui-product, ideil-gui-metal)"
  return 1
}

# key <binary>: the cache key of a verdict: the binary, its modification time, the commit and the diff.
key() {
  { echo "$1"; stat -f %m "$1" 2>/dev/null; git -C "$root" rev-parse HEAD 2>/dev/null
    git -C "$root" diff HEAD 2>/dev/null; } | shasum | cut -c1-40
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
# override lets a refused one run.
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
  rm -rf "$d"
  [ $ok = 1 ] && echo "fresh-binary: selftest PASS" || { echo "fresh-binary: selftest FAIL"; return 1; }
}

case "${1:-}" in
  --selftest) selftest ;;
  "") echo "usage: fresh-binary.sh <binary> | --selftest" >&2; exit 2 ;;
  *) check "$1" ;;
esac
