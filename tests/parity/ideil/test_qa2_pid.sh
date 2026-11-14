#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Test of docs/qa/round7/tools/qa2_cpu.sh: two runs under the same run name, each launching a stand-in app (a shell
# script in a scratch folder that sleeps); each run must sample and stop its own launch, never the process named by a pid
# file an earlier run left. Then two launches whose pid stops running the measured executable (it becomes /bin/sleep: a
# stand-in for a pid reused by another process), at once and during the sample: qa2_cpu.sh must signal neither.
# Prints PASS or FAIL; exit 0 or 1.
# Usage: bash tests/parity/ideil/test_qa2_pid.sh
# Shell, not Lean: it checks a shell tool from outside, with processes it starts and stops itself.
set -u
root="$(cd "$(dirname "$0")/../../.." && pwd)"
w="$(mktemp -d /tmp/fe2-qa2pid.XXXXXX)"
# the stand-in app: a shell that sleeps (its sleep ends with it)
printf '#!/bin/sh\ntrap '"'"'kill $c; exit 0'"'"' TERM\nsleep "$1" & c=$!\nwait $c\n' > "$w/fakeapp"; chmod +x "$w/fakeapp"
# mine: the pids of live processes running this test's stand-in (its own scratch path), one per line
mine() { ps -A -o pid=,command= | awk -v c="$w/fakeapp" '$3 == c { print $1 }'; }
trap 'for p in $(mine); do kill "$p" 2>/dev/null; done; rm -rf "$w"' EXIT
: > "$w/script.txt"
fail=0
for k in 1 2; do
  : > "$w/seen.$k"
  # a watcher: every launch of the stand-in while this run lasts
  ( for _ in $(seq 1 300); do mine >> "$w/seen.$k"; [ -e "$w/done.$k" ] && break; sleep 0.1; done ) &
  watcher=$!
  out="$(QA2="$w/qa2" BIN="$w/fakeapp" bash "$root/docs/qa/round7/tools/qa2_cpu.sh" same "$w/script.txt" 1 1 40 2>&1)"
  touch "$w/done.$k"; wait "$watcher"
  echo "run $k: $out"
  new="$(sort -u "$w/seen.$k" | grep -vxF -f <(sort -u "$w/seen.$((k - 1))" 2>/dev/null || true) | head -1)"
  [ -n "$new" ] || { echo "FAIL: run $k launched nothing seen"; fail=1; continue; }
  case "$out" in *"pid $new"*) ;; *) echo "FAIL: run $k did not sample its own launch (pid $new)"; fail=1 ;; esac
  sleep 0.3
  [ -z "$(mine)" ] || { echo "FAIL: run $k left a launch running ($(mine | tr '\n' ' '))"; fail=1; }
done
# a pid that runs something else, at the first check (`now`) and only at the last one (`late`): never signalled (the
# other program, a shell, notes a SIGTERM in hit.<k>)
for k in now late; do
  pre=""; [ "$k" = late ] && pre='/bin/sleep 1.5
'
  printf '#!/bin/sh\n%sexec /bin/sh -c '"'"'trap "touch %s/hit.%s; exit 0" TERM; /bin/sleep 5 & wait'"'"'\n' "$pre" "$w" "$k" \
    > "$w/swap$k"
  chmod +x "$w/swap$k"
  out="$(QA2="$w/qa2" BIN="$w/swap$k" bash "$root/docs/qa/round7/tools/qa2_cpu.sh" "swap$k" "$w/script.txt" 1 1 2>&1)"
  echo "swap $k: $out"
  if [ -e "$w/hit.$k" ]; then echo "FAIL: swap $k: a pid that no longer ran the measured executable was signalled"; fail=1
  else echo "swap $k: the pid that ran something else was left alone"; fi
done
[ "$fail" = 0 ] && echo "test_qa2_pid: PASS" || echo "test_qa2_pid: FAIL"
exit "$fail"
