#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The long fuzz run, on request: ideil-fuzz (LeanTests/FuzzMain.lean) at fresh random seeds with
# inputs four times as long as the qa.sh stage's, until the time is up; every seed it used is printed,
# and each failing input is shrunk and written to tests/fixtures/fuzz/<target>/ as a regression case
# (review it, fix the defect or name it open-<hash>.bin: a known open defect's input is named so, commit it).
#   bash scripts/fuzz-long.sh [SECONDS] [ideil-fuzz options…]   (600 s by default)
# Exit status: ideil-fuzz's (0 when every round passed, 1 on a failure, 2 on a bad argument).
# Shell, not Lean: it builds the executable and starts it with crash dumps switched off.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # a crashing run writes no crash dump
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE" || exit 2
source scripts/env.sh  # the checkout's toolchain first on PATH, never elan's default
SECS="${1:-600}"
[ $# -gt 0 ] && shift
lake build --wfail ideil-fuzz >/dev/null || { echo "fuzz-long: the build failed" >&2; exit 2; }
exec ./.lake/build/bin/ideil-fuzz --long "$SECS" --no-selftest "$@"
