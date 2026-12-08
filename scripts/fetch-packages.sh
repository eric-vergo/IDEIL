#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Prepares the package folders that the proofs check (scripts/proofs-check.sh) reads, for a reader
# who checks a release from a new clone of the public repository. The sealed build takes each git
# package of lake-manifest.json from the git objects of .lake/packages/<name> and refuses objects
# that do not hold the whole history of the pinned revision (`git fsck --strict`), so a partial
# clone (what Lake makes) does not pass. For each git package of this checkout's lake-manifest.json:
#   - no folder .lake/packages/<name>: a new git repository whose origin is the manifest's URL, with
#     every object of the manifest's revision and its history fetched from that URL (no filter, no
#     tags), the revision checked out (detached); made in a new folder beside it and moved into
#     place only when the checkout worked;
#   - a folder that Lake made (a partial clone: remote.origin.promisor is true) whose origin is the
#     manifest's URL and whose HEAD is the manifest's revision: the missing objects fetched from
#     that URL (`git fetch --refetch --no-filter`, which fetches the revision's objects as a new
#     clone does);
#   - any other folder whose origin is the manifest's URL and whose HEAD is the manifest's revision:
#     left as it is;
#   - anything else (a symbolic link, a folder that is not a git repository, a .git file, an
#     alternates file, another URL, another revision): refused and left as it is.
# Last, the folders are checked as the sealed build checks them: `bash scripts/sealed-build.sh
# packages` copies the object files of each folder into a new repository in a private temporary
# folder and runs `git fsck --strict` at the revision there; the temporary folder is then removed.
# Each package fetched or completed is printed with its URL, its revision and the size of its git
# objects.
# This script is a convenience for a reader and not part of the release: it is outside the trusted
# base (scripts/trusted-base.txt). The sealed build trusts nothing it did: it checks the packages
# itself (the object files, `git fsck --strict`, the revision, scripts/dependency-pins.txt).
#   bash scripts/fetch-packages.sh              prepare the folders (needs the network for a fetch)
#   bash scripts/fetch-packages.sh --selftest   the cases above on scratch repositories (no network)
# Git runs with no global or system configuration, no hooks, no terminal prompt and no lazy fetch,
# and fetches only over https (a file URL only in the self-test).
# Exit status: 0 when every package passes the last check, 1 on a refusal or a failed step, 2 on a
# bad option.
# Shell, not Lean: it runs git before any Lean package of the checkout is present.
set -u
here="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"
protocols=https

# fpgit <args...>: git with no global or system configuration, no hooks, no prompt, no lazy fetch
# and only the transports in $protocols.
fpgit() {
  /usr/bin/env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY \
    -u GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    GIT_ALLOW_PROTOCOL="$protocols" GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1 \
    /usr/bin/git -c core.hooksPath=/dev/null -c core.fsmonitor=false -c advice.detachedHead=false "$@"
}

# packages MANIFEST: one line `<name> TAB <rev> TAB <url>` for each git package of MANIFEST, each
# field checked for its form (a plain folder name, 40 hexadecimal digits, a URL of an allowed
# scheme); fails on any other form.
packages() {
  /usr/bin/python3 -I -S - "$1" "$protocols" <<'PY'
import json, re, sys
schemes = tuple(p + "://" for p in sys.argv[2].split(":"))
for p in json.load(open(sys.argv[1], encoding="utf-8"))["packages"]:
    if p.get("type") != "git":
        continue
    name, rev, url = p["name"].strip("«»"), p["rev"], p["url"]
    if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]*", name) or not re.fullmatch(r"[0-9a-f]{40}", rev) \
            or not url.startswith(schemes) or any(c in url for c in "\t\n "):
        sys.exit(f"fetch-packages: the manifest's package {name!r} has a form this script does not take")
    print(f"{name}\t{rev}\t{url}")
PY
}

# size DIR: the size of DIR's git objects, in KiB.
size() { echo "$(/usr/bin/du -sk "$1/.git/objects" | /usr/bin/cut -f1) KiB"; }

