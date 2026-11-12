#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): memory over a long scripted session. Runs <script> through qa2_run.sh and samples the
# app's RSS (and its child processes': the engine worker, the blueprint session) every 5 s into
# $QA2/runs/<name>/rss.txt as `<ms since start> <app MB> <children…>`.
#   qa2_mem.sh <name> <script> [app args…]      (BIN, ENV, TIMEOUT as for qa2_run.sh)
# Shell, not Lean: it samples other processes from outside with ps.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
here="$(cd "$(dirname "$0")" && pwd)"
name="$1"; script="$2"; shift 2
d="${QA2:-/tmp/qa2}/runs/$name"
bash "$here/qa2_run.sh" "$name" "$script" "$@" &
run=$!
for _ in $(seq 1 50); do [ -s "$d/pid" ] && break; sleep 0.2; done
p="$(cat "$d/pid")"; t0=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
while kill -0 "$p" 2>/dev/null; do
  now=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
  kids="$(ps -axo ppid=,rss=,comm= | awk -v p="$p" '$1 == p { n = split($3, a, "/"); printf "%s:%dMB ", a[n], $2 / 1024 }')"
  echo "$((now - t0)) $(( $(ps -o rss= -p "$p" 2>/dev/null || echo 0) / 1024 )) $kids" >>"$d/rss.txt"
  sleep 5
done
wait "$run"
