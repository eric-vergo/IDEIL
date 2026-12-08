#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# A test run removes only the scratch home it made (scripts/home-isolate.sh and its Python twin
# scripts/home_isolate.py), in a private root (IDEIL_HOME_ROOT), never in the shared /tmp:
#   1. a foreign home under the root (the scratch-home name, a day and a half old, as a long run's home
#      looks to a later one) survives a run of each that makes its own home;
#   2. the home each run made is gone when the run ends;
#   3. a nested script (it keeps the home it was given) removes nothing;
#   4. every script that sources home-isolate.sh and sets its own EXIT trap calls `ideil_home_done` in it
#      (its trap replaces the one home-isolate.sh set).
# Usage: bash tests/build/home_isolate_test.sh     Exit status: 0 when every check passes, else 1.
# Shell, not Lean: it tests how a sourced shell file and a Python module act on folders.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
bad=0; rh="${IDEIL_REAL_HOME:-$HOME}"  # the real home: the runs below start as from a fresh shell
# fail <what>: report a failed check
fail() { echo "home-isolate test: FAIL $*"; bad=1; }
priv="$(mktemp -d /tmp/ideil-home-test.XXXXXX)" || exit 2
trap 'rm -rf "$priv"' EXIT  # the private root, made above by this run
foreign="$priv/ideil-home.foreign"
# plant: the foreign home, made again before each run
plant() { mkdir -p "$foreign" && : >"$foreign/.ideil-suite-trust" && touch -t "$(date -v-36H +%Y%m%d%H%M)" "$foreign"; }
plant
# a run of the shell file from a clean environment: it prints the home it made
made="$(env -u IDEIL_REAL_HOME IDEIL_HOME_ROOT="$priv" HOME="$rh" \
  bash -c 'source scripts/home-isolate.sh >/dev/null && echo "$HOME"' 2>/dev/null)"
[ -d "$foreign" ] || fail "the shell run removed a foreign home under the root"
case "$made" in "$priv"/ideil-home.*) [ -e "$made" ] && fail "the shell run left its own home $made" ;;
  *) fail "the shell run made no home under the root (got '$made')" ;; esac
# a run with its own EXIT trap that calls ideil_home_done
made="$(env -u IDEIL_REAL_HOME IDEIL_HOME_ROOT="$priv" HOME="$rh" \
  bash -c 'source scripts/home-isolate.sh >/dev/null && trap "ideil_home_done" EXIT && echo "$HOME"' 2>/dev/null)"
[ -n "$made" ] && [ -e "$made" ] && fail "a run with its own trap left its home $made"
# a nested run keeps the home it was given and removes nothing
given="$(mktemp -d "$priv/ideil-home.XXXXXX")"
env IDEIL_REAL_HOME="$rh" HOME="$given" IDEIL_HOME_ROOT="$priv" \
  bash -c 'source scripts/home-isolate.sh >/dev/null' 2>/dev/null
[ -d "$given" ] || fail "a nested run removed the home it was given"
# the Python twin
plant
made="$(env -u IDEIL_REAL_HOME IDEIL_HOME_ROOT="$priv" HOME="$rh" \
  python3 -I -c 'import sys; sys.path.insert(0, "scripts"); import home_isolate; print(home_isolate.isolate())' 2>/dev/null)"
[ -d "$foreign" ] || fail "the Python run removed a foreign home under the root"
case "$made" in "$priv"/ideil-home.*) [ -e "$made" ] && fail "the Python run left its own home $made" ;;
  *) fail "the Python run made no home under the root (got '$made')" ;; esac
# every own EXIT trap of a script that sources home-isolate.sh removes the home
for f in $(git grep -l -E '^[[:space:]]*(source|\.)[[:space:]][^#]*home-isolate\.sh' -- '*.sh' ':!scripts/home-isolate.sh' ':!tests/build/home_isolate_test.sh'); do
  grep -E '^[^#]*\btrap [^#]*EXIT' "$f" | grep -vq 'ideil_home_done' &&
    fail "$f sets an EXIT trap that does not call ideil_home_done"
done
if [ "$bad" = 0 ]; then echo "home-isolate test: PASS"; exit 0; fi
exit 1
