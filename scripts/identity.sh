#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The build identity of a bundle: one line that the app's binaries, its About panel, the bundled
# manual and the bundled source all carry, so each can be traced to the same sources.
#
#   bash scripts/identity.sh source DIR [--inputs FILE --flavour F [--rsp RSP] [--docs FP]]
#                                              copy the production source into DIR, write
#                                              DIR/MANIFEST (and the input manifest FILE), print
#                                              the identity
#   bash scripts/identity.sh stamp BIN ID      write identity ID into binary BIN's identity slot
#   bash scripts/identity.sh read BIN          print the identity stamped into BIN (empty: none)
#   bash scripts/identity.sh html DIR ID       put ID into every .html file under DIR (the
#                                              manual's footer and "This Build" page, Credits.html)
#   bash scripts/identity.sh verify DIR        check DIR/MANIFEST against the files beside it and
#                                              print the identity it records
#   bash scripts/identity.sh srclinks DIR      point the Source links of the manual under DIR at
#                                              the build's commit; print where they point
#   bash scripts/identity.sh links DIR         print where the manual under DIR links its source
#
# The identity: `<version> (commit <12 hex>[-dirty], source <12 hex>[, inputs <12 hex>],
# Lean <toolchain>, <date>)`.
#   version    Ideil.version (Ideil/Core/Version.lean)
#   commit     git rev-parse HEAD, 12 digits; `-dirty` when a tracked file differs from HEAD or a
#              file of the shipped source is not tracked (`dirty`)
#   source     the first 12 digits of the sha256 of DIR/MANIFEST's entry lines: the hash of the
#              shipped source, file by file (so a dirty tree's identity names its actual content)
#   inputs     with --inputs: the first 12 digits of the sha256 of the input manifest FILE
#              (BUILD-INPUTS.json, written by scripts/build-manifest.py inputs: the flavour F, the
#              source, the toolchain, raylib, the compilers and SDK, the settings), so the line
#              names every input of the build and not only its source
#   Lean       the version in lean-toolchain (`leanprover/lean4:v4.35.0` → `4.35.0`)
#   date       the build date, UTC, from SOURCE_DATE_EPOCH when set, else today (date only)
# The shipped source (`source`): the tracked and the untracked, not ignored files among the Lean
# sources of Ideil/, IdeilGui/ and IdeilArt/ (the drawing of the app's pictures), the roots
# (Ideil.lean, IdeilGui.lean, Main.lean, ProductMain.lean, EngineMain.lean, EngineProductMain.lean), lakefile.lean, lean-toolchain, lake-manifest.json, LICENSE, the C and
# Objective-C under c/ and mac/ (*.c, *.m, *.h), and the proofs package (proofs/: its Lean files,
# lakefile, toolchain and manifest, which the manual's "Proved Properties" chapter links into), and
# the manual's figure modules (manual/Manual/Figures/, which the figures' source lines open); not
# the tests, the docs or the rest of the manual. MANIFEST is
# `# identity: <ID>`, then one `<sha256>  <bytes>  <path>` line per file, sorted by path.
# The slot (`stamp`, `read`): Ideil.identitySlot, the marker `@ideil-identity@` and 240 bytes of
# `#`, compiled into every IDEiL executable exactly once; `stamp` overwrites those bytes in place
# (the identity, padded with `#`), so the binary must be signed afterwards. `lake build` never
# writes a stamp: the built binaries stay the same for the same sources (scripts/tree-stamp.sh).
# `html`: the text between `<!--ideil-identity-->` and `<!--/ideil-identity-->` becomes ID.
# `srclinks` (the owner's decision 60): the manual is generated with its Source links at
# `<repository>/blob/main` (manual/Main.lean, `<meta name="ideil-source-url">` and the table of
# contents' "Source Code"); in the bundle's copy they become `<repository>/blob/<commit>` (all 40
# digits), the commit the app was built from. A dirty tree has no commit that holds its source, so
# its links stay at `main` rather than claim one. Prints `blob/<commit>`, `blob/main (dirty tree)`
# or `none` (no Source link configured). `links` prints the `blob/...` part the pages link to.
# Exit status: 0 on success, 1 on a failure (no slot, two slots, a bad manifest), 2 on bad usage.
# Shell, not Lean: it runs while scripts/bundle-app.sh assembles the bundle, on files git lists and
# on the bytes of built binaries; the byte patch and the hashing are a few lines of python3.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# usage: print the header's usage lines and exit 2
usage() { sed -n '7,19p' "$0" >&2; exit 2; }

