#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The tree that is published: the files of the commit `HEAD` written into an empty folder, without
# the paths of EXCLUDE below (the one list of what is tracked but not published: the tools'
# folder `.claude/` and the paths listed in `.claude/unpublished.txt`, one a line) and without any
# untracked file (the tree is read from the commit with `git archive`, never from the working
# folder).
#   bash scripts/release-tree.sh <folder>   export; <folder> must not exist or must be empty
#   bash scripts/release-tree.sh --list     print the excluded paths, one a line
# It prints the number of files and the size of the export. Check the result with
# `bash scripts/release-check.sh <folder>`.
# Exit status: 0 done, 1 the export failed or an excluded path is in it, 2 usage or a folder that
# is not empty.
# Shell, not Lean: it runs git and tar on the checkout and must work without a build.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"

# What is tracked and not published. Nothing else is left out.
EXCLUDE=(.claude)
if [ -f "$root/.claude/unpublished.txt" ]; then
  while IFS= read -r p; do
    case "$p" in ''|'#'*) ;; *) EXCLUDE+=("$p") ;; esac
  done <"$root/.claude/unpublished.txt"
fi

if [ "${1:-}" = "--list" ]; then printf '%s\n' "${EXCLUDE[@]}"; exit 0; fi
[ $# -eq 1 ] && [ "${1#-}" = "$1" ] || { echo "usage: release-tree.sh <folder> | --list" >&2; exit 2; }
dest="$1"
if [ -e "$dest" ]; then
  [ -d "$dest" ] && [ -z "$(ls -A "$dest")" ] || { echo "release-tree: $dest exists and is not an empty folder" >&2; exit 2; }
else
  mkdir -p "$dest" || exit 2
fi
dest="$(cd "$dest" && pwd -P)"
specs=(.)
for p in "${EXCLUDE[@]}"; do specs+=(":(exclude,top)$p"); done
git -C "$root" archive --format=tar HEAD -- "${specs[@]}" | tar -x -C "$dest" \
  || { echo "release-tree: the export failed" >&2; exit 1; }
for p in "${EXCLUDE[@]}"; do
  [ ! -e "$dest/$p" ] || { echo "release-tree: $p is in the export" >&2; exit 1; }
done
files="$(find "$dest" -type f | wc -l | tr -d ' ')"
size="$(du -sk "$dest" | awk '{printf "%.1f MB", $1 / 1024}')"
echo "release-tree: $(git -C "$root" rev-parse --short HEAD) exported to $dest: $files files, $size"
