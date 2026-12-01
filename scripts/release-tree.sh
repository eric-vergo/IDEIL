#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The tree that is published: the files of the commit `HEAD` written into an empty folder. Every
# tracked file is published; the maintainers' working notes and tool state are kept out of the
# repository by `.gitignore`, and the export refuses a commit that tracks a path `.gitignore`
# ignores. Untracked files are never exported (the tree is read from the commit with `git archive`,
# never from the working folder).
#   bash scripts/release-tree.sh <folder>   export; <folder> must not exist or must be empty
# It prints the number of files and the size of the export. Check the result with
# `bash scripts/release-check.sh <folder>`.
# Exit status: 0 done, 1 the export failed or the commit tracks an ignored path, 2 usage or a
# folder that is not empty.
# Shell, not Lean: it runs git and tar on the checkout and must work without a build.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"

[ $# -eq 1 ] && [ "${1#-}" = "$1" ] || { echo "usage: release-tree.sh <folder>" >&2; exit 2; }
ignored="$(git -C "$root" ls-tree -r --name-only HEAD \
  | git -C "$root" check-ignore --no-index --stdin)"
if [ -n "$ignored" ]; then
  printf 'release-tree: HEAD tracks ignored paths:\n%s\n' "$ignored" >&2; exit 1
fi
dest="$1"
if [ -e "$dest" ]; then
  [ -d "$dest" ] && [ -z "$(ls -A "$dest")" ] || { echo "release-tree: $dest exists and is not an empty folder" >&2; exit 2; }
else
  mkdir -p "$dest" || exit 2
fi
dest="$(cd "$dest" && pwd -P)"
git -C "$root" archive --format=tar HEAD | tar -x -C "$dest" \
  || { echo "release-tree: the export failed" >&2; exit 1; }
files="$(find "$dest" -type f | wc -l | tr -d ' ')"
size="$(du -sk "$dest" | awk '{printf "%.1f MB", $1 / 1024}')"
echo "release-tree: $(git -C "$root" rev-parse --short HEAD) exported to $dest: $files files, $size"
