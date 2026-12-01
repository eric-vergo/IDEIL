#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the PILean checkout the figures flows read (tests/gui/app-flows.sh flows `figures` and `figurepage`,
# APP_FLOWS_PILEAN), offline, at the revision IDEiL pins (the `pilean` entry of lake-manifest.json).
# Usage: bash tests/gui/pilean-example.sh <dir> <pilean-repo> [<packages>]
#   <dir>          the checkout to make (a new folder; an existing one at another revision is refused);
#   <pilean-repo>  a git repository on this machine that holds the pinned revision (a local clone of
#                  eric-vergo/PILean); it is cloned with git limited to local transports, and the clone's
#                  `origin` is set to the manifest's URL;
#   <packages>     a folder holding the example's Lake packages by their folder names (a
#                  verso/example/.lake/packages of an earlier build, or the packages copied from IDEiL's
#                  generator/): each folder at the revision verso/example/lake-manifest.json pins and with
#                  the manifest's URL as `origin` is copied (APFS clone, its build with it); without it, or for a
#                  package it lacks, the script stops and names the package (nothing is fetched).
# Then the toolchain's own Lake builds the example's site generator (`lake build example-blueprint` in
# verso/example; the package's default target is only its figures library, which leaves the generator as it
# was), with git limited to local transports, and <dir>/.ideil-fixture records the revision built; the flows
# refuse a checkout whose record or HEAD is not the pin.
# Exit status: 0 when the generator is built at the pin, 1 when a step fails (the message names it), 2 on a
# usage error.
# Shell, not Lean: it orchestrates git and lake over a third-party checkout before a flow runs.
set -eu
dir="${1:-}"; repo="${2:-}"; pkgs="${3:-}"
if [ -z "$dir" ] || [ -z "$repo" ] || [ ! -d "$repo" ]; then
  echo "usage: pilean-example.sh <dir> <pilean-repo> [<packages>]" >&2; exit 2; fi
root="$(cd "$(dirname "$0")/../.." && pwd)"
# the pin and the manifest URL of `pilean` in the root manifest
read -r rev url <<<"$(python3 -I -c 'import json,sys
for p in json.load(open(sys.argv[1]))["packages"]:
    if p["name"] == "pilean": print(p["rev"], p["url"])' "$root/lake-manifest.json")"
tc="$(sed 's|/|--|; s|:|---|' "$root/lean-toolchain")"
lake="${ELAN_HOME:-$HOME/.elan}/toolchains/$tc/bin/lake"
[ -x "$lake" ] || { echo "pilean-example: the toolchain $tc is not installed ($lake)" >&2; exit 1; }
export GIT_ALLOW_PROTOCOL=file GIT_NO_LAZY_FETCH=1
if [ -d "$dir/.git" ]; then
  have="$(git -C "$dir" rev-parse HEAD)"
  [ "$have" = "$rev" ] || { echo "pilean-example: $dir is at $have, the pin is $rev: give a new folder" >&2; exit 1; }
else
  git clone -q --no-checkout "$repo" "$dir"
  git -C "$dir" cat-file -e "$rev^{commit}" 2>/dev/null ||
    { echo "pilean-example: $repo does not hold the pinned revision $rev" >&2; rm -rf "$dir"; exit 1; }
  git -C "$dir" checkout -q "$rev"
  git -C "$dir" remote set-url origin "$url"
fi
ex="$dir/verso/example"
# each pinned git package of the example: present at its pin, or copied from <packages>
python3 -I -c 'import json,sys
for p in json.load(open(sys.argv[1]))["packages"]:
    if p.get("type") == "git": print(p["name"].strip("«»"), p["rev"], p["url"])' "$ex/lake-manifest.json" |
while read -r name prev purl; do
  d="$ex/.lake/packages/$name"
  if [ -d "$d" ] && [ "$(git -C "$d" rev-parse HEAD 2>/dev/null)" = "$prev" ]; then continue; fi
  s="${pkgs:+$pkgs/$name}"
  if [ -z "$s" ] || [ "$(git -C "$s" rev-parse HEAD 2>/dev/null)" != "$prev" ] ||
     [ "$(git -C "$s" remote get-url origin 2>/dev/null)" != "$purl" ]; then
    echo "pilean-example: no copy of $name at $prev with origin $purl${pkgs:+ in $pkgs}: name a packages folder that holds it" >&2
    exit 1
  fi
  mkdir -p "$ex/.lake/packages"; rm -rf "$d"; cp -c -R "$s" "$d"
done
(cd "$ex" && LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-8}" "$lake" build example-blueprint) >"$dir/.ideil-fixture.log" 2>&1 ||
  { tail -20 "$dir/.ideil-fixture.log"; echo "pilean-example: the build failed ($dir/.ideil-fixture.log)" >&2; exit 1; }
echo "$rev" >"$dir/.ideil-fixture"
echo "pilean-example: $dir at $rev, verso/example/.lake/build/bin/example-blueprint built"
