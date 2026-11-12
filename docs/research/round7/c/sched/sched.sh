#!/bin/bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Research probe (agent C, round 7): elaboration wall time of one Mathlib-importing file through
# the IDEiL engine, idle and next to CPU load at different QoS classes.
# Usage: sched.sh <engine binary> <project dir> <file> <reps> <load procs>
# Shell, not Lean: it starts the engine and load processes from outside under macOS's taskpolicy.
set -u
E=$1; P=$2; F=$3; N=$4; L=$5
cd "$P"
# burn: start $2 CPU-bound shell loops, each under the launcher prefix $1 ("" or "taskpolicy -b")
burn() {
  for _ in $(seq 1 "$2"); do $1 /bin/sh -c 'while :; do :; done' & done
}
# stopburn: end every load process this script started
stopburn() { pkill -P $$ -f 'while :; do :; done' 2>/dev/null; kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; }
# run: time $N engine runs on the file, labelled $1, the engine started under the launcher $2
run() {
  for i in $(seq 1 "$N"); do
    s=$(python3 -I -c 'import time;print(time.monotonic())')
    $2 "$E" --engine supervised --timeout 300000 --goals 15:4 "$F" > /dev/null 2>&1
    e=$(python3 -I -c 'import time;print(time.monotonic())')
    python3 -I -c "print('$1', $i, round($e-$s,2))"
  done
}
run idle ""
burn "" "$L"; sleep 2; run "load${L}-default" ""; stopburn; sleep 2
burn "taskpolicy -b" "$L"; sleep 2; run "load${L}-background" ""; stopburn; sleep 2
burn "" "$L"; sleep 2; run "load${L}-default,engine-utility" "taskpolicy -c utility"; stopburn
