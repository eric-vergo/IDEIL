#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Research probe (round 7, S1 scale test): one hidden background GUI run of this worktree's ideil-gui under a
# step script (docs/qa/round7/tools/qa2_run.sh: isolation, stderr stamped in ms since launch, IDEIL_GUI_TRACE on),
# with the app's process tree sampled by psmon.sh every second into <run dir>/ps.txt.
#   gui.sh <name> <script> [app args…]      (ENV, TIMEOUT as for qa2_run.sh; QA2 default /tmp/pnt7-qa)
# Shell, not Lean: it starts the built app from outside and samples it with ps.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
name="$1"; script="$2"; shift 2
export QA2="${QA2:-/tmp/pnt7-qa}"
export BIN="${BIN:-$root/.lake/build/bin/ideil-gui}"
export ENV="IDEIL_GUI_TRACE=1 ${ENV:-}"
d="$QA2/runs/$name"
bash "$root/docs/qa/round7/tools/qa2_run.sh" "$name" "$script" "$@" &
run=$!
for _ in $(seq 1 100); do [ -s "$d/pid" ] && break; sleep 0.1; done
[ -s "$d/pid" ] && bash "$here/psmon.sh" "$(cat "$d/pid")" "$d/ps.txt" 1000 &
wait "$run"; code=$?
wait
exit "$code"
