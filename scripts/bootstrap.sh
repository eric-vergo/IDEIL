#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Bootstrap IDEiL: the Lean toolchain, the test tooling and the vendored kernel checker.
#   bash scripts/bootstrap.sh                   everything below
#   bash scripts/bootstrap.sh --toolchain-only  only elan and the pinned toolchain
# macOS: installs elan when missing, then the toolchain the checkout's lean-toolchain pins; elan's
# default toolchain is left as it was (the checkout picks its own from lean-toolchain), and the
# command that makes it the default is printed for those who want it. Needs Node 22; installs the
# Python test dependencies (pexpect, pyte). Linux x86_64 containers where lean-lang.org is blocked:
# downloads the Lean tarball from GitHub into /opt/lean. Both: npm packages of tests/harness (and
# the exec bit of node-pty's spawn-helper), Playwright with Chromium on macOS when missing, and
# vendor/lean4lean cloned at a pinned commit with vendor/patches/lean4lean.patch applied.
# scripts/toolchain-suites-check.py (rule G) checks that no script runs `elan default` and runs
# the toolchain step under a scratch ELAN_HOME.
# Exit status: 0 when every step succeeded; 1 when Node is missing; 2 on a bad option; otherwise
# the status of the first failing step (set -e).
# Shell, not Lean: it runs before anything of IDEiL can be built and only orchestrates installers
# (elan, pip, npm, curl, git).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN="$(tr -d '[:space:]' <"$HERE/lean-toolchain")"
VER="${TOOLCHAIN##*:v}"
OS="$(uname -s)"
toolchain_only=0
for a in "$@"; do
  case "$a" in
    --toolchain-only) toolchain_only=1 ;;
    *) echo "usage: bootstrap.sh [--toolchain-only]" >&2; exit 2 ;;
  esac
done

if [ "$OS" = "Darwin" ]; then
  if ! command -v elan >/dev/null 2>&1; then
    curl https://elan.lean-lang.org/elan-init.sh -sSf | sh -s -- -y --default-toolchain none
    export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"
  fi
  elan toolchain install "$TOOLCHAIN" || true
  # lean-toolchain in the checkout pins the version and elan picks it up there, so the machine's
  # default stays as it was. Outside a Lake project elan's proxy uses the default: IDEiL's external
  # engine on a loose file needs one, which the owner of the machine chooses.
  echo "Installed $TOOLCHAIN; elan's default toolchain was left as it was."
  echo "To make it the default too (lean outside a Lake project uses it): elan default $TOOLCHAIN"
  [ "$toolchain_only" = 0 ] || exit 0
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
  [ "$toolchain_only" = 0 ] || exit 0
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
