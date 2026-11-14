#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): CPU of an idle background instance. Runs a step script that prepares a state and then
# waits; after <settle> seconds samples the app's CPU time (ps cputime) and RSS, again <secs> seconds later,
# and prints the difference (ms of CPU per second of wall time, the percentage of one core) and the pid sampled:
# the launch's own (its token beside the pid file), checked to be alive and the measured executable. A process is
# signalled only after that check, made again just before the signal: a pid whose launch ended and that now runs
# something else (a reused pid) is never signalled.
#   qa2_cpu.sh <name> <script> <settle s> <secs> [app args…]     (BIN, ENV as for qa2_run.sh)
# Shell, not Lean: it samples another process from outside with ps.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
here="$(cd "$(dirname "$0")" && pwd)"
name="$1"; script="$2"; settle="$3"; secs="$4"; shift 4
d="${QA2:-/tmp/qa2}/runs/$name"
# this launch's token: qa2_run.sh writes it beside the pid file, so a pid file left by an earlier run of the same
# name is never read as this launch's
token="$$-$RANDOM-$(date +%s)"
rm -f "$d/pid" "$d/launch"
QA2_LAUNCH="$token" TIMEOUT=$((settle + secs + 60)) bash "$here/qa2_run.sh" "$name" "$script" "$@" >/dev/null 2>&1 &
run=$!
p=""
for _ in $(seq 1 100); do
  [ "$(cat "$d/launch" 2>/dev/null)" = "$token" ] && [ -s "$d/pid" ] && { p="$(cat "$d/pid")"; break; }
  sleep 0.2
done
bin="${BIN:-$(cd "$here/../../../.." && pwd)/dist/IDEiL.app/Contents/MacOS/IDEiL}"
# ours <pid>: whether <pid> is a live process running the measured executable
ours() { case "$(ps -o command= -p "${1:-0}" 2>/dev/null)" in *"$bin"*) return 0 ;; esac; return 1; }
if [ -z "$p" ] || ! ours "$p"; then
  # nothing of ours to stop: the launch ended (qa2_run.sh then ends too) or never started (its timeout ends it)
  echo "$name: no live launch of $(basename "$bin") (pid '${p}')"; wait "$run" 2>/dev/null; exit 1
fi
# cpums <pid>: the process's CPU time (user + system) in ms
cpums() { ps -o cputime= -p "$1" | awk -F'[:.]' '{ if (NF == 4) print ($1 * 3600 + $2 * 60 + $3) * 1000 + $4 * 10; else print ($1 * 60 + $2) * 1000 + $3 * 10 }'; }
sleep "$settle"; c0="$(cpums "$p")"; r0="$(ps -o rss= -p "$p")"
sleep "$secs"; c1="$(cpums "$p")"; r1="$(ps -o rss= -p "$p")"
if ! ours "$p"; then
  echo "$name: the launch of $(basename "$bin") ended during the sample (pid $p)"; wait "$run" 2>/dev/null; exit 1
fi
kill "$p" 2>/dev/null; wait "$run" 2>/dev/null
echo "$name: $((c1 - c0)) ms CPU in $secs s ($(awk -v c=$((c1 - c0)) -v s="$secs" 'BEGIN {printf "%.2f", c / (s * 10)}') % of a core); RSS $((r0 / 1024)) -> $((r1 / 1024)) MB; pid $p"
