#!/usr/bin/env bash
# Bootstrap IDEIL in a fresh Linux x86_64 container (no elan; lean-lang.org blocked).
set -euo pipefail
VER=4.35.0
DEST=/opt/lean
mkdir -p "$DEST"
if [ ! -x "$DEST/lean-$VER-linux/bin/lean" ]; then
  pip3 install -q zstandard
  curl -sS -L -o "$DEST/lean-$VER-linux.tar.zst" \
    "https://github.com/leanprover/lean4/releases/download/v$VER/lean-$VER-linux.tar.zst"
  python3 - "$DEST" "$VER" <<'PY'
import sys, zstandard, tarfile
dest, ver = sys.argv[1], sys.argv[2]
with open(f"{dest}/lean-{ver}-linux.tar.zst", "rb") as f:
    r = zstandard.ZstdDecompressor().stream_reader(f)
    with tarfile.open(fileobj=r, mode="r|") as t:
        t.extractall(dest)
PY
fi
pip3 install -q pexpect pyte
HERE="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$HERE/tests/harness/package.json" ]; then
  (cd "$HERE/tests/harness" && npm install --silent)
fi
mkdir -p "$HERE/vendor"
if [ ! -d "$HERE/vendor/lean4lean" ]; then
  git clone --quiet https://github.com/digama0/lean4lean.git "$HERE/vendor/lean4lean"
  # the patch is made against this commit (WP-07)
  git -C "$HERE/vendor/lean4lean" checkout --quiet 67f63b0c818920dfaed2ad07ccff187a6a8fe1e3
  if [ -f "$HERE/vendor/patches/lean4lean.patch" ]; then
    (cd "$HERE/vendor/lean4lean" && git apply "$HERE/vendor/patches/lean4lean.patch")
  fi
fi
echo "bootstrap done. source scripts/env.sh"
