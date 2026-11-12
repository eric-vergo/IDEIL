#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The feel baseline: hidden background instances (IDEIL_GUI_BACKGROUND=1 through scripts/gui-drive.sh; no
# GUI lock, no real input) of ideil-gui with the frame trace on (IDEIL_GUI_TRACE=1, format in
# docs/status/WP7-FE1.md), at 1 pixel per point with the pixel chrome, one scenario per run:
#   type     40 scripted characters 60 ms apart at the end of tests/fixtures/big5k.lean
#   wheel    40 scripted wheel steps 30 ms apart, then 5 steps in one frame down and up (big5k)
#   taps     12 taps posted into the app's own queue (IDEIL_GUI_INJECT, c/ideil_gui_inject.m) 600 ms apart
#            on text rows while the loop idles: the GLFW input path, input to swap with the idle wake
#   resize-c5, resize-c200, resize-info
#            the window at 1500 x 900 points shrunk by its right edge towards 600 (AppKit stops at the 640
#            minimum) in 90 steps 8 ms apart (`anim`, inside the event dispatch like AppKit's own resize);
#            the caret at column 5, at column 200 of 260-column lines, and at column 5 with the infoview open
# Each run leaves <out>/<name>.trace (the trace lines of its stderr) and <out>/<name>.json
# (python3 -I scripts/trace-stats.py --json). The machine-wide timing lock /tmp/ideil-timing.lock is held for
# the runs (one agent's timing run at a time). Usage:
#   bash docs/qa/round8/feel-baseline/run.sh [out-dir] [scenario...]   (out-dir default: this folder)
#   FEEL_BIN=<ideil-gui>: measure that build (default .lake/build/bin/ideil-gui, built first).
# Shell, not Lean: it launches the built app as a black box through gui-drive.sh and posts lines into its
# inject file from outside.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
out="${1:-$here}"; shift 2>/dev/null
mkdir -p "$out"
want="${*:-type wheel taps resize-c5 resize-c200 resize-info}"
scratch="$(mktemp -d /tmp/ideil-feel.XXXXXX)"
lock=/tmp/ideil-timing.lock
# take_lock: the timing lock, waited for every 10 s (a holder older than 30 minutes whose process is gone is
# stale and removed); released on exit.
take_lock() {
  until mkdir "$lock" 2>/dev/null; do
    local p; p="$(awk '{print $2}' "$lock/owner" 2>/dev/null)"
    if [ -n "$(find "$lock" -maxdepth 0 -mmin +30 2>/dev/null)" ] && { [ -z "$p" ] || ! kill -0 "$p" 2>/dev/null; }; then
      echo "feel-baseline: removing a stale timing lock ($(cat "$lock/owner" 2>/dev/null))"; rm -rf "$lock"; continue
    fi
    echo "feel-baseline: waiting for the timing lock ($(cat "$lock/owner" 2>/dev/null))"; sleep 10
  done
  held=1; echo "FE1 $$ feel-baseline $(date +%s)" > "$lock/owner"
}
held=0
trap '[ "$held" = 1 ] && rm -rf "$lock"; rm -rf "$scratch"' EXIT
bin="${FEEL_BIN:-$root/.lake/build/bin/ideil-gui}"
[ -n "${FEEL_BIN:-}" ] || (cd "$root" && lake build ideil-gui >/dev/null) || { echo "feel-baseline: build failed"; exit 1; }
# the 260-column fixture
for i in $(seq 1 400); do printf -- '-- line %03d %s\n' "$i" "$(printf 'abcdefghij%.0s' $(seq 1 25))"; done > "$scratch/wide.lean"
env_base="IDEIL_GUI_TRACE=1 IDEIL_CHROME=on IDEIL_GUI_SCALE=1"

