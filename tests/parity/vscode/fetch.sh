#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Fetch, verify and prepare the pinned VS Code copy and lean4 extension of the side-by-side harness
# (docs/decisions/WP7-FE3-vscode-harness.md). Re-run it after a reboot or on a fresh machine:
#   bash tests/parity/vscode/fetch.sh            fetch what is missing, verify, unpack, prepare
#   bash tests/parity/vscode/fetch.sh --status   print the pins and what is in the scratch folder
# Contract:
# - Downloads only the two URLs of pins.txt (Microsoft's VS Code host, the Open VSX registry), into
#   the scratch folder VSCODE_SCRATCH (isolate.sh; default /tmp/ideil-vscode: outside the home
#   folder, every checkout and /Applications; after a reboot this script re-creates it); an
#   interrupted download resumes; each file's SHA-256 must equal its pin. The environment that links a shell to the owner's running
#   VS Code is removed first (isolate.sh).
# - The official archive's signature is checked (codesign --verify --deep --strict) before the copy is
#   changed. Then the copy (never the installed app) gets its own identity so that it cannot be taken
#   for the owner's VS Code: bundle id local.parityharness.code, no URL schemes and no document types
#   (Launch Services never offers it as a handler), re-signed ad hoc. Its name stays "Code": Electron
#   finds its helper apps by that name.
# - The extension is unpacked into the scratch extensions folder only (no Marketplace access).
# - It never touches /Applications/Visual Studio Code.app, ~/Library/Application Support/Code or
#   ~/.vscode; vscode_guard.py checks that around every session.
# Exit status: 0 ready; 1 a hash, signature or preparation step failed; 2 bad usage or low disk.
# Shell, not Lean: it runs before anything is built and only calls curl, shasum, ditto and codesign.
source "$(dirname "${BASH_SOURCE[0]}")/../../../scripts/crashpad-off.sh" || exit 2
source "$(dirname "${BASH_SOURCE[0]}")/../../../scripts/home-isolate.sh" || exit 2
source "$(dirname "${BASH_SOURCE[0]}")/isolate.sh" || exit 2
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
scratch="$VSCODE_SCRATCH"
pins="$here/pins.txt"

pin() { awk -v k="$1" '$1 == k { print $2 }' "$pins"; }  # the value of one pin
sha() { shasum -a 256 "$1" | awk '{print $1}'; }          # SHA-256 of a file

app="$scratch/app/VSCode-$(pin vscode_version).app"
zip="$scratch/dl/VSCode-darwin-arm64-$(pin vscode_version).zip"
vsix="$scratch/dl/leanprover.lean4-$(pin lean4_version).vsix"

# Prints the pins and the state of the scratch folder.
status() {
  echo "scratch: $scratch"
  echo "vscode:  $(pin vscode_version) $(pin vscode_url)"
  echo "         sha256 $(pin vscode_sha256), $(pin vscode_bytes) bytes"
  echo "lean4:   $(pin lean4_version) $(pin lean4_url)"
  echo "         sha256 $(pin lean4_sha256), $(pin lean4_bytes) bytes"
  for f in "$zip" "$vsix"; do
    if [ -f "$f" ]; then echo "present: $f ($(stat -f %z "$f") bytes, sha256 $(sha "$f"))"
    else echo "missing: $f"; fi
  done
  [ -d "$app" ] && echo "app:     $app ($(defaults read "$app/Contents/Info.plist" CFBundleIdentifier))" \
    || echo "app:     missing"
  ls -d "$scratch"/ext/leanprover.lean4-* 2>/dev/null | sed 's/^/ext:     /' || echo "ext:     missing"
}

# Downloads URL $1 to $2 unless $2 exists with SHA-256 $3 (PENDING: accept and print the value).
fetch() {
  local url="$1" out="$2" want="$3" got
  if [ -f "$out" ] && { [ "$want" = PENDING ] || [ "$(sha "$out")" = "$want" ]; }; then
    echo "fetch: have $out"; return 0
  fi
  echo "fetch: $url -> $out"
  curl -fsSL --retry 3 --proto '=https' -C - -o "$out.part" "$url"
  got="$(sha "$out.part")"
  if [ "$want" != PENDING ] && [ "$got" != "$want" ]; then
    echo "fetch: SHA-256 mismatch for $out.part: got $got, pinned $want" >&2; exit 1
  fi
  [ "$want" = PENDING ] && echo "fetch: first fetch, record this pin: sha256 $got"
  mv "$out.part" "$out"
}

# Unpacks the archive, checks Microsoft's signature, then gives the copy its own identity.
prepare_app() {
  [ -d "$app" ] && { echo "app: have $app"; return 0; }
  local tmp="$scratch/app/.unpack"
  rm -rf "$tmp"; mkdir -p "$tmp"
  ditto -x -k "$zip" "$tmp"
  codesign --verify --deep --strict "$tmp/Visual Studio Code.app"
  echo "app: Microsoft's signature verified on the unpacked archive"
  local plist="$tmp/Visual Studio Code.app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string local.parityharness.code "$plist"
  plutil -remove CFBundleURLTypes "$plist" 2>/dev/null || true
  plutil -remove CFBundleDocumentTypes "$plist" 2>/dev/null || true
  plutil -remove UTExportedTypeDeclarations "$plist" 2>/dev/null || true
  plutil -remove UTImportedTypeDeclarations "$plist" 2>/dev/null || true
  codesign --force --sign - "$tmp/Visual Studio Code.app"
  mv "$tmp/Visual Studio Code.app" "$app"
  rmdir "$tmp"
  echo "app: prepared $app (bundle id local.parityharness.code, no handlers, ad-hoc signed)"
}

# Installs the pinned .vsix into the scratch extensions folder by unpacking it and writing the
# folder's index (extensions.json) with that one entry. Not through the copy's CLI: the CLI also
# fetches the extension's pack members from the Marketplace (lean4 0.0.241 lists tombi-toml.tombi).
install_ext() {
  local v name dir tmp
  v="$(pin lean4_version)"; name="leanprover.lean4-$v"; dir="$scratch/ext/$name"
  if [ -f "$dir/package.json" ] && [ -f "$scratch/ext/extensions.json" ]; then
    echo "ext: have lean4 $v"; return 0
  fi
  tmp="$scratch/ext/.unpack"; rm -rf "$tmp" "$dir"; mkdir -p "$tmp"
  ditto -x -k "$vsix" "$tmp"
  mv "$tmp/extension" "$dir"; rm -rf "$tmp"
  printf '[{"identifier":{"id":"leanprover.lean4"},"version":"%s","location":{"$mid":1,"path":"%s","scheme":"file"},"relativeLocation":"%s","metadata":{"source":"vsix","pinned":true}}]\n' \
    "$v" "$dir" "$name" > "$scratch/ext/extensions.json"
  echo "ext: unpacked lean4 $v into $dir (no pack members, no Marketplace access)"
}

case "${1:-}" in
  --status) status; exit 0 ;;
  "") ;;
  *) echo "usage: fetch.sh [--status]" >&2; exit 2 ;;
esac
free_gb="$(df -g / | awk 'NR==2 {print $4}')"
[ "$free_gb" -ge 100 ] || { echo "fetch: only $free_gb GiB free (need 100)" >&2; exit 2; }
mkdir -p "$scratch/dl" "$scratch/app" "$scratch/ext" "$scratch/data"
touch "$scratch/.metadata_never_index"
fetch "$(pin vscode_url)" "$zip" "$(pin vscode_sha256)"
fetch "$(pin lean4_url)" "$vsix" "$(pin lean4_sha256)"
prepare_app
install_ext
status