# prepare DIR NAME REV URL: the folder DIR/NAME as the header says; prints what it did.
prepare() {
  local dir="$1" name="$2" rev="$3" url="$4" dst tmp
  dst="$dir/$name"
  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
    tmp="$(/usr/bin/mktemp -d "$dir/.fetch-$name.XXXXXX")" || return 1
    if fpgit init -q --template= "$tmp" && fpgit -C "$tmp" remote add origin "$url" \
        && fpgit -C "$tmp" fetch -q --no-tags --no-filter origin "$rev" \
        && fpgit -C "$tmp" checkout -q --detach "$rev" \
        && [ "$(fpgit -C "$tmp" rev-parse HEAD)" = "$rev" ] && /bin/mv "$tmp" "$dst"; then
      echo "fetch-packages: $name: fetched $url at $rev ($(size "$dst"))"
      return 0
    fi
    /bin/rm -rf "$tmp"
    echo "fetch-packages: $name: the fetch of $url at $rev failed"; return 1
  fi
  [ -d "$dst" ] && [ ! -L "$dst" ] && [ -d "$dst/.git" ] && [ ! -L "$dst/.git" ] \
    && [ ! -e "$dst/.git/objects/info/alternates" ] && [ ! -e "$dst/.git/objects/info/http-alternates" ] \
    || { echo "fetch-packages: $name: $dst is not a plain git repository; move it aside and run again"; return 1; }
  [ "$(fpgit -C "$dst" config --get remote.origin.url)" = "$url" ] \
    && [ "$(fpgit -C "$dst" rev-parse --verify -q HEAD)" = "$rev" ] \
    || { echo "fetch-packages: $name: $dst is not a clone of $url at $rev; move it aside and run again"; return 1; }
  if [ "$(fpgit -C "$dst" config --get remote.origin.promisor)" = true ]; then
    fpgit -C "$dst" fetch -q --no-tags --refetch --no-filter "$url" "$rev" \
      || { echo "fetch-packages: $name: the fetch of the missing objects from $url failed"; return 1; }
    echo "fetch-packages: $name: completed the partial clone from $url at $rev ($(size "$dst"))"
  else
    echo "fetch-packages: $name: present at $rev"
  fi
}

# run ROOT: every git package of ROOT/lake-manifest.json prepared in ROOT/.lake/packages, then the
# sealed build's own check of the folders in a private temporary folder.
run() {
  local root="$1" list name rev url bad=0 tmp rc
  list="$(packages "$root/lake-manifest.json" 2>&1)" || { printf '%s\n' "$list"; return 1; }
  /bin/mkdir -p "$root/.lake/packages" || return 1
  while IFS="$(printf '\t')" read -r name rev url; do
    [ -n "$name" ] || continue
    prepare "$root/.lake/packages" "$name" "$rev" "$url" || bad=1
  done <<<"$list"
  [ "$bad" = 0 ] || { echo "fetch-packages: FAIL"; return 1; }
  # the folder by its physical path: the sealed build's copy (cpio) writes through no symbolic link,
  # and the account's temporary folder is under /var, a link to /private/var
  tmp="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/ideil-fetch-packages.XXXXXX")" && tmp="$(cd "$tmp" && pwd -P)" || return 1
  /bin/bash "$here/sealed-build.sh" packages "$root/lake-manifest.json" "$tmp/packages" "$root/.lake/packages" \
    | /usr/bin/sed 's/^/   /'
  rc="${PIPESTATUS[0]}"
  /bin/rm -rf "$tmp"
  [ "$rc" = 0 ] || { echo "fetch-packages: FAIL (the folders do not pass the sealed build's check of the packages)"; return 1; }
  echo "fetch-packages: PASS (every package of lake-manifest.json passes the sealed build's check of the packages)"
}

# checkout DIR REV URL: a stand-in checkout DIR whose lake-manifest.json names the git package `pkg`
# at REV from URL, with an empty .lake/packages.
checkout() {
  /bin/mkdir -p "$1/.lake/packages"
  printf '{"version": "1.1.0", "packages": [{"type": "git", "name": "pkg", "rev": "%s", "url": "%s", "inherited": false}]}\n' \
    "$2" "$3" >"$1/lake-manifest.json"
}

