#!/usr/bin/env bash
# F (QA6-506): run a test executable with a throwaway HOME and fail if it wrote anything there
# (the stub run of IdeilGui.run once wrote ~/.config/ideil/recent).
#   scripts/home-leak-check.sh ./.lake/build/bin/ideil-gui-test
set -u
h="$(mktemp -d)"
export ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"
HOME="$h" "$@" >/dev/null 2>&1
rc=$?
left="$(find "$h" -mindepth 1)"
rm -rf "$h"
if [ -n "$left" ]; then
  echo "written under HOME by $*:"; echo "$left"; exit 1
fi
echo "nothing written under HOME by $* (exit $rc)"
exit $rc
