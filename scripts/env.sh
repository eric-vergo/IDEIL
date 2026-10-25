# source this. On macOS with elan nothing is needed beyond PATH to ~/.elan/bin.
if [ "$(uname -s)" = "Darwin" ]; then
  export PATH="$HOME/.elan/bin:$PATH"
  # elan proxies lean/lake but not the bundled checkers (con-leche, leanchecker, leanexport, ...),
  # and its `lean` proxy fails outside a project unless a default toolchain is set. Put the
  # real toolchain bin first so tests that spawn `lean --server` in /tmp and tests that call
  # `con-leche` directly both work.
  _ideil_prefix="$(lean --print-prefix 2>/dev/null)"
  [ -n "$_ideil_prefix" ] && export PATH="$_ideil_prefix/bin:$PATH"
  unset _ideil_prefix
  # Homebrew's LLVM is keg-only (not in /opt/homebrew/bin). Appended, so Apple's cc/clang stay
  # first and only llvm-mc / llvm-objdump (WP-12 native-backend oracle) pick it up.
  [ -d /opt/homebrew/opt/llvm/bin ] && export PATH="$PATH:/opt/homebrew/opt/llvm/bin"
else
  export IDEIL_TOOLCHAIN="${IDEIL_TOOLCHAIN:-/opt/lean/lean-4.35.0-linux}"
  export PATH="$IDEIL_TOOLCHAIN/bin:$PATH"
  export LEAN_SYSROOT="$IDEIL_TOOLCHAIN"
  export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
fi