# selftest: the cases of the header on scratch repositories over the file transport.
selftest() {
  local T bad=0 rev out up
  T="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp}/ideil-fetch-packages-selftest.XXXXXX")" && T="$(cd "$T" && pwd -P)" || return 1
  protocols="file"
  # a package with three commits, served over the file transport (which takes a filter when told)
  /bin/mkdir -p "$T/src/d" && fpgit init -q --template= "$T/src" || return 1
  for i in 1 2 3; do
    echo "$i" >"$T/src/d/f$i" && echo "top $i" >"$T/src/top$i"
    fpgit -C "$T/src" add -A && fpgit -C "$T/src" -c user.name=t -c user.email=t@example.com commit -q -m "c$i" || return 1
  done
  rev="$(fpgit -C "$T/src" rev-parse HEAD)"
  up="/usr/bin/git -c uploadpack.allowFilter=true upload-pack"
  # no folder: fetched, and the sealed build's check passes (with a temporary folder named through a
  # symbolic link, as the account's own is)
  /bin/mkdir -p "$T/tmpdir" && /bin/ln -s "$T/tmpdir" "$T/tmplink"
  checkout "$T/a" "$rev" "file://$T/src"; out="$(TMPDIR="$T/tmplink/" run "$T/a")" || { echo "selftest: a missing package was not fetched: $out"; bad=1; }
  case "$out" in *"pkg: fetched file://$T/src at $rev"*) ;; *) echo "selftest: the fetch was not printed: $out"; bad=1 ;; esac
  [ -z "$(/bin/ls -A "$T/a/.lake/packages" | /usr/bin/grep -v '^pkg$')" ] || { echo "selftest: the fetch left a folder beside the package"; bad=1; }
  # a second run leaves the folder as it is
  out="$(run "$T/a")" && case "$out" in *"pkg: present at $rev"*) ;; *) false ;; esac \
    || { echo "selftest: a prepared package was not taken as it is: $out"; bad=1; }
  # a partial clone as Lake makes it: the sealed build's check refuses it before, and passes after
  checkout "$T/b" "$rev" "file://$T/src"; fpgit init -q "$T/b/.lake/packages/pkg" && fpgit -C "$T/b/.lake/packages/pkg" remote add origin "file://$T/src" \
    && fpgit -C "$T/b/.lake/packages/pkg" fetch -q --upload-pack="$up" --filter=tree:0 origin "$rev" \
    && fpgit -C "$T/b/.lake/packages/pkg" update-ref --no-deref HEAD "$rev" || { echo "selftest: no partial clone"; bad=1; }
  [ "$(fpgit -C "$T/b/.lake/packages/pkg" config --get remote.origin.promisor)" = true ] \
    || { echo "selftest: the stand-in is not a partial clone"; bad=1; }
  /bin/bash "$here/sealed-build.sh" packages "$T/b/lake-manifest.json" "$T/b-before" "$T/b/.lake/packages" >/dev/null 2>&1 \
    && { echo "selftest: the sealed build's check took the partial clone (the case tests nothing)"; bad=1; }
  out="$(run "$T/b")" && case "$out" in *"pkg: completed the partial clone"*PASS*) ;; *) false ;; esac \
    || { echo "selftest: a partial clone was not completed: $out"; bad=1; }
  # refused, and left as they were: another URL, another revision, a link, a folder without git
  checkout "$T/c" "$rev" "file://$T/src"; fpgit init -q "$T/c/.lake/packages/pkg" && fpgit -C "$T/c/.lake/packages/pkg" remote add origin https://example.com/other.git
  checkout "$T/d" "$rev" "file://$T/src"; /bin/cp -c -R "$T/a/.lake/packages/pkg" "$T/d/.lake/packages/pkg" && fpgit -C "$T/d/.lake/packages/pkg" checkout -q --detach "$rev~1"
  checkout "$T/e" "$rev" "file://$T/src"; /bin/ln -s "$T/a/.lake/packages/pkg" "$T/e/.lake/packages/pkg"
  checkout "$T/f" "$rev" "file://$T/src"; /bin/mkdir -p "$T/f/.lake/packages/pkg" && echo keep >"$T/f/.lake/packages/pkg/keep"
  for c in c d e f; do
    out="$(run "$T/$c")" && { echo "selftest: case $c was not refused: $out"; bad=1; }
    case "$out" in *"move it aside and run again"*FAIL*) ;; *) echo "selftest: case $c: no refusal printed: $out"; bad=1 ;; esac
  done
  [ "$(fpgit -C "$T/d/.lake/packages/pkg" rev-parse HEAD)" = "$(fpgit -C "$T/src" rev-parse "$rev~1")" ] \
    && [ -L "$T/e/.lake/packages/pkg" ] && [ "$(/bin/cat "$T/f/.lake/packages/pkg/keep")" = keep ] \
    && [ "$(fpgit -C "$T/c/.lake/packages/pkg" config --get remote.origin.url)" = https://example.com/other.git ] \
    || { echo "selftest: a refused folder was changed"; bad=1; }
  # a manifest URL of a scheme this script does not fetch over is refused before anything runs
  checkout "$T/g" "$rev" "file://$T/src"; protocols=https; out="$(run "$T/g")" && { echo "selftest: a file URL was taken outside the self-test"; bad=1; }
  [ -z "$(/bin/ls -A "$T/g/.lake/packages")" ] || { echo "selftest: a refused manifest made a folder"; bad=1; }
  /bin/rm -rf "$T"
  if [ $bad = 0 ]; then echo "fetch-packages selftest: PASS"; return 0; fi
  echo "fetch-packages selftest: FAIL"; return 1
}

# main ARGS...: see the header; called on the last line together with `exit`.
main() {
  case "${1:-}" in
    "") [ $# = 0 ] || exit 2; run "$(cd "$here/.." && pwd -P)" ;;
    --selftest) selftest ;;
    -h|--help) /usr/bin/sed -n '4,35p' "$0" ;;
    *) echo "usage: $0 [--selftest]" >&2; return 2 ;;
  esac
}

main "$@"; exit $?  # one line: bash has read the exit before main runs
