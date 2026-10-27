#!/usr/bin/env bash
# F-2 (QA6-207): the GUI sleeps when nothing changes. Opens ideil-gui on tests/fixtures/ok.lean,
# waits for the engine and the on-open check to settle, then measures the GUI process's own CPU
# time (`ps -o time=`, the worker excluded) over 10 s. PASS below IDLE_CPU_MAX percent (default 3).
# Usage: bash tests/gui/idle_cpu.sh [settle-seconds]
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "idle-cpu: SKIP (not macOS)"; exit 0; }
bin="$root/.lake/build/bin/ideil-gui"
[ -x "$bin" ] || { echo "idle-cpu: no $bin (lake build ideil-gui)"; exit 2; }
settle="${1:-15}"
max="${IDLE_CPU_MAX:-3}"
tmp="$(mktemp -d)"; cp tests/fixtures/ok.lean "$tmp/ok.lean"
IDEIL_CONFIG=off IDEIL_SESSION=off IDEIL_RECENT=off IDEIL_RECOVERY=off IDEIL_GIT=off "$bin" "$tmp/ok.lean" >/dev/null 2>&1 &
pid=$!
trap 'kill $pid 2>/dev/null; sleep 0.5; kill -9 $pid 2>/dev/null; rm -rf "$tmp"' EXIT
sleep "$settle"
cpu() { ps -o time= -p "$pid" | awk -F'[:.]' '{ n = NF; s = 0; for (i = 1; i < n; i++) s = s * 60 + $i; print s * 100 + $n }'; }
kill -0 $pid 2>/dev/null || { echo "idle-cpu: FAIL (the app exited)"; exit 1; }
c0=$(cpu); sleep 10; c1=$(cpu)
pct=$(( (c1 - c0) / 10 ))   # hundredths of a second over 10 s = percent
echo "idle-cpu: ideil-gui used $((c1 - c0))0 ms of CPU in 10 s idle (${pct} %)"
if [ "$pct" -lt "$max" ]; then echo "idle-cpu: PASS"; exit 0; fi
echo "idle-cpu: FAIL (want < $max %)"; exit 1
