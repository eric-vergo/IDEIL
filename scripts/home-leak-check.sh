#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Run a test executable with a throwaway HOME and fail if it wrote anything there
# (the stub run of IdeilGui.run once wrote ~/.config/ideil/recent).
#   scripts/home-leak-check.sh ./.lake/build/bin/ideil-gui-test
# Environment: ELAN_HOME is kept (default ~/.elan) so the toolchain still resolves.
# Exit status: 1 when anything was written under the temporary HOME, else the command's own status.
# Shell, not Lean: the point is to run another program under a different HOME from outside and look
# at the files it left behind (mktemp, find).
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
