#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Copy a built blueprint project for a GUI flow on a real site (tests/gui/app-flows.sh flows `nodeview` and
# `stats`), so that IDEiL takes the copy's site as the one built from the copy's sources.
# Usage: bash tests/gui/site-copy.sh <project> <dir>
#   <dir>/proj   the project without .lake and .git (rsync -a: modification times kept); the site's stamp
#                (_out/site/html-multi/-verso-data/blueprint-manifest.json, else its index.html) touched,
#                so it is newer than every input. A project can have an input newer than its site (a
#                lake-manifest.json written after the build); IDEiL then calls the site stale and rebuilds
#                it in the background, and the flows' fake toolchain writes a stub over the manifest the
#                toolbar's Lean reads the graph's node declarations from. With no record of a build and
#                the site newer than every input, the check adopts the site (BlueprintCache.verdict).
#   <dir>/trust  an IDEIL_TRUST file that trusts <dir>/proj by its real path (the flows say their trust).
# Exit status: 0, 2 on a usage error, else that of the failing command (set -e).
# Shell, not Lean: it prepares a directory tree for the shell runner app-flows.sh before the app starts.
set -eu
src="${1:-}"; dir="${2:-}"
if [ -z "$src" ] || [ -z "$dir" ] || [ ! -d "$src" ]; then echo "usage: site-copy.sh <project> <dir>" >&2; exit 2; fi
mkdir -p "$dir"; dir="$(cd "$dir" && pwd -P)"
rsync -a --exclude .lake --exclude .git "$src/" "$dir/proj/"
site="$dir/proj/_out/site/html-multi"
stamp="$site/-verso-data/blueprint-manifest.json"
[ -f "$stamp" ] || stamp="$site/index.html"
[ -f "$stamp" ] && touch "$stamp"
printf '%s\n' "$dir/proj" > "$dir/trust"
