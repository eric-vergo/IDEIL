#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Cut a release: the published tree as one commit with a known hash, and the product bundle and disk
# image built from that commit, so that every Source link of the bundled manual and the build identity
# name a commit the public repository holds.
#
#   bash scripts/release-build.sh <folder> --name NAME --email EMAIL --date DATE
#        [--message TEXT] [--packages-from CHECKOUT] [--books DIR] [--generator-sources LIST]
#        [--commit-only]
#
#   <folder>   must not exist or must be empty; it becomes the release checkout
#   --name, --email   the author and committer of the one commit
#   --date     its author and committer date, in a form git reads without the local time zone
#              (`2026-01-31T12:00:00+0000`, or `@<seconds> +0000`); also the build date of the identity
#   --message  the commit's message (default: `IDEiL <version>`, the version of Ideil/Core/Version.lean)
#   --packages-from   the checkout whose package folders give the pinned packages' git objects
#              (default: this checkout): the release checkout's `.lake/packages` and
#              `manual/.lake/packages` and the sealed build's get each package at its manifest
#              revision from those objects (`scripts/sealed-build.sh packages`: sources only, no
#              working-copy edit, no build products); the generator takes its packages from that
#              checkout's `generator/.lake/packages` among its sources (scripts/generator-build.sh)
#   --books    the built books (IDEIL_BOOKS_DIR of scripts/bundle-app.sh); default: its default
#   --generator-sources   IDEIL_GENERATOR_SOURCES of scripts/generator-build.sh
#   --commit-only   stop after the commit and the release check: prints the hash and builds nothing
#
# The steps, each stopping the run when it fails:
#   1. scripts/release-tree.sh exports this checkout's HEAD into <folder>;
#   2. `git init` there and one commit of exactly the exported files, with the given name, e-mail,
#      date and message and no setting of the machine (no global or system git configuration, no
#      signature, no hooks, no line-ending conversion): the same export with the same four values
#      gives the same commit hash on any machine, so the hash is known before anything is pushed;
#   3. scripts/release-check.sh on the commit's files (`--tracked`, in the release checkout);
#   4. the package folders, sources only at their pins (--packages-from); from here on git may use
#      local transports only (GIT_ALLOW_PROTOCOL=file), so a package that is missing stops the build
#      where it would have been fetched;
#   5. the sealed build of the commit (scripts/sealed-build.sh build --commit, in a new directory
#      under IDEIL_SEALED_ROOT, default /tmp/ideil-sealed): the proofs check and the product's
#      binaries in one private directory; it must say PASS;
#   6. scripts/bundle-app.sh --dmg --sealed in the release checkout: the product bundle and the disk
#      image, with the sealed build's binaries only (verified against its seal manifest, whose
#      digest step 5 printed), signed ad hoc (CODESIGN_IDENTITY and IDEIL_SIGN_IDENTITY are
#      cleared; a named identity and notarization are a separate step, with a Developer ID
#      certificate);
#   7. checks on what was built: the release checkout is still clean at the commit, the bundled
#      manual's Source links name that commit (scripts/identity.sh links), the signature is ad hoc,
#      `ideil --verify-build` (the terminal editor beside the bundle, under a scratch home) and
#      scripts/dmg-build.sh check on the image;
#   8. it prints the commit hash, the sealed directory and its seal's digest, the build identity,
#      and the path, size and SHA-256 of the bundle's executable and of the disk image.
# It never pushes, adds no remote, publishes nothing, installs nothing and never opens the app.
# Exit status: 0 done, 1 a step failed, 2 usage or a folder that is not empty.
# Shell, not Lean: it runs git, the export and the bundle script around a checkout that has no build yet.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/.." && pwd -P)"

