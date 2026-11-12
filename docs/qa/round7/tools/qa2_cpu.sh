#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): CPU of an idle background instance. Runs a step script that prepares a state and then
# waits; after <settle> seconds samples the app's CPU time (ps cputime) and RSS, again <secs> seconds later,
# and prints the difference (ms of CPU per second of wall time, the percentage of one core).
#   qa2_cpu.sh <name> <script> <settle s> <secs> [app args…]     (BIN, ENV as for qa2_run.sh)
# Shell, not Lean: it samples another process from outside with ps.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
here="$(cd "$(dirname "$0")" && pwd)"
name="$1"; script="$2"; settle="$3"; secs="$4"; shift 4
TIMEOUT=$((settle + secs + 60)) bash "$here/qa2_run.sh" "$name" "$script" "$@" >/dev/null 2>&1 &
run=$!
d="${QA2:-/tmp/qa2}/runs/$name"
for _ in $(seq 1 50); do [ -s "$d/pid" ] && break; sleep 0.2; done
p="$(cat "$d/pid")"
# cpums <pid>: the process's CPU time (user + system) in ms
cpums() { ps -o cputime= -p "$1" | awk -F'[:.]' '{ if (NF == 4) print ($1 * 3600 + $2 * 60 + $3) * 1000 + $4 * 10; else print ($1 * 60 + $2) * 1000 + $3 * 10 }'; }
sleep "$settle"; c0="$(cpums "$p")"; r0="$(ps -o rss= -p "$p")"
sleep "$secs"; c1="$(cpums "$p")"; r1="$(ps -o rss= -p "$p")"
kill "$p" 2>/dev/null; wait "$run" 2>/dev/null
echo "$name: $((c1 - c0)) ms CPU in $secs s ($(awk -v c=$((c1 - c0)) -v s="$secs" 'BEGIN {printf "%.2f", c / (s * 10)}') % of a core); RSS $((r0 / 1024)) -> $((r1 / 1024)) MB"