# shipped_files: the shipped source's paths, one per line, sorted (see the header)
shipped_files() {
  git ls-files --cached --others --exclude-standard -- Ideil.lean IdeilGui.lean Main.lean ProductMain.lean \
    EngineMain.lean EngineProductMain.lean lakefile.lean lean-toolchain lake-manifest.json LICENSE 'Ideil/**.lean' 'IdeilGui/**.lean' \
    'IdeilArt/**.lean' 'c/*.c' 'c/*.m' 'c/*.h' 'mac/*.c' 'mac/*.m' 'mac/*.h' \
    'proofs/*.lean' 'proofs/**.lean' proofs/lean-toolchain proofs/lake-manifest.json \
    'manual/Manual/Figures/*.lean' \
    | while read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done | LC_ALL=C sort -u
}

# dirty: status 0 when the source is not exactly HEAD's: a tracked file differs from HEAD, or a
# file of the shipped source is untracked (it ships, but no commit holds it)
dirty() {
  git diff --quiet HEAD -- 2>/dev/null || return 0
  [ -n "$(git ls-files --others --exclude-standard -- $(shipped_files) 2>/dev/null)" ]
}

# identity_of HASH [INPUTS]: the identity line for a source hash (and an input manifest's hash)
identity_of() {
  local version commit lean day inputs=""
  version="$(sed -n 's/^def version : String := "\(.*\)"/\1/p' Ideil/Core/Version.lean)"
  commit="$(git rev-parse HEAD | cut -c1-12)"
  if dirty; then commit="$commit-dirty"; fi
  [ -n "${2:-}" ] && inputs=", inputs $2"
  lean="$(sed 's/.*:v\{0,1\}//' lean-toolchain)"
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then day="$(date -u -r "$SOURCE_DATE_EPOCH" +%Y-%m-%d)"
  else day="$(date -u +%Y-%m-%d)"; fi
  printf '%s (commit %s, source %s%s, Lean %s, %s)\n' "$version" "$commit" "$1" "$inputs" "$lean" "$day"
}

# link_ref: where the bundled manual's Source links point: `blob/<commit>` for a clean tree,
# `blob/main` for a dirty one
link_ref() {
  if dirty; then echo blob/main; else echo "blob/$(git rev-parse HEAD)"; fi
}

# source_url DIR: the manual's Source address (its `ideil-source-url` meta tag in DIR/index.html),
# or nothing
source_url() {
  sed -n 's/.*<meta name="ideil-source-url" content="\([^"]*\)".*/\1/p' "$1/index.html" 2>/dev/null | head -1
}

# entries DIR: the manifest's entry lines for the files under DIR named by stdin
# (one python3 run for all the files: a shasum and a wc per file took seconds)
entries() {
  python3 -I -c 'import hashlib, os, sys
for f in sys.stdin.read().splitlines():
    data = open(os.path.join(sys.argv[1], f), "rb").read()
    print(f"{hashlib.sha256(data).hexdigest()}  {len(data)}  {f}")' "$1"
}