# usage: print the header's usage lines on stderr and exit 2.
usage() { sed -n '8,24p' "$0" >&2; exit 2; }
# fail <message...>: print `release-build: FAIL (<message>)` and exit 1.
fail() { echo "release-build: FAIL ($*)"; exit 1; }
# step <text>: print the heading of a step.
step() { echo "== release-build: $*"; }
# clean_git <args...>: git in the release checkout with no setting of the machine: no global or system
# configuration, no hooks, no signature, no conversion of line endings.
clean_git() {
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$dest" -c core.hooksPath=/dev/null \
    -c commit.gpgsign=false -c core.autocrlf=false -c core.fileMode=true -c core.symlinks=true \
    -c core.precomposeUnicode=false -c core.quotepath=off "$@"
}
# size_hash <file>: print `<bytes> bytes, sha256 <hash>` of a file.
size_hash() { echo "$(stat -f %z "$1") bytes, sha256 $(shasum -a 256 "$1" | cut -d' ' -f1)"; }

dest=""; name=""; email=""; date=""; message=""; from="$root"; books=""; gensrc=""; commit_only=0
while [ $# -gt 0 ]; do
  case "$1" in
    --name) name="${2:-}"; shift 2 ;;
    --email) email="${2:-}"; shift 2 ;;
    --date) date="${2:-}"; shift 2 ;;
    --message) message="${2:-}"; shift 2 ;;
    --packages-from) from="${2:-}"; shift 2 ;;
    --books) books="${2:-}"; shift 2 ;;
    --generator-sources) gensrc="${2:-}"; shift 2 ;;
    --commit-only) commit_only=1; shift ;;
    -*) usage ;;
    *) [ -z "$dest" ] || usage; dest="$1"; shift ;;
  esac
done
[ -n "$dest" ] && [ -n "$name" ] && [ -n "$email" ] && [ -n "$date" ] || usage
[ -d "$from" ] || { echo "release-build: no checkout at $from" >&2; exit 2; }
if [ -e "$dest" ]; then
  [ -d "$dest" ] && [ -z "$(ls -A "$dest")" ] || { echo "release-build: $dest exists and is not an empty folder" >&2; exit 2; }
fi
version="$(sed -n 's/^def version : String := "\(.*\)"$/\1/p' "$root/Ideil/Core/Version.lean" | head -1)"
[ -n "$message" ] || message="IDEiL ${version:-release}"

step "1. the published tree"
# (no setting of the machine in the export either: its git configuration, its umask)
(umask 022; GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 bash "$here/release-tree.sh" "$dest") || fail "the export"
dest="$(cd "$dest" && pwd -P)"

step "2. the one commit"
clean_git init -q -b main || fail "git init"
# exactly the exported files: also one that an ignore rule of the tree names
clean_git add -A -f . || fail "git add"
GIT_AUTHOR_NAME="$name" GIT_AUTHOR_EMAIL="$email" GIT_AUTHOR_DATE="$date" \
GIT_COMMITTER_NAME="$name" GIT_COMMITTER_EMAIL="$email" GIT_COMMITTER_DATE="$date" TZ=UTC \
  clean_git commit -q --no-verify -m "$message" || fail "git commit"
commit="$(clean_git rev-parse HEAD)"
[ "$(clean_git ls-files | wc -l | tr -d ' ')" = "$(find "$dest" -path "$dest/.git" -prune -o \( -type f -o -type l \) -print | wc -l | tr -d ' ')" ] \
  || fail "the commit does not hold exactly the exported files"
echo "release-build: commit $commit ($(clean_git ls-files | wc -l | tr -d ' ') files; tree $(clean_git rev-parse 'HEAD^{tree}'))"

step "3. the release check on the commit's files"
(cd "$dest" && bash scripts/release-check.sh --tracked) || fail "the release check"
if [ "$commit_only" = 1 ]; then echo "release-build: COMMIT $commit (nothing built: --commit-only)"; exit 0; fi

step "4. the pinned package folders, sources only, from the git objects of $from"
for d in . manual; do
  bash "$dest/scripts/sealed-build.sh" packages "$dest/$d/lake-manifest.json" "$dest/$d/.lake/packages" \
    "$from/$d/.lake/packages" || fail "the packages of $d/lake-manifest.json"
