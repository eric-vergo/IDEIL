#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# A test run removes only the scratch home it made (scripts/home-isolate.sh and its Python twin
# scripts/home_isolate.py), in a private root (IDEIL_HOME_ROOT), never in the shared /tmp:
#   1. a foreign home under the root with a live holder, and one with no holder record, survive a run of each
#      that makes its own home, and the sweep (`home_isolate.py sweep`, whose root is IDEIL_HOME_ROOT);
#   2. the sweep removes a home whose holder is gone under that root (it looks where the variable says);
#   3. the home each run made is gone when the run ends: at a normal exit, through a script's own EXIT trap that
#      calls `ideil_home_done`, after `ideil_home_reexec` (a script that re-runs itself), and for Python on SIGTERM;
#   4. a nested script (it keeps the home it was given) and a subshell that calls `ideil_home_done` remove nothing;
#   5. a relative IDEIL_HOME_ROOT is made absolute;
#   6. every script that sources home-isolate.sh and sets its own EXIT trap calls `ideil_home_done` in it, and
#      every one that re-runs itself (`exec … "$0"`) after sourcing it does so through `ideil_home_reexec`;
#   7. no file under scripts/ or tests/ removes `ideil-*` folders by a name pattern (a glob or `find -name`):
#      only the sweep lists them, and it removes only homes whose holder is gone.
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
priv="$(cd "$priv" && pwd -P)"
live="$priv/ideil-home.live"; norec="$priv/ideil-home.norecord"; gone="$priv/ideil-home.gone"
# plant: the foreign homes, made again before each run: one held by this test's live shell, one without a record
plant() {
  mkdir -p "$live" "$norec"
  printf '%s %s\n' "$$" "$(ps -o lstart= -p "$$" | sed 's/^ *//; s/ *$//')" >"$live/.ideil-home-holder"
}
# fresh CMD...: run CMD as from a fresh shell (the real home, no isolation yet) with the private root
fresh() { env -u IDEIL_REAL_HOME -u _IDEIL_HOME_MADE IDEIL_HOME_ROOT="$priv" HOME="$rh" "$@"; }
# kept WHAT: both foreign homes are still there
kept() { [ -d "$live" ] && [ -d "$norec" ] || fail "$1 removed a foreign home"; }
# made_gone WHAT PATH: PATH is a home under the root, and it is gone
made_gone() {
  case "$2" in "$priv"/ideil-home.*) [ -e "$2" ] && fail "$1 left its own home $2" ;;
    *) fail "$1 made no home under the root (got '$2')" ;; esac
}
plant
made="$(fresh bash -c 'source scripts/home-isolate.sh >/dev/null && echo "$HOME"' 2>/dev/null)"
kept "the shell run"; made_gone "the shell run" "$made"
made="$(fresh bash -c 'source scripts/home-isolate.sh >/dev/null && trap "ideil_home_done" EXIT && echo "$HOME"' \
  2>/dev/null)"
kept "a run with its own trap"; made_gone "a run with its own trap" "$made"
# a run that re-runs itself: its first home is released before the exec, the second by the re-run script
out="$(fresh bash -c 'source scripts/home-isolate.sh >/dev/null && echo "$HOME" &&
  ideil_home_reexec bash -c "source scripts/home-isolate.sh >/dev/null && echo \$HOME"' 2>/dev/null)"
made_gone "a re-executed run (before the exec)" "$(echo "$out" | sed -n 1p)"
made_gone "a re-executed run (after the exec)" "$(echo "$out" | sed -n 2p)"
# a nested run and a subshell keep the home they were given
given="$(mktemp -d "$priv/ideil-home.XXXXXX")"
env IDEIL_REAL_HOME="$rh" HOME="$given" IDEIL_HOME_ROOT="$priv" _IDEIL_HOME_MADE="$given" \
  bash -c 'source scripts/home-isolate.sh >/dev/null && ideil_home_done' 2>/dev/null
