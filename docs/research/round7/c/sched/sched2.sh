#!/bin/bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Research probe (agent C, round 7), second series: the engine alone on E-cores (background QoS,
# idle machine), 48 default-QoS burners (2x the cores), and the worker's thread count while it
# elaborates. Usage: sched2.sh <engine> <project> <file> <reps>
# Shell, not Lean: it starts the engine and load processes from outside under macOS's taskpolicy.
set -u
E=$1; P=$2; F=$3; N=$4
cd "$P"
# t: the monotonic clock in seconds
t() { python3 -I -c 'import time;print(time.monotonic())'; }
# run: time $N engine runs, labelled $1, the engine started under the launcher $2
run() { for i in $(seq 1 "$N"); do s=$(t); $2 "$E" --engine supervised --timeout 300000 --goals 15:4 "$F" >/dev/null 2>&1; e=$(t); python3 -I -c "print('$1', $i, round($e-$s,2))"; done; }
# burn: start $2 CPU-bound shell loops under the launcher prefix $1
burn() { for _ in $(seq 1 "$2"); do $1 /bin/sh -c 'while :; do :; done' & done; }
# stopburn: end every load process this script started
stopburn() { kill $(jobs -p) 2>/dev/null; wait 2>/dev/null; }
run "idle,engine-background" "taskpolicy -b"
burn "" 48; sleep 2; run "load48-default" ""; stopburn; sleep 2
# threads of the worker mid-elaboration
"$E" --engine supervised --timeout 300000 --goals 15:4 "$F" >/dev/null 2>&1 &
for k in 1 2 3 4 5 6; do sleep 0.5
  for p in $(ps -axo pid=,command= | awk '/ideil-engine --serve/ && !/awk/ {print $1}'); do
    echo "t=${k} worker $p threads $(ps -M -p $p | tail -n +2 | wc -l | tr -d ' ') cpu $(ps -o pcpu= -p $p)"; done; done
wait