done
gensrc="$from/generator/.lake/packages${gensrc:+:$gensrc}"
[ -z "$(clean_git status --porcelain)" ] || fail "the release checkout is not clean after the copies: $(clean_git status --porcelain | head -3)"
export GIT_ALLOW_PROTOCOL=file  # a missing package stops the build where it would be fetched

step "5. the sealed build of $commit"
seal_log="$(mktemp /tmp/ideil-release-seal.XXXXXX)"
(cd "$dest" && bash scripts/sealed-build.sh build --commit "$commit" --packages-from "$from" \
  --root "${IDEIL_SEALED_ROOT:-/tmp/ideil-sealed}") 2>&1 | tee "$seal_log"
[ "${PIPESTATUS[0]}" = 0 ] || { rm -f "$seal_log"; fail "the sealed build"; }
read -r sealed seal_digest < <(sed -n 's/^sealed-build: SEALED //p' "$seal_log" | tail -1)
rm -f "$seal_log"
[ -n "$seal_digest" ] || fail "the sealed build named no sealed directory"

step "6. the product bundle and the disk image, built from $commit with the sealed binaries"
unset CODESIGN_IDENTITY IDEIL_SIGN_IDENTITY
[ -z "$books" ] || export IDEIL_BOOKS_DIR="$books"
[ -z "$gensrc" ] || export IDEIL_GENERATOR_SOURCES="$gensrc"
epoch="$(TZ=UTC clean_git log -1 --format=%ct)"
(cd "$dest" && SOURCE_DATE_EPOCH="$epoch" LEAN_NUM_THREADS="${LEAN_NUM_THREADS:-8}" bash scripts/bundle-app.sh --dmg \
  --sealed "$sealed" --seal-digest "$seal_digest") || fail "the bundle (scripts/bundle-app.sh --dmg --sealed)"

step "7. what was built"
app="$dest/dist/IDEiL.app"; img="$(ls "$dest"/dist/IDEiL-*.dmg 2>/dev/null | head -1)"
[ -d "$app" ] && [ -n "$img" ] || fail "no bundle or no disk image in $dest/dist"
[ "$(clean_git rev-parse HEAD)" = "$commit" ] && [ -z "$(clean_git status --porcelain)" ] \
  || fail "the release checkout moved or is not clean after the build"
links="$(cd "$dest" && bash scripts/identity.sh links "$app/Contents/Resources/docs/html-multi")"
[ "$links" = "blob/$commit" ] || fail "the manual's Source links name '$links', not blob/$commit"
codesign -dv "$app" 2>&1 | grep -q 'Signature=adhoc' || fail "the bundle is not signed ad hoc"
identity="$(cd "$dest" && bash scripts/identity.sh read "$app/Contents/MacOS/IDEiL")"
case "$identity" in *"commit ${commit:0:12},"*) ;; *) fail "the identity '$identity' does not name the commit" ;; esac
scratch="$(mktemp -d /tmp/ideil-release-home.XXXXXX)"
HOME="$scratch" CFFIXED_USER_HOME="$scratch" IDEIL_CONFIG=off "$dest/dist/ideil" --verify-build; vb=$?
rm -rf "$scratch"
[ $vb = 0 ] || fail "ideil --verify-build"
(cd "$dest" && bash scripts/dmg-build.sh check "$img") || fail "the disk image's check"

step "8. the release"
echo "release-build: commit   $commit"
echo "release-build: sealed   $sealed (seal $seal_digest)"
echo "release-build: identity $identity"
echo "release-build: links    $links"
echo "release-build: bundle   $app ($(du -sk "$app" | awk '{printf "%.1f MB", $1 / 1024}'))"
echo "release-build: binary   $app/Contents/MacOS/IDEiL: $(size_hash "$app/Contents/MacOS/IDEiL")"
echo "release-build: image    $img: $(size_hash "$img")"
echo "release-build: DONE (nothing pushed, published or installed; signed ad hoc)"
