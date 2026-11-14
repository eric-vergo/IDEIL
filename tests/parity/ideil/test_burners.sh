#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Test of the M10 burners of scripts/parity.sh (`--burners N SECS`): after SIGKILL of the runner none of its
# burners is left 5 s later, and burners whose time is up end by themselves (the runner then exits 0).
# Only the pids the runner printed are looked at or signalled.
#   bash tests/parity/ideil/test_burners.sh      exit 0 when both hold
# Shell, not Lean: it checks a shell tool from outside with processes it starts itself.
set -u
root="$(cd "$(dirname "$0")/../../.." && pwd)"
tmp="$(mktemp -d /tmp/ideil-test-burners.XXXXXX)"
fails=0
# alive <pids>: the pids of <pids> that still run as a burner (a reused pid running something else is not).
alive() { local p; for p in "$@"; do ps -o command= -p "$p" 2>/dev/null | grep -q 'burner' && echo "$p"; done; }
# started <log>: the burner pids the runner printed to <log> (waits up to 10 s for the line).
started() {
  local i
  for i in $(seq 1 100); do grep -q '^burners ' "$1" 2>/dev/null && break; sleep 0.1; done
  sed -n 's/^burners //p' "$1"
}
# 1. SIGKILL of the runner
bash "$root/scripts/parity.sh" --burners 4 120 >"$tmp/a.log" 2>&1 &
runner=$!
pids="$(started "$tmp/a.log")"
[ "$(alive $pids | wc -l | tr -d ' ')" = 4 ] || { echo "test_burners: FAIL (4 burners did not start: '$pids')"; fails=1; }
kill -9 "$runner"; wait "$runner" 2>/dev/null
left=""
for _ in $(seq 1 50); do left="$(alive $pids)"; [ -z "$left" ] && break; sleep 0.1; done
if [ -n "$left" ]; then echo "test_burners: FAIL (burners left after SIGKILL of the runner: $left)"; kill $left; fails=1
else echo "test_burners: SIGKILL of the runner left no burner"; fi
# 2. the burners' own time
t0=$(date +%s)
bash "$root/scripts/parity.sh" --burners 2 2 >"$tmp/b.log" 2>&1; code=$?
pids="$(sed -n 's/^burners //p' "$tmp/b.log")"
left="$(alive $pids)"
if [ "$code" != 0 ] || [ -n "$left" ] || [ $(( $(date +%s) - t0 )) -gt 20 ]; then
  echo "test_burners: FAIL (time up: exit $code, left '$left', $(( $(date +%s) - t0 )) s)"; [ -n "$left" ] && kill $left; fails=1
else echo "test_burners: burners whose time was up ended by themselves"; fi
rm -rf "$tmp"
[ "$fails" = 0 ] && echo "test_burners: PASS" || exit 1
