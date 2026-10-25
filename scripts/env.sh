# source this. On macOS with elan nothing is needed beyond PATH to ~/.elan/bin.
if [ "$(uname -s)" = "Darwin" ]; then
  export PATH="$HOME/.elan/bin:$PATH"
else
  export IDEIL_TOOLCHAIN="${IDEIL_TOOLCHAIN:-/opt/lean/lean-4.35.0-linux}"
  export PATH="$IDEIL_TOOLCHAIN/bin:$PATH"
  export LEAN_SYSROOT="$IDEIL_TOOLCHAIN"
  export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
fi
