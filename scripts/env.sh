# source this: sets up the pinned Lean toolchain and harness paths
export IDEIL_TOOLCHAIN="${IDEIL_TOOLCHAIN:-/opt/lean/lean-4.35.0-linux}"
export PATH="$IDEIL_TOOLCHAIN/bin:$PATH"
export LEAN_SYSROOT="$IDEIL_TOOLCHAIN"
export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
