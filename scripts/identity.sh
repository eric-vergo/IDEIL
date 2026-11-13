#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The build identity of a bundle: one line that the app's binaries, its About panel, the bundled
# manual and the bundled source all carry, so each can be traced to the same sources.
#
#   bash scripts/identity.sh source DIR        copy the production source into DIR, write
#                                              DIR/MANIFEST, print the identity
#   bash scripts/identity.sh stamp BIN ID      write identity ID into binary BIN's identity slot
#   bash scripts/identity.sh read BIN          print the identity stamped into BIN (empty: none)
#   bash scripts/identity.sh html DIR ID       put ID into every .html file under DIR (the
#                                              manual's footer and "This Build" page, Credits.html)
#   bash scripts/identity.sh verify DIR        check DIR/MANIFEST against the files beside it and
#                                              print the identity it records
#
# The identity: `<version> (commit <12 hex>[-dirty], source <12 hex>, Lean <toolchain>, <date>)`.
#   version    Ideil.version (Ideil/Core/Version.lean)
#   commit     git rev-parse HEAD, 12 digits; `-dirty` when a tracked file differs from HEAD
#   source     the first 12 digits of the sha256 of DIR/MANIFEST's entry lines: the hash of the
#              shipped source, file by file (so a dirty tree's identity names its actual content)
#   Lean       the version in lean-toolchain (`leanprover/lean4:v4.35.0` → `4.35.0`)
#   date       the build date, UTC, from SOURCE_DATE_EPOCH when set, else today (date only)
# The shipped source (`source`): the tracked and the untracked, not ignored files among the Lean
# sources of Ideil/ and IdeilGui/, the roots (Ideil.lean, IdeilGui.lean, Main.lean, ProductMain.lean,
# EngineMain.lean), lakefile.lean, lean-toolchain, lake-manifest.json, LICENSE, the C and
# Objective-C under c/ and mac/ (*.c, *.m, *.h), and the proofs package (proofs/: its Lean files,
# lakefile, toolchain and manifest, which the manual's "Proved Properties" chapter links into); not
# the tests, the docs or the manual. MANIFEST is
# `# identity: <ID>`, then one `<sha256>  <bytes>  <path>` line per file, sorted by path.
# The slot (`stamp`, `read`): Ideil.identitySlot, the marker `@ideil-identity@` and 240 bytes of
# `#`, compiled into every IDEiL executable exactly once; `stamp` overwrites those bytes in place
# (the identity, padded with `#`), so the binary must be signed afterwards. `lake build` never
# writes a stamp: the built binaries stay the same for the same sources (scripts/tree-stamp.sh).
# `html`: the text between `<!--ideil-identity-->` and `<!--/ideil-identity-->` becomes ID.
# Exit status: 0 on success, 1 on a failure (no slot, two slots, a bad manifest), 2 on bad usage.
# Shell, not Lean: it runs while scripts/bundle-app.sh assembles the bundle, on files git lists and
# on the bytes of built binaries; the byte patch and the hashing are a few lines of python3.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# usage: print the header's usage lines and exit 2
usage() { sed -n '6,15p' "$0" >&2; exit 2; }

# shipped_files: the shipped source's paths, one per line, sorted (see the header)
shipped_files() {
  git ls-files --cached --others --exclude-standard -- Ideil.lean IdeilGui.lean Main.lean ProductMain.lean \
    EngineMain.lean lakefile.lean lean-toolchain lake-manifest.json LICENSE 'Ideil/**.lean' 'IdeilGui/**.lean' \
    'c/*.c' 'c/*.m' 'c/*.h' 'mac/*.c' 'mac/*.m' 'mac/*.h' \
    'proofs/*.lean' 'proofs/**.lean' proofs/lean-toolchain proofs/lake-manifest.json \
    | while read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done | LC_ALL=C sort -u
}

# identity_of HASH: the identity line for a source hash
identity_of() {
  local version commit lean day
  version="$(sed -n 's/^def version : String := "\(.*\)"/\1/p' Ideil/Core/Version.lean)"
  commit="$(git rev-parse HEAD | cut -c1-12)"
  git diff --quiet HEAD -- 2>/dev/null || commit="$commit-dirty"
  lean="$(sed 's/.*:v\{0,1\}//' lean-toolchain)"
  if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then day="$(date -u -r "$SOURCE_DATE_EPOCH" +%Y-%m-%d)"
  else day="$(date -u +%Y-%m-%d)"; fi
  printf '%s (commit %s, source %s, Lean %s, %s)\n' "$version" "$commit" "$1" "$lean" "$day"
}

# entries DIR: the manifest's entry lines for the files under DIR named by stdin
entries() {
  local f
  while read -r f; do
    printf '%s  %s  %s\n' "$(shasum -a 256 "$1/$f" | cut -d' ' -f1)" "$(wc -c <"$1/$f" | tr -d ' ')" "$f"
  done
}

case "${1:-}" in
  source)
    [ $# -eq 2 ] || usage
    dir="$2"; rm -rf "$dir"; mkdir -p "$dir"
    shipped_files >"$dir/.files"
    while read -r f; do mkdir -p "$dir/$(dirname "$f")"; cp "$f" "$dir/$f"; done <"$dir/.files"
    body="$(entries "$dir" <"$dir/.files")"; rm -f "$dir/.files"
    hash="$(printf '%s\n' "$body" | shasum -a 256 | cut -c1-12)"
    id="$(identity_of "$hash")"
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
  *) usage ;;
esac
