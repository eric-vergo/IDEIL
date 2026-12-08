#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The tree that is published: the files of the commit `HEAD` written into an empty folder. Every
# tracked file is published; the maintainers' working notes and tool state are kept out of the
# repository by `.gitignore`, and the export refuses a commit that tracks a path `.gitignore`
# ignores. Untracked files are never exported: each file is written from its blob in the commit by
# scripts/tree-export.py, so no attribute, filter, end-of-line conversion, `export-ignore` or
# `export-subst` of the checkout changes what is published, and a `.gitattributes` line that would
# (on any tracked path) fails the export.
#   bash scripts/release-tree.sh <folder>   export; <folder> must not exist or must be empty
# It prints the number of files and the size of the export. Check the result with
# `bash scripts/release-check.sh <folder>`.
# Exit status: 0 done, 1 the export failed or the commit tracks an ignored path, 2 usage or a
# folder that is not empty.
# Shell, not Lean: it runs git and the export on the checkout and must work without a build.
set -u
root="$(cd "$(/usr/bin/dirname "$0")/.." && pwd)"
# git with no global or system configuration and no replace objects or grafts (no replace ref or
# graft file of the checkout puts another commit, tree or blob in place of HEAD's)
G=(/usr/bin/env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null
   /usr/bin/git -c core.hooksPath=/dev/null -c advice.graftFileDeprecated=false)

[ $# -eq 1 ] && [ "${1#-}" = "$1" ] || { echo "usage: release-tree.sh <folder>" >&2; exit 2; }
ignored="$("${G[@]}" -C "$root" ls-tree -r --name-only HEAD \
  | "${G[@]}" -C "$root" check-ignore --no-index --stdin)"
if [ -n "$ignored" ]; then
  printf 'release-tree: HEAD tracks ignored paths:\n%s\n' "$ignored" >&2; exit 1
fi
dest="$1"
if [ -e "$dest" ]; then
  [ -d "$dest" ] && [ -z "$(/bin/ls -A "$dest")" ] || { echo "release-tree: $dest exists and is not an empty folder" >&2; exit 2; }
else
  /bin/mkdir -p "$dest" || exit 2
fi
dest="$(cd "$dest" && pwd -P)"
/usr/bin/python3 -I -S "$root/scripts/tree-export.py" export --repo "$root" --dest "$dest" --commit HEAD . \
  | /usr/bin/sed 's/^/release-tree: /' >&2
[ "${PIPESTATUS[0]}" = 0 ] || { echo "release-tree: the export failed" >&2; exit 1; }
files="$(/usr/bin/find "$dest" -type f | /usr/bin/wc -l | /usr/bin/tr -d ' ')"
size="$(/usr/bin/du -sk "$dest" | /usr/bin/awk '{printf "%.1f MB", $1 / 1024}')"
echo "release-tree: $("${G[@]}" -C "$root" rev-parse --short HEAD) exported to $dest: $files files, $size"