case "${1:-}" in
  source)
    [ $# -ge 2 ] || usage
    dir="$2"; shift 2; inputs=""; flavour=""; rsp=""; fp=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --inputs) inputs="${2:?}" ;; --flavour) flavour="${2:?}" ;; --rsp) rsp="${2:?}" ;;
        --docs) fp="${2:?}" ;; *) usage ;;
      esac; shift 2
    done
    [ -z "$inputs" ] || [ -n "$flavour" ] || usage
    rm -rf "$dir"; mkdir -p "$dir"
    shipped_files >"$dir/.files"
    while read -r f; do mkdir -p "$dir/$(dirname "$f")"; cp "$f" "$dir/$f"; done <"$dir/.files"
    body="$(entries "$dir" <"$dir/.files")"; rm -f "$dir/.files"
    full="$(printf '%s\n' "$body" | shasum -a 256 | cut -d' ' -f1)"; hash="$(printf '%s' "$full" | cut -c1-12)"
    ih=""
    if [ -n "$inputs" ]; then
      d=0; if dirty; then d=1; fi
      args=(inputs "$inputs" --flavour "$flavour" --source-hash "$full" --commit "$(git rev-parse HEAD)"
            --dirty "$d" --links "$(link_ref)")
      [ -n "$rsp" ] && args+=(--rsp "$rsp")
      [ -n "$fp" ] && args+=(--docs-fingerprint "$fp")
      python3 -I scripts/build-manifest.py "${args[@]}" || exit 1
      ih="$(shasum -a 256 "$inputs" | cut -c1-12)"
    fi
    id="$(identity_of "$hash" "$ih")"
    { printf '# identity: %s\n' "$id"; printf '%s\n' "$body"; } >"$dir/MANIFEST"
    find "$dir" -type f -exec chmod a-w {} +
    echo "$id" ;;
  stamp)
    [ $# -eq 3 ] || usage
    python3 -I - "$2" "$3" <<'PY'
import sys
path, ident = sys.argv[1], sys.argv[2].encode()
marker, size = b"@ideil-identity@", 240
data = bytearray(open(path, "rb").read())
at = data.find(marker)
if at < 0 or data.find(marker, at + 1) >= 0:
    sys.exit(f"identity: {path}: expected exactly one identity slot")
if len(ident) > size or b"#" in ident or not ident.isascii():
    sys.exit("identity: the identity must be ASCII, at most 240 bytes, without '#'")
start = at + len(marker)
data[start:start + size] = ident + b"#" * (size - len(ident))
open(path, "wb").write(bytes(data))
PY
    ;;
  read)
    [ $# -eq 2 ] || usage
    python3 -I - "$2" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
at = data.find(b"@ideil-identity@")
if at < 0:
    sys.exit(f"identity: {sys.argv[1]}: no identity slot")
print(data[at + 16:at + 256].split(b"#")[0].decode().strip())
PY
    ;;
  html)
    [ $# -eq 3 ] || usage
    find "$2" -name '*.html' -print0 | xargs -0 grep -l -- '<!--ideil-identity-->' 2>/dev/null \
      | IDEIL_IDENTITY="$3" xargs perl -0pi -e 's/<!--ideil-identity-->.*?<!--\/ideil-identity-->/<!--ideil-identity-->$ENV{IDEIL_IDENTITY}<!--\/ideil-identity-->/gs' ;;
  verify)
    [ $# -eq 2 ] || usage
    dir="$2"; m="$dir/MANIFEST"
    [ -f "$m" ] || { echo "identity: $m missing" >&2; exit 1; }
    id="$(sed -n '1s/^# identity: //p' "$m")"
    body="$(sed '1d' "$m")"
    hash="$(printf '%s\n' "$body" | shasum -a 256 | cut -c1-12)"
    case "$id" in *"source $hash,"*) ;; *) echo "identity: the manifest's hash $hash is not the one its identity names ($id)" >&2; exit 1 ;; esac
    now="$(printf '%s\n' "$body" | awk '{ print $3 }' | entries "$dir")"
    [ "$now" = "$body" ] || { echo "identity: files under $dir differ from MANIFEST" >&2; exit 1; }
    echo "$id" ;;
  srclinks)
    [ $# -eq 2 ] || usage
    url="$(source_url "$2")"
    case "$url" in
      "") echo none ;;
      */blob/main)
        ref="$(link_ref)"
        if [ "$ref" = blob/main ]; then echo "blob/main (dirty tree)"; exit 0; fi
        base="${url%/main}"
        find "$2" -name '*.html' -print0 | xargs -0 grep -lF -- "$url" 2>/dev/null \
          | IDEIL_FROM="$url" IDEIL_TO="$base/${ref#blob/}" xargs perl -pi -e 's/\Q$ENV{IDEIL_FROM}\E(?=["\/#])/$ENV{IDEIL_TO}/g'
        echo "$ref" ;;
      *) echo "identity: the manual's Source address $url does not end in /blob/main" >&2; exit 1 ;;
    esac ;;
  links)
    [ $# -eq 2 ] || usage
    url="$(source_url "$2")"
    case "$url" in "") echo none ;; */blob/*) echo "blob/${url##*/blob/}" ;; *) echo "$url" ;; esac ;;
  *) usage ;;
esac