[ -d "$given" ] || fail "a nested run removed the home it was given"
fresh bash -c 'source scripts/home-isolate.sh >/dev/null &&
  ( source scripts/home-isolate.sh >/dev/null; ideil_home_done ); [ -d "$HOME" ] || echo gone' 2>/dev/null |
  grep -q gone && fail "a subshell removed its parent's home"
# a relative root is made absolute
mkdir -p "$priv/rel"
made="$(cd "$priv" && env -u IDEIL_REAL_HOME IDEIL_HOME_ROOT=rel HOME="$rh" \
  bash -c "source '$root/scripts/home-isolate.sh' >/dev/null && echo \"\$HOME\"" 2>/dev/null)"
case "$made" in "$priv"/rel/ideil-home.*) ;;
  *) fail "a relative IDEIL_HOME_ROOT was not made absolute (got '$made')" ;; esac
# the Python twin: a normal exit, and SIGTERM
plant
made="$(fresh python3 -I -c 'import sys; sys.path.insert(0, "scripts"); import home_isolate
print(home_isolate.isolate())' 2>/dev/null)"
kept "the Python run"; made_gone "the Python run" "$made"
# (started by `env` itself, not through `fresh`: `$!` must be the Python process, not a subshell)
env -u IDEIL_REAL_HOME -u _IDEIL_HOME_MADE IDEIL_HOME_ROOT="$priv" HOME="$rh" python3 -I -c 'import sys, time
sys.path.insert(0, "scripts"); import home_isolate
print(home_isolate.isolate(), flush=True); time.sleep(60)' >"$priv/py.out" 2>/dev/null &
pypid=$!
for _ in $(seq 1 100); do [ -s "$priv/py.out" ] && break; sleep 0.1; done
kill -TERM "$pypid" 2>/dev/null; wait "$pypid" 2>/dev/null
made_gone "a Python run ended by SIGTERM" "$(cat "$priv/py.out")"
# the sweep looks where IDEIL_HOME_ROOT says: a home whose holder is gone goes, the foreign ones stay
plant; mkdir -p "$gone"; printf '1 Thu Jan  1 00:00:00 1970\n' >"$gone/.ideil-home-holder"
IDEIL_HOME_ROOT="$priv" python3 -I scripts/home_isolate.py sweep >/dev/null 2>&1
kept "the sweep"; [ -e "$gone" ] && fail "the sweep of IDEIL_HOME_ROOT kept a home whose holder is gone"
# each such script's own EXIT trap and every re-exec of a script that sources home-isolate.sh
for f in $(git grep -l -E '^[[:space:]]*(source|\.)[[:space:]][^#]*home-isolate\.sh' -- '*.sh' \
    ':!scripts/home-isolate.sh' ':!tests/build/home_isolate_test.sh'); do
  grep -E '^[^#]*\btrap [^#]*EXIT' "$f" | grep -vq 'ideil_home_done' &&
    fail "$f sets an EXIT trap that does not call ideil_home_done"
  awk '/^[[:space:]]*(source|\.)[[:space:]][^#]*home-isolate\.sh/ { s = 1 }
       s && /^[^#]*(^|[;&|[:space:]])exec[[:space:]][^#]*"\$0"/ { print FILENAME ":" FNR; exit }' "$f" |
    grep -q . && fail "$f re-runs itself with exec after sourcing home-isolate.sh (use ideil_home_reexec)"
done
# no removal of ideil-* folders by a name pattern (the sweep lists them by name in Python and removes only
# homes whose holder is gone)
pat='(rm[[:space:]]+-[a-zA-Z]*[rf][^#]*ideil-[A-Za-z0-9_-]*[.]?\*|-name[[:space:]]+.?ideil-[^#]*(-delete|-exec[[:space:]]+rm))'
hits="$(git grep -n -E "$pat" -- 'scripts/*' 'tests/*' ':!tests/build/home_isolate_test.sh' 2>/dev/null)"
[ -n "$hits" ] && fail "a removal by a name pattern of shared temporary folders: $hits"
if [ "$bad" = 0 ]; then echo "home-isolate test: PASS"; exit 0; fi
exit 1
