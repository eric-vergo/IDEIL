#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Bootstrap IDEiL: the Lean toolchain, the test tooling and the vendored kernel checker.
#   bash scripts/bootstrap.sh
# macOS: installs elan when missing, then Lean 4.35.0 as the default toolchain; needs Node 22;
# installs the Python test dependencies (pexpect, pyte). Linux x86_64 containers where lean-lang.org
# is blocked: downloads the Lean tarball from GitHub into /opt/lean. Both: npm packages of
# tests/harness (and the exec bit of node-pty's spawn-helper), Playwright with Chromium on macOS
# when missing, and vendor/lean4lean cloned at a pinned commit with vendor/patches/lean4lean.patch
# applied.
# Exit status: 0 when every step succeeded; 1 when Node is missing; otherwise the status of the
# first failing step (set -e).
# Shell, not Lean: it runs before anything of IDEiL can be built and only orchestrates installers
# (elan, pip, npm, curl, git).
set -euo pipefail
VER=4.35.0
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OS="$(uname -s)"

if [ "$OS" = "Darwin" ]; then
  if ! command -v elan >/dev/null 2>&1; then
    curl https://elan.lean-lang.org/elan-init.sh -sSf | sh -s -- -y --default-toolchain none
    export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"
  fi
  elan toolchain install "leanprover/lean4:v$VER" || true
  # The external engine spawns `lean --server` in the edited file's directory; outside a Lake
  # project elan's proxy needs a default toolchain or it exits with "no default toolchain configured".
  elan default "leanprover/lean4:v$VER"
  # lean-toolchain in the repo pins the version; elan picks it up automatically.
  command -v node >/dev/null 2>&1 || { echo "install Node 22 (brew install node@22)"; exit 1; }
  # system Python accepts --user; Homebrew's Python (PEP 668) needs --break-system-packages too
  python3 -m pip install -q --user pexpect pyte \
    || python3 -m pip install -q --user --break-system-packages pexpect pyte \
    || pip3 install -q pexpect pyte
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
  # npm drops the exec bit on node-pty's prebuilt spawn-helper (macOS): pty.spawn then fails with "posix_spawnp failed".
  chmod +x "$HERE"/tests/harness/node_modules/node-pty/prebuilds/*/spawn-helper 2>/dev/null || true
fi
# Playwright + Chromium for screenshots (the Linux container has them preinstalled at /opt/pw-browsers).
if [ "$OS" = "Darwin" ] && ! NODE_PATH="$(npm root -g 2>/dev/null)" node -e "require('playwright')" 2>/dev/null; then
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
