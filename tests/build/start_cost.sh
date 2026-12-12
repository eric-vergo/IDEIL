#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The cost of starting a test program: `ideil-test` and `ideil-gui-test`, each started with one
# small unit selected (IDEIL_TEST_UNITS), must use at most BOUND seconds of CPU time (user and
# system, the program and its children). A module of LeanTests that computes a value when the
# program starts (a constant without parameters whose value is a search or a large table) makes
# every start pay for it, and some units start their own program a hundred times
# (LeanTests/SharedSettingsFolder.lean); such a value is a function of `()` that its check calls.
# The bound is on CPU time, which the load of the machine does not change, and it is many times a
# good start (about 0.1 s), so it finds a start that computes, not a small drift. Each program is
# built first (nothing to do after a gate's build).
#   bash tests/build/start_cost.sh
# Exit status: 0 when both starts are under the bound, 1 otherwise (the times printed), 2 when a
# program cannot be built or its unit does not run.
# Shell, not Lean: it measures the whole process from outside, the initialisers of every module
# included, which run before any Lean code of a test can read a clock.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/crashpad-off.sh
source scripts/home-isolate.sh
BOUND=1.0
"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-test ideil-gui-test >/dev/null 2>&1 \
  || { echo "start_cost: the test programs do not build"; exit 2; }

# cpu_of PROG UNIT: the CPU seconds (user and system) of PROG run with only UNIT selected, printed;
# fails when the run fails.
cpu_of() {
  local t TIMEFORMAT='%U %S'
  t="$( { time IDEIL_TEST_UNITS="$2" "$1" >/dev/null 2>&1; } 2>&1; echo "status $?" )"
  case "$t" in *"status 0") ;; *) return 1 ;; esac
  printf '%s\n' "$t" | awk 'NR == 1 { printf "%.3f\n", $1 + $2 }'
}

fail=0
while read -r prog unit; do
  cpu="$(cpu_of "./.lake/build/bin/$prog" "$unit")" || { echo "start_cost: $prog did not run the unit $unit"; exit 2; }
  if awk -v c="$cpu" -v b="$BOUND" 'BEGIN { exit !(c <= b) }'; then
    echo "start_cost: $prog starts and runs $unit in $cpu s of CPU time (bound $BOUND s)"
  else
    echo "start_cost: FAIL $prog needs $cpu s of CPU time to start and run $unit (bound $BOUND s): a module computes a value when the program starts"
    fail=1
  fi
done <<'UNITS'
ideil-test coreChecks
ideil-gui-test MacMenuBar.run
UNITS
[ "$fail" = 0 ] && echo "start_cost: PASS" || { echo "start_cost: FAIL"; exit 1; }
