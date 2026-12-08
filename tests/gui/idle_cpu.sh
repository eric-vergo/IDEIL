#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The GUI sleeps when nothing changes. Opens ideil-gui on tests/fixtures/ok.lean,
# waits for the engine and the on-open check to settle, then measures the GUI process's own CPU
# time (`ps -o time=`, the worker excluded) over 10 s. PASS below IDLE_CPU_MAX percent (default 3).
# Then the same with a web tab in front: a two-step script (IDEIL_GUI_SCRIPT) opens Help ▸
# Documentation on a copy of tests/fixtures/web-site (IDEIL_DOCS) and ends, so the app idles on the
# page; PASS below the same bound and at most IDLE_CPU_WEB_SLACK ms (default 40) above the editor's
# run: an idle web tab costs no more than an idle editor. IDLE_CPU_WEB=off leaves it out;
# IDLE_CPU_DOCS=<site> shows another site (e.g. the built manual) instead of the fixture.
# Usage: bash tests/gui/idle_cpu.sh [settle-seconds]     (default 15)
# Exit status: 0 on PASS or SKIP (not macOS), 1 when the CPU use is too high (the measured bound, which
# scripts/timing-bound.txt lists), 3 when the app exited (a state, never retried as a bound), 2 when the
# binary is missing.
# Shell, not Lean: it measures another process from outside with ps and sleep.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "idle-cpu: SKIP (not macOS)"; exit 0; }
bin="$root/.lake/build/bin/ideil-gui"
[ -x "$bin" ] || { echo "idle-cpu: no $bin (lake build ideil-gui)"; exit 2; }
settle="${1:-15}"
max="${IDLE_CPU_MAX:-3}"
tmp="$(mktemp -d)"; cp tests/fixtures/ok.lean "$tmp/ok.lean"; cp -R tests/fixtures/web-site "$tmp/docs"
printf 'wait 1500\nmenu Help Documentation\n' >"$tmp/web.txt"
pid=""
trap '[ -n "$pid" ] && { kill $pid 2>/dev/null; sleep 0.5; kill -9 $pid 2>/dev/null; }; rm -rf "$tmp"; ideil_home_done' EXIT
# cpu: print the app process's accumulated CPU time in hundredths of a second (from `ps -o time=`).
cpu() { ps -o time= -p "$pid" | awk -F'[:.]' '{ n = NF; s = 0; for (i = 1; i < n; i++) s = s * 60 + $i; print s * 100 + $n }'; }
# measure WHAT ENV...: start the app with the extra settings, settle, measure 10 s, stop it; prints
# the result line, sets `used` (ms), and returns 1 when the app used too much, 3 when it exited.
measure() {
  local what="$1"; shift
  env IDEIL_CONFIG=off IDEIL_SESSION=off IDEIL_RECENT=off IDEIL_RECOVERY=off IDEIL_GIT=off "$@" \
    "$bin" "$tmp/ok.lean" >/dev/null 2>&1 &
  pid=$!; disown "$pid"
  sleep "$settle"
  kill -0 "$pid" 2>/dev/null || { echo "idle-cpu: FAIL (the app exited, $what)"; return 3; }
  local c0 c1 pct; c0=$(cpu); sleep 10; c1=$(cpu)
  pct=$(( (c1 - c0) / 10 ))   # hundredths of a second over 10 s = percent
  kill "$pid" 2>/dev/null; sleep 0.5; kill -9 "$pid" 2>/dev/null; pid=""
  used=$(( (c1 - c0) * 10 ))
  echo "idle-cpu: ideil-gui used ${used} ms of CPU in 10 s idle, $what (${pct} %)"
  [ "$pct" -lt "$max" ] || { echo "idle-cpu: FAIL ($what: want < $max %)"; return 1; }
}
used=0
measure "editor" IDEIL_DOCS=off || exit $?
if [ "${IDLE_CPU_WEB:-on}" != off ]; then
  ed=$used; slack="${IDLE_CPU_WEB_SLACK:-40}"
  measure "web tab in front" IDEIL_DOCS="${IDLE_CPU_DOCS:-$tmp/docs}" IDEIL_GUI_SCRIPT="$tmp/web.txt" || exit $?
  [ "$used" -le $(( ed + slack )) ] \
    || { echo "idle-cpu: FAIL (the web tab used $used ms, the editor $ed ms: more than $slack ms above)"; exit 1; }
fi
echo "idle-cpu: PASS"; exit 0