# drive <name> <script> <file> [inject-lines-producer]: one background run; its trace and figures to $out.
drive() {
  local name="$1" script="$2" file="$3" producer="${4:-}" work="$scratch/$1"
  mkdir -p "$work"; : > "$work/inject.txt"
  [ -n "$producer" ] && { "$producer" "$work/inject.txt" & }
  (cd "$root" && GUI_DRIVE_BIN="$bin" GUI_DRIVE_TIMEOUT="${TIMEOUT:-40}" GUI_DRIVE_WORK="$work" \
    GUI_DRIVE_ENV="$env_base IDEIL_GUI_INJECT=$work/inject.txt" bash scripts/gui-drive.sh "$script" "$file" \
    >"$work/drive.out" 2>&1)
  wait
  grep -E '^(ft|ftc|fwh|ft-clock) ' "$work/gui.log" > "$out/$name.trace"
  python3 -I "$root/scripts/trace-stats.py" --json "$out/$name.trace" > "$out/$name.json"
  echo "feel-baseline: $name: $(tail -1 "$work/drive.out"), $(grep -c '^ft ' "$out/$name.trace") frames"
}
# The scripts.
{ echo "wait 1500"; echo "key C-End"; echo "wait 300"
  for i in $(seq 1 40); do echo "type x"; echo "wait 60"; done; echo "wait 300"; echo "quit"; } > "$scratch/type.txt"
{ echo "wait 1500"
  for i in $(seq 1 40); do echo "mouse wheel 60 15 1"; echo "wait 30"; done
  echo "wait 500"; echo "mouse wheel 60 15 5"; echo "wait 500"; echo "mouse wheel 60 15 -5"; echo "wait 500"
  echo "quit"; } > "$scratch/wheel.txt"
printf 'wait 1000\nkey C-Home\n' > "$scratch/idle.txt"  # then the loop idles: no frames wanted by the script
# taps_lines <file>: 12 taps on text rows, 600 ms apart, after the app settled.
taps_lines() { sleep 3; for y in 150 170 190 210 230 250 270 290 310 330 350 370; do echo "tap 420 $y 8 1" >> "$1"; sleep 0.6; done; }
# shrink_lines <file>: the right edge from 1500 towards 600 points in 90 steps 8 ms apart.
shrink_lines() { sleep 4; echo "anim -900 0 90 8" >> "$1"; }
resize_script() {  # resize_script <col> <infoview 0|1>: the window, the caret, then idle
  echo "wait 1000"; echo "resize 1500 900 pt"; echo "wait 500"; echo "key C-Home"
  if [ "$1" -gt 100 ]; then echo "key End"; for i in $(seq 1 60); do echo "key Left"; done
  else for i in $(seq 1 "$1"); do echo "key Right"; done; fi
  [ "$2" = 1 ] && echo "menu View Toggle Infoview"
  echo "wait 300"
}
resize_script 5 0 > "$scratch/r5.txt"; resize_script 200 0 > "$scratch/r200.txt"; resize_script 5 1 > "$scratch/ri.txt"

take_lock
uptime | sed 's/^/feel-baseline: load: /'
for s in $want; do
  case "$s" in
    type) drive type "$scratch/type.txt" "$root/tests/fixtures/big5k.lean" ;;
    wheel) drive wheel "$scratch/wheel.txt" "$root/tests/fixtures/big5k.lean" ;;
    taps) TIMEOUT=14 drive taps "$scratch/idle.txt" "$root/tests/fixtures/big5k.lean" taps_lines ;;
    resize-c5) TIMEOUT=9 drive resize-c5 "$scratch/r5.txt" "$scratch/wide.lean" shrink_lines ;;
    resize-c200) TIMEOUT=9 drive resize-c200 "$scratch/r200.txt" "$scratch/wide.lean" shrink_lines ;;
    resize-info) TIMEOUT=9 drive resize-info "$scratch/ri.txt" "$scratch/wide.lean" shrink_lines ;;
    *) echo "feel-baseline: unknown scenario $s"; exit 2 ;;
  esac
done
uptime | sed 's/^/feel-baseline: load: /'
