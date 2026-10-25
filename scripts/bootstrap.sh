#!/usr/bin/env bash
# Bootstrap IDEIL. Works on macOS (via elan) and on Linux x86_64 containers where
# lean-lang.org is blocked (direct GitHub tarball).
set -euo pipefail
VER=4.35.0
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OS="$(uname -s)"

if [ "$OS" = "Darwin" ]; then
  if ! command -v elan >/dev/null 2>&1; then
    curl https://elan.lean-lang.org/elan-init.sh -sSf | sh -s -- -y --default-toolchain none
    export PATH="$HOME/.elan/bin:$PATH"
  fi
  elan toolchain install "leanprover/lean4:v$VER" || true
  # lean-toolchain in the repo pins the version; elan picks it up automatically.
  command -v node >/dev/null 2>&1 || { echo "install Node 22 (brew install node@22)"; exit 1; }
  python3 -m pip install -q --user pexpect pyte || pip3 install -q pexpect pyte
else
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
fi

if [ -f "$HERE/tests/harness/package.json" ]; then
  (cd "$HERE/tests/harness" && npm install --silent)
fi
# Playwright + Chromium for screenshots (the Linux container has them preinstalled at /opt/pw-browsers).
if [ "$OS" = "Darwin" ] && ! node -e "require('playwright')" 2>/dev/null; then
  npm install -g playwright && npx playwright install chromium
fi

mkdir -p "$HERE/vendor"
if [ ! -d "$HERE/vendor/lean4lean" ]; then
  git clone --quiet https://github.com/digama0/lean4lean.git "$HERE/vendor/lean4lean"
  # the patch is made against this commit (WP-07)
  git -C "$HERE/vendor/lean4lean" checkout --quiet 67f63b0c818920dfaed2ad07ccff187a6a8fe1e3
  if [ -s "$HERE/vendor/patches/lean4lean.patch" ]; then
    (cd "$HERE/vendor/lean4lean" && git apply "$HERE/vendor/patches/lean4lean.patch")
  fi
fi
echo "bootstrap done. On macOS elan provides lean/lake; on Linux: source scripts/env.sh"
