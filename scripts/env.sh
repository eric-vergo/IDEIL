# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Source this to put the Lean toolchain on PATH: `source scripts/env.sh`. scripts/home-isolate.sh
# sources it too, so every suite runs under the toolchain fixed here; scripts/home_isolate.py is
# its Python twin (docs/decisions/WP7-TR5-suite-toolchain.md).
# macOS (elan): the toolchain is the one this checkout's lean-toolchain names, IDEIL_SUITE_TOOLCHAIN
# (leanprover/lean4:v4.35.0), found in elan's folder by name: IDEIL_SUITE_TOOLCHAIN_DIR =
# $ELAN_HOME/toolchains/leanprover--lean4---v4.35.0. Its bin goes first on PATH, then elan's
# proxies ($ELAN_HOME/bin). elan is never asked: neither its default toolchain nor the current
# directory's lean-toolchain decides which `lean` and `lake` a suite runs, and the real bin also
# holds the checkers elan does not proxy (con-leche, leanchecker, leanexport, ...). A suite that
# runs a fixture on another toolchain calls that toolchain by full path:
# `ideil_toolchain_dir <name>` prints its folder, or fails when it is not installed (skip, naming it).
# Linux (no elan): IDEIL_TOOLCHAIN (default /opt/lean/lean-4.35.0-linux) is put on PATH and exported
# as LEAN_SYSROOT and IDEIL_SUITE_TOOLCHAIN_DIR, and PLAYWRIGHT_BROWSERS_PATH defaults to
# /opt/pw-browsers.
# Exit status: none of its own (it is sourced; its last command's status is returned).
# Shell, not Lean: it sets the environment variables of the calling shell, which only sourcing can
# do, before any Lean program can be located.

# ideil_toolchain_dir <name>: the folder of toolchain <name> (`leanprover/lean4:v4.34.1`, or the short
# `v4.34.1`) in elan's toolchains, printed; status 1 when it is not installed there.
ideil_toolchain_dir() {
  local t="$1" d
  case "$t" in *:*) ;; *) t="leanprover/lean4:$t" ;; esac
  d="${ELAN_HOME:-$HOME/.elan}/toolchains/$(printf '%s' "$t" | sed 's|/|--|g; s|:|---|g')"
  [ -x "$d/bin/lean" ] || return 1
  printf '%s\n' "$d"
}

if [ "$(uname -s)" = "Darwin" ]; then
  export ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"
  case ":$PATH:" in *":$ELAN_HOME/bin:"*) ;; *) export PATH="$ELAN_HOME/bin:$PATH" ;; esac
  # this file's folder: BASH_SOURCE in bash, the zsh prompt escape %x when sourced from zsh
  _ideil_env="${BASH_SOURCE[0]:-${(%):-%x}}"
  IDEIL_SUITE_TOOLCHAIN="$(tr -d '[:space:]' <"$(cd "$(dirname "$_ideil_env")/.." && pwd)/lean-toolchain")"
  unset _ideil_env
  export IDEIL_SUITE_TOOLCHAIN
  if IDEIL_SUITE_TOOLCHAIN_DIR="$(ideil_toolchain_dir "$IDEIL_SUITE_TOOLCHAIN")"; then
    export IDEIL_SUITE_TOOLCHAIN_DIR
    case "$PATH:" in "$IDEIL_SUITE_TOOLCHAIN_DIR/bin:"*) ;;
      *) export PATH="$IDEIL_SUITE_TOOLCHAIN_DIR/bin:$PATH" ;; esac
  else
    unset IDEIL_SUITE_TOOLCHAIN_DIR
    echo "env.sh: $IDEIL_SUITE_TOOLCHAIN is not installed in $ELAN_HOME/toolchains" \
      "(elan toolchain install $IDEIL_SUITE_TOOLCHAIN)" >&2
  fi
else
  export IDEIL_TOOLCHAIN="${IDEIL_TOOLCHAIN:-/opt/lean/lean-4.35.0-linux}"
  export PATH="$IDEIL_TOOLCHAIN/bin:$PATH"
  export LEAN_SYSROOT="$IDEIL_TOOLCHAIN"
  export IDEIL_SUITE_TOOLCHAIN_DIR="$IDEIL_TOOLCHAIN"
  export PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
fi
