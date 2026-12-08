# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Source this right after scripts/crashpad-off.sh in every script that launches IDEiL or a test
# executable:
#   source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"             # from scripts/
#   source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"   # from tests/<x>/
# It points HOME (and CFFIXED_USER_HOME, which AppKit and Foundation read instead of HOME:
# NSHomeDirectory, the Caches and Application Support folders, WebKit's data store) at a fresh
# per-run scratch directory /tmp/ideil-home.<random> (IDEIL_HOME_ROOT in place of /tmp when set: a test of
# this file names a private folder), which the shell that made it removes when it exits (an EXIT trap;
# `ideil_home_done` below), so that even a product bug cannot write the
# real ~/.config/ideil, ~/Library/Caches/ideil or the like (docs/design/testing.md).
# What still needs the real home is passed explicitly: ELAN_HOME (and on PATH the bin of the
# toolchain the checkout names, then elan's: scripts/env.sh, sourced below), PYTHONUSERBASE (pyte lives in the user site), PLAYWRIGHT_BROWSERS_PATH.
# IDEIL_REAL_HOME keeps the real home for the tools that only read it (crashdump-check.sh,
# home-guard.sh). Nested scripts (IDEIL_REAL_HOME already set) keep the scratch home they got.
# `open -n` does not pass the shell's environment to the app it starts: IDEIL_OPEN_ISOLATE holds
# the `--env` arguments for it (`open -n ${IDEIL_OPEN_ISOLATE[@]+"${IDEIL_OPEN_ISOLATE[@]}"} …`;
# the `+` form because bash 3.2 calls an empty array unbound under `set -u`).
# NSUserDefaults cannot be redirected this way (cfprefsd writes the real ~/Library/Preferences
# whatever HOME says); scripts/home_guard.py checks that folder instead.
# There is deliberately no switch to turn it off.
# Exit status: none of its own (it is sourced).
# Shell, not Lean: it sets the calling shell's environment before any program is started, which only
# sourcing can do.
# ideil_home_done: remove the scratch home this shell made (the path recorded when it was made, and
# nothing else: never a folder found by its name, which may be another run's live home); nothing in a
# shell that made none. A script that sets its own EXIT trap after sourcing this file calls it there
# (tests/build/home_isolate_test.sh checks that every one does).
ideil_home_done() {
  if [ -n "${_IDEIL_HOME_MADE:-}" ] && [ -d "$_IDEIL_HOME_MADE" ]; then rm -rf "$_IDEIL_HOME_MADE"; fi
  _IDEIL_HOME_MADE=""
}
if [ -z "${IDEIL_REAL_HOME:-}" ] || [ "$HOME" = "$IDEIL_REAL_HOME" ]; then
  export IDEIL_REAL_HOME="$HOME"
  export ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"
  case ":$PATH:" in *":$ELAN_HOME/bin:"*) ;; *) export PATH="$ELAN_HOME/bin:$PATH" ;; esac
  if [ -z "${PYTHONUSERBASE:-}" ]; then
    _hi_ub="$(python3 -c 'import site; print(site.getuserbase())' 2>/dev/null || true)"
    [ -n "$_hi_ub" ] && export PYTHONUSERBASE="$_hi_ub"
    unset _hi_ub
  fi
  if [ "$(uname -s)" = Darwin ] && [ -z "${PLAYWRIGHT_BROWSERS_PATH:-}" ] \
      && [ -d "$HOME/Library/Caches/ms-playwright" ]; then
    export PLAYWRIGHT_BROWSERS_PATH="$HOME/Library/Caches/ms-playwright"
  fi
  _hi_h="$(mktemp -d "${IDEIL_HOME_ROOT:-/tmp}/ideil-home.XXXXXX")"
  export HOME="$_hi_h" CFFIXED_USER_HOME="$_hi_h"
  # the home this shell made, by its path (not exported: a nested script keeps its home and removes
  # nothing); removed when this shell exits, and no other folder is
  _IDEIL_HOME_MADE="$_hi_h"
  trap ideil_home_done EXIT
  unset _hi_h
fi
export CFFIXED_USER_HOME="${CFFIXED_USER_HOME:-$HOME}"
# The toolchain every suite runs under (docs/design/testing.md): the one this
# checkout's lean-toolchain names, its bin first on PATH, never elan's default (scripts/env.sh).
# shellcheck source=env.sh
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
# Workspace trust for the suites (docs/design/testing.md): unless the caller names its
# own (a test of trust itself names an empty file), IDEIL_TRUST is a file in the scratch home that
# trusts the fixture roots: /tmp, $TMPDIR and this checkout, each by its real path. Every launch below
# inherits it, so a test is trusted without saying so. The Python twin is home_isolate.trust().
if [ -z "${IDEIL_TRUST:-}" ]; then
  _hi_t="$HOME/.ideil-suite-trust"
  { (cd /tmp && pwd -P)
    [ -n "${TMPDIR:-}" ] && [ -d "$TMPDIR" ] && (cd "$TMPDIR" && pwd -P)
    (cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P); } >"$_hi_t"
  export IDEIL_TRUST="$_hi_t"
  unset _hi_t
fi
# The Library's downloads (docs/design/library-and-books.md): off unless the caller names a folder
# (a test of the Library names a scratch one), so no suite writes a Library folder. The Python
# twin is in home_isolate.isolate().
export IDEIL_LIBRARY="${IDEIL_LIBRARY:-off}"
# The status bar (docs/design/chrome.md): the product hides it unless the settings file
# says; the suites keep it shown (the test build's IDEIL_STATUS_BAR hook) unless the caller names
# another value (a test of the hidden default sets off). The Python twin is in home_isolate.isolate().
export IDEIL_STATUS_BAR="${IDEIL_STATUS_BAR:-on}"
IDEIL_OPEN_ISOLATE=(--env "HOME=$HOME" --env "CFFIXED_USER_HOME=$CFFIXED_USER_HOME"
  --env "ELAN_HOME=$ELAN_HOME" --env "IDEIL_REAL_HOME=$IDEIL_REAL_HOME" --env "PATH=$PATH"
  --env "IDEIL_TRUST=$IDEIL_TRUST" --env "IDEIL_LIBRARY=$IDEIL_LIBRARY"
  --env "IDEIL_STATUS_BAR=$IDEIL_STATUS_BAR")
