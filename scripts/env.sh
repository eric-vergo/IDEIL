# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Source this to put the Lean toolchain on PATH: `source scripts/env.sh`.
# macOS (elan): PATH gets ~/.elan/bin, then the real toolchain's bin first (elan proxies lean and
# lake but not the bundled checkers: con-leche, leanchecker, leanexport, ...; and its `lean` proxy
# fails outside a project unless a default toolchain is set), so tests that spawn `lean --server` in
# /tmp and tests that call `con-leche` directly both work.
# Linux (no elan): IDEIL_TOOLCHAIN (default /opt/lean/lean-4.35.0-linux) is put on PATH and exported
# as LEAN_SYSROOT, and PLAYWRIGHT_BROWSERS_PATH defaults to /opt/pw-browsers.
# Exit status: none of its own (it is sourced; its last command's status is returned).
# Shell, not Lean: it sets the environment variables of the calling shell, which only sourcing can
# do, before any Lean program can be located.
if [ "$(uname -s)" = "Darwin" ]; then
  export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"
  # elan proxies lean/lake but not the bundled checkers (con-leche, leanchecker, leanexport, ...),
  # and its `lean` proxy fails outside a project unless a default toolchain is set. Put the
  # real toolchain bin first so tests that spawn `lean --server` in /tmp and tests that call
  # `con-leche` directly both work.
  _ideil_prefix="$(lean --print-prefix 2>/dev/null)"
  [ -n "$_ideil_prefix" ] && export PATH="$_ideil_prefix/bin:$PATH"
  unset _ideil_prefix
else
  export IDEIL_TOOLCHAIN="${IDEIL_TOOLCHAIN:-/opt/lean/lean-4.35.0-linux}"
  export PATH="$IDEIL_TOOLCHAIN/bin:$PATH"
  export LEAN_SYSROOT="$IDEIL_TOOLCHAIN"
  export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
fi
