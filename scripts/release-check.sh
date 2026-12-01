#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The release check's entry point (what a published tree must not contain and what it must; the
# rules are listed in scripts/release_check.py, which does the work).
#   bash scripts/release-check.sh <tree> [--allow FILE]   check a tree exported by release-tree.sh
#   bash scripts/release-check.sh --tracked               check this checkout as it would be
#                                                         published: its tracked files as they are
#                                                         in the working folder, without the paths
#                                                         release-tree.sh leaves out (a gate stage)
#   bash scripts/release-check.sh --selftest              the planted faults, and a planted fault in
#                                                         a tracked file with a non-ASCII name
# Exit status: the checker's (0 pass, 1 findings, 2 usage).
# Shell, not Lean: an entry point for a check that must run on an exported tree without a build;
# for --tracked it asks git for the file list.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
# tracked_list ROOT OUT: write OUT the tracked files of the checkout ROOT that exist in its working
# folder and that release-tree.sh keeps, as relative paths each ended by a NUL byte (git quotes
# non-ASCII names in a line list, so the list is read with -z).
tracked_list() {
  local r="$1" out="$2" skip f p keep
  skip="$(bash "$here/release-tree.sh" --list)"
  : >"$out"
  while IFS= read -r -d '' f; do
    keep=1
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      case "$f" in "$p"|"$p"/*) keep=0 ;; esac
    done <<<"$skip"
    if [ "$keep" = 1 ] && [ -e "$r/$f" ]; then printf '%s\0' "$f" >>"$out"; fi
  done < <(git -C "$r" ls-files -z)
}
# list_selftest: a tracked file with a non-ASCII name holding a fault must be reported.
list_selftest() {
  local d list got rc sub
  d="$(mktemp -d /tmp/ideil-release-list.XXXXXX)" || return 1
  list="$d/list"
  sub=docs; git -C "$d" init -q . && mkdir "$d/$sub" || { rm -rf "$d"; return 1; }
  printf 'text\n' >"$d/README.md"; printf 'text\n' >"$d/LICENSE"; printf 'text\n' >"$d/SECURITY.md"
  printf 'see %s/absent.md\n' "$sub" >"$d/$sub/caf"$'\303\251'.md
  git -C "$d" -c user.name=t -c user.email=t@example.org add . >/dev/null
  tracked_list "$d" "$list"
  got="$(python3 -I "$here/release_check.py" "$d" --files-from "$list")"; rc=$?
  rm -rf "$d"
  if [ "$rc" = 1 ] && printf '%s\n' "$got" | grep -q "^dangling: $sub/caf.*:1: "; then
    echo "release-check list selftest: PASS"; return 0
  fi
  echo "release-check list selftest: FAIL (a tracked non-ASCII name was not read): $got"; return 1
}
if [ "${1:-}" = "--tracked" ]; then
  list="$(mktemp /tmp/ideil-release-files.XXXXXX)"; trap 'rm -f "$list"' EXIT
  tracked_list "$root" "$list"
  python3 -I "$here/release_check.py" "$root" --files-from "$list"
  exit $?
fi
if [ "${1:-}" = "--selftest" ]; then
  python3 -I "$here/release_check.py" --selftest || exit 1
  list_selftest
  exit $?
fi
exec python3 -I "$here/release_check.py" "$@"
