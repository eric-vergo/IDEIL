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
#   bash scripts/release-check.sh --selftest              the planted faults
# Exit status: the checker's (0 pass, 1 findings, 2 usage).
# Shell, not Lean: an entry point for a check that must run on an exported tree without a build;
# for --tracked it asks git for the file list.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
if [ "${1:-}" = "--tracked" ]; then
  list="$(mktemp /tmp/ideil-release-files.XXXXXX)"; trap 'rm -f "$list"' EXIT
  skip="$(bash "$here/release-tree.sh" --list)"
  git -C "$root" ls-files | while IFS= read -r f; do
    keep=1
    while IFS= read -r p; do case "$f" in "$p"|"$p"/*) keep=0 ;; esac; done <<<"$skip"
    [ "$keep" = 1 ] && [ -e "$root/$f" ] && printf '%s\n' "$f"
  done >"$list"
  python3 -I "$here/release_check.py" "$root" --files-from "$list"
  exit $?
fi
exec python3 -I "$here/release_check.py" "$@"
