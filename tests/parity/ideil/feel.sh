#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The feel baseline: hidden background instances (IDEIL_GUI_BACKGROUND=1 through scripts/gui-drive.sh; no
# GUI lock, no real input) of ideil-gui with the frame trace on (IDEIL_GUI_TRACE=1, format in
# IdeilGui/FrameTrace.lean), at 1 pixel per point with the pixel chrome, one scenario per run:
#   type     40 scripted characters 60 ms apart at the end of tests/fixtures/big5k.lean
#   wheel    40 scripted wheel steps 30 ms apart, then 5 steps in one frame down and up (big5k)
#   taps     12 taps posted into the app's own queue (IDEIL_GUI_INJECT, c/ideil_gui_inject.m) 600 ms apart
#            on text rows while the loop idles: the window's input path, input to swap with the idle wake
#   resize-c5, resize-c200, resize-info
#            the window at 1500 x 900 points shrunk by its right edge towards 600 (AppKit stops at the 640
#            minimum) in 90 steps 8 ms apart (`anim`, inside the event dispatch like AppKit's own resize);
#            the caret at column 5, at column 200 of 260-column lines, and at column 5 with the infoview open
#   resize-grow-c200   the caret at column 200, the window at 900 x 900 grown by its right edge to 1500
#   resize-bottom      the caret on the last visible row, the window at 1500 x 900 shrunk by its bottom edge
#            to 500 and grown back (the vertical scroll and the caret's row)
#   resize-split       two editor groups, the caret at column 200 in both, shrunk by the right edge
#   wheel-notch, wheel-burst, wheel-precise, wheel-trackpad   scroll events through the window's own input
#            (`wheel` lines of the inject file, c/ideil_gui_wheelinj.c, the pointer over the editor's text
#            of big5k): 40 notches 30 ms apart; four bursts of 5 notches in one frame 500 ms apart; 100
#            precise 1-point deltas 8 ms apart (0.1 step each); a trackpad swipe with its momentum
#            tail (72 precise deltas, 8 ms apart, 180.7 points in all)
#   wheel-trackpad-60   the same swipe replayed at 60 Hz (16.667 ms apart): the same distance (M2)
#   wheel-stream   240 notches at the display's rate (8.333 ms apart: 120 Hz) through the window's input: the frames
#            per second while the view moves (M2)
#   pane-tree, pane-pick, pane-problems, pane-search, pane-infoview, pane-markdown   the wheel-stream (240
#            notches at 120 Hz) over a pane or list that scrolls by points, the window at 1500 x 900 points: the
#            Explorer on a folder of 1500 files, Go to File over them, Problems with 700 errors, the Search list
#            of Find in Files `def` over them, the infoview on a 6000-element `#eval`, a Markdown preview of 900
#            list items (the trace's `lp`: the pane's position; the preview is the editor tile's `sp`)
#   pane-tree-trackpad, pane-tree-trackpad-60   the trackpad swipe over the Explorer at 120 and 60 Hz
#   pane-completion, pane-build, pane-library (and each with -trackpad, -trackpad-60)   the last surfaces that
#            scroll by points: 4 notches 150 ms apart, and the trackpad swipe at 120 and 60 Hz, over the completion
#            list of `#check Nat.s` (the point read from the script's `probe cursorpt`), the build output of a
#            failing `lake build` of a scratch project, 100 errors (scrolled up: it follows its tail), the Library
#            page of a catalogue of 60 items
#   pane-outline, pane-keyref, pane-scratch, pane-hover (and each with -trackpad, -trackpad-60)   the surfaces that
#            scroll by points since the outline, key reference and scratchpad moved off rows, and the hover: 4 notches
#            150 ms apart and the trackpad swipe at 120 and 60 Hz over the OUTLINE section of a file of 300 declarations,
#            the key reference (Help > Key Reference), the scratchpad after an `#eval` that prints 200 lines (scrolled
#            up: it shows its newest rows), the hover of a declaration with a 60-paragraph docstring (Lean > Show Hover;
#            the point read from the script's `probe target hover`)
#   wheel-smooth, wheel-smooth-off   10 notches 400 ms apart over the editor of big5k with the smoothScrolling
#            setting on (a scratch config file through IDEIL_CONFIG) and off: the frames each notch eases over
#   idle-smooth   as idle, on big5k with the setting on, after 5 eased notches: nothing keeps the app awake after
#   taps-long        40 taps 400 ms apart (as taps; enough woken samples for an input-to-swap p95, M3)
#   idle-step, idle-wait, idle-none   as idle, on a script that is still running: inside an `idle` step (no
#            frames asked for), inside a plain `wait` (a frame every refresh), and with no steps at all (M9)
#   drag     a pointer stream through the window's input: a press on the text of big5k, 100 drags 8 ms apart (125 a
#            second, a 120 Hz mouse's rate) selecting down and right, a release: frames while the view moves
#            with input, and input to swap under a stream
#   idle, idle-web   the idle loop's CPU: ok.lean opened, the engine settles, then the GUI process's own CPU
#            time (ps, the worker excluded) over 10 s while nothing happens, in <out>/<name>.cpu (ms and
#            percent of a core), with the frames drawn meanwhile in the trace; idle-web the same with
#            Help > Documentation open on a copy of tests/fixtures/web-site (the app idles on the page)
#   IDLE_SETTLE=<s>, IDLE_SECS=<s>: the idle runs' quiet time before the CPU sample (default 12) and its length (10).
#   FEEL_SETTLE=<s>: seconds from launch to the first resize step (default 4; more on a loaded machine,
#            so the script has placed the caret first); the resize runs' timeouts grow with it.
#   FEEL_REFRESH=<hz>: pace the frames at that rate instead of the display's (IDEIL_GUI_REFRESH; a 60 Hz
#            display on this 120 Hz Mac). FEEL_ENV="K=V ...": more settings for the app.
#   FEEL_PKG=<id>: the name written into the timing lock's owner file (default feel).
# Each run leaves <out>/<name>.trace (the trace lines of its stderr) and <out>/<name>.json
# (python3 -I scripts/trace-stats.py --json). The machine-wide timing lock /tmp/ideil-timing.lock is held for
# the runs (one timing run at a time). Usage:
#   bash tests/parity/ideil/feel.sh <out-dir> [scenario...]
#   FEEL_BIN=<ideil-gui>: measure that build (default .lake/build/bin/ideil-gui, built first).
# Shell, not Lean: it launches the built app as a black box through gui-drive.sh and posts lines into its
# inject file from outside.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
[ $# -ge 1 ] || { echo "usage: feel.sh <out-dir> [scenario...]" >&2; exit 2; }
out="$1"; shift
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
  held=1; echo "${FEEL_PKG:-feel} $$ feel-baseline $(date +%s)" > "$lock/owner"
}
held=0
trap '[ "$held" = 1 ] && rm -rf "$lock"; rm -rf "$scratch"' EXIT
bin="${FEEL_BIN:-$root/.lake/build/bin/ideil-gui}"
# shellcheck source=/dev/null
source "$root/scripts/env.sh"  # the checkout's toolchain first on PATH, never elan's default
[ -n "${FEEL_BIN:-}" ] || (cd "$root" && lake build ideil-gui >/dev/null) || { echo "feel-baseline: build failed"; exit 1; }
# the 260-column fixture
for i in $(seq 1 400); do printf -- '-- line %03d %s\n' "$i" "$(printf 'abcdefghij%.0s' $(seq 1 25))"; done > "$scratch/wide.lean"
env_base="IDEIL_GUI_TRACE=1 IDEIL_CHROME=on IDEIL_GUI_SCALE=1${FEEL_REFRESH:+ IDEIL_GUI_REFRESH=$FEEL_REFRESH}"

# drive <name> <script> <file> [inject-lines-producer]: one background run; its trace and figures to $out
# (DRIVE_CWD: the app's working folder, where its builds run).
drive() {
  local name="$1" script="$2" file="$3" producer="${4:-}" work="$scratch/$1"
  mkdir -p "$work"; : > "$work/inject.txt"
  [ -n "$producer" ] && { "$producer" "$work/inject.txt" & }
  (cd "$root" && GUI_DRIVE_CWD="${DRIVE_CWD:-}" GUI_DRIVE_BIN="$bin" GUI_DRIVE_TIMEOUT="$(( ${TIMEOUT:-40} + ${FEEL_SETTLE:-4} - 4 ))" GUI_DRIVE_WORK="$work" \
    GUI_DRIVE_ENV="$env_base ${FEEL_ENV:-} ${RUN_ENV:-} IDEIL_GUI_INJECT=$work/inject.txt" bash scripts/gui-drive.sh "$script" "$file" \
    >"$work/drive.out" 2>&1)
  wait
  grep -E '^(ft|ftc|ftk|ftp|fwh|fi|ft-clock|ft-pace) ' "$work.run/gui.log" > "$out/$name.trace"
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
printf 'wait 300\n' > "$scratch/still.txt"  # the wheel runs: the caret stays at the file's start, then idle
# taps_lines <file>: 12 taps on text rows, 600 ms apart, after the app settled.
taps_lines() { sleep 3; for y in 150 170 190 210 230 250 270 290 310 330 350 370; do echo "tap 420 $y 8 1" >> "$1"; sleep 0.6; done; }
# shrink_lines <file>: the right edge from 1500 towards 600 points in 90 steps 8 ms apart.
shrink_lines() { sleep "${FEEL_SETTLE:-4}"; echo "anim -900 0 90 8" >> "$1"; }
# grow_lines <file>: the right edge from 900 to 1500 points in 60 steps 8 ms apart.
grow_lines() { sleep "${FEEL_SETTLE:-4}"; echo "anim 600 0 60 8" >> "$1"; }
# bottom_lines <file>: the bottom edge from 900 to 500 points and back, 40 steps each way, 8 ms apart.
bottom_lines() { sleep "${FEEL_SETTLE:-4}"; echo "anim 0 -400 40 8" >> "$1"; sleep 1; echo "anim 0 400 40 8" >> "$1"; }
# drag_lines <file>: a press on the text, 100 drags 8 ms apart, a release.
drag_lines() { sleep "${FEEL_SETTLE:-4}"; echo "drag 420 150 400 300 100 8" >> "$1"; }
# cpu_lines <file>: after the settle, the app's own CPU time over 10 s (ps -o time=, in 10 ms) to <file>.cpu.
cpu_lines() {
  sleep "${IDLE_SETTLE:-12}"; local d p; d="$(dirname "$1")"
  p="$(pgrep -f "$d/${IDLE_FILE:-ok.lean}" | while read -r q; do [ "$(ps -o comm= -p "$q" | xargs basename)" = "$(basename "$bin")" ] && echo "$q"; done | head -1)"
  [ -n "$p" ] || { echo "no app" > "$1.cpu"; return; }
  local c0 c1 w="${IDLE_SECS:-10}"; c0="$(ps -o time= -p "$p")"; sleep "$w"; c1="$(ps -o time= -p "$p")"
  python3 -I -c '
import sys
cs = lambda t: sum(float(x) * 60 ** i for i, x in enumerate(reversed(t.strip().split(":"))))
ms = round((cs(sys.argv[2]) - cs(sys.argv[1])) * 1000)
print("cpu_ms_in_%ss=%d percent=%.2f pid=%s" % (sys.argv[4], ms, ms / 10 / float(sys.argv[4]), sys.argv[3]))' "$c0" "$c1" "$p" "$w" > "$1.cpu"
}
# The wheel scenarios' inject lines (dy > 0 is up; `l` lines, `p` precise points; ms 0: one frame).
# notch_lines <file>: 40 single notches down, 30 ms apart.
notch_lines() { sleep "${FEEL_SETTLE:-4}"; for i in $(seq 1 40); do echo "wheel 500 300 l 0 0,-1" >> "$1"; sleep 0.03; done; }
# burst_lines <file>: four bursts of five notches, each burst in one frame, 500 ms apart.
burst_lines() { sleep "${FEEL_SETTLE:-4}"; for i in 1 2 3 4; do echo "wheel 500 300 l 0 0,-1 0,-1 0,-1 0,-1 0,-1" >> "$1"; sleep 0.5; done; }
# precise_lines <file>: 100 precise 1-point deltas, 8 ms apart.
precise_lines() { sleep "${FEEL_SETTLE:-4}"; echo "wheel 500 300 p 8 $(for i in $(seq 1 100); do printf '0,-1 '; done)" >> "$1"; }
# trackpad_lines <file>: a trackpad swipe and its momentum tail, precise points 8 ms apart.
# stream_lines <file>: 240 notches down, FEEL_STREAM_MS apart (default 8.333: 120 Hz).
stream_lines() { sleep "${FEEL_SETTLE:-4}"; echo "wheel 500 300 l ${FEEL_STREAM_MS:-8.333} $(for i in $(seq 1 240); do printf '0,-1 '; done)" >> "$1"; }
# stream_at <x> <y> <file>: 240 notches down at 120 Hz over window point (x, y), after PANE_SETTLE seconds.
stream_at() { sleep "${PANE_SETTLE:-6}"; echo "wheel $1 $2 l 8.333 $(for i in $(seq 1 240); do printf '0,-1 '; done)" >> "$3"; }
# pane_tree_lines <file>: the stream over the Explorer's rows.
pane_tree_lines() { stream_at 150 400 "$1"; }
# pane_pick_lines <file>: the stream over the quick pick's rows.
pane_pick_lines() { stream_at 750 200 "$1"; }
# pane_panel_lines <file>: the stream over the panel's list.
pane_panel_lines() { stream_at 700 780 "$1"; }
# pane_info_lines <file>: the stream over the infoview's body.
pane_info_lines() { stream_at 1350 400 "$1"; }
# pane_md_lines <file>: the stream over a Markdown preview's rows.
pane_md_lines() { stream_at 700 400 "$1"; }
# notches_at <x> <y> <dy> <file>: 4 notches (dy: -1 down, 1 up) 150 ms apart over (x, y), after PANE_SETTLE s.
notches_at() { sleep "${PANE_SETTLE:-6}"; for i in 1 2 3 4; do echo "wheel $1 $2 l 0 0,$3" >> "$4"; sleep 0.15; done; }
# cursor_at <file>: CX, CY: a point in the completion list, under the caret the script's `probe cursorpt` printed
# into the run's log (waited for up to 40 s; the editor's middle when it never came).
cursor_at() {
  local log l i; log="$(dirname "$1").run/gui.log"
  for i in $(seq 1 400); do l="$(grep -a -m1 "^probe cursorpt" "$log" 2>/dev/null)"; [ -n "$l" ] && break; sleep 0.1; done
  set -- ${l#probe cursorpt}; CX=$(( ${1:-440} + 60 )); CY=$(( ${2:-240} + 60 ))
}
# pane_completion_lines <file>: the notches over the completion list.
pane_completion_lines() { cursor_at "$1"; PANE_SETTLE=1 notches_at "$CX" "$CY" -1 "$1"; }
# pane_completion_tp_lines <file>, pane_completion_tp60_lines <file>: the swipe over the list at 120 and 60 Hz.
pane_completion_tp_lines() { cursor_at "$1"; PANE_SETTLE=1 PANE_AT="$CX $CY" trackpad_at 8 "$1"; }
pane_completion_tp60_lines() { cursor_at "$1"; PANE_SETTLE=1 PANE_AT="$CX $CY" trackpad_at 16.667 "$1"; }
# pane_build_lines <file> and the swipes: up over the build output (it follows its tail).
pane_build_lines() { notches_at 700 780 1 "$1"; }
pane_build_tp_lines() { PANE_UP=1 PANE_AT="700 780" trackpad_at 8 "$1"; }
pane_build_tp60_lines() { PANE_UP=1 PANE_AT="700 780" trackpad_at 16.667 "$1"; }
# target_at <file> <name>: TX, TY: the centre of the named target the script's `probe target <name>` printed into the
# run's log (waited for up to 90 s; the editor's middle when it never came).
target_at() {
  local log l i; log="$(dirname "$1").run/gui.log"
  for i in $(seq 1 900); do l="$(grep -a -m1 "^probe target $2" "$log" 2>/dev/null)"; [ -n "$l" ] && break; sleep 0.1; done
  set -- ${l#probe target $2}; TX=$(( ${1:-500} + ${3:-0} / 2 )); TY=$(( ${2:-300} + ${4:-0} / 2 ))
}
# ready_at <file>: waits (up to 90 s) for the `probe mode` line the script prints once its surface is ready.
ready_at() {
  local log i; log="$(dirname "$1").run/gui.log"
  for i in $(seq 1 900); do grep -a -q "^probe mode" "$log" 2>/dev/null && return; sleep 0.1; done
}
# pane_outline_lines <file> and the swipes: over the OUTLINE section's rows (the side bar's lower half).
pane_outline_lines() { ready_at "$1"; PANE_SETTLE=0.5 notches_at 150 820 -1 "$1"; }
pane_outline_tp_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_AT="150 820" trackpad_at 8 "$1"; }
pane_outline_tp60_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_AT="150 820" trackpad_at 16.667 "$1"; }
# pane_keyref_lines <file> and the swipes: over the key reference's rows.
pane_keyref_lines() { ready_at "$1"; PANE_SETTLE=0.5 notches_at 750 400 -1 "$1"; }
pane_keyref_tp_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_AT="750 400" trackpad_at 8 "$1"; }
pane_keyref_tp60_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_AT="750 400" trackpad_at 16.667 "$1"; }
# pane_scratch_lines <file> and the swipes: up over the scratchpad's rows (it shows its newest rows).
pane_scratch_lines() { ready_at "$1"; PANE_SETTLE=0.5 notches_at 700 780 1 "$1"; }
pane_scratch_tp_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_UP=1 PANE_AT="700 780" trackpad_at 8 "$1"; }
pane_scratch_tp60_lines() { ready_at "$1"; PANE_SETTLE=0.5 PANE_UP=1 PANE_AT="700 780" trackpad_at 16.667 "$1"; }
# pane_hover_lines <file> and the swipes: over the hover box (its centre from `probe target hover`).
pane_hover_lines() { target_at "$1" hover; PANE_SETTLE=0.5 notches_at "$TX" "$TY" -1 "$1"; }
pane_hover_tp_lines() { target_at "$1" hover; PANE_SETTLE=0.5 PANE_AT="$TX $TY" trackpad_at 8 "$1"; }
pane_hover_tp60_lines() { target_at "$1" hover; PANE_SETTLE=0.5 PANE_AT="$TX $TY" trackpad_at 16.667 "$1"; }
# pane_library_lines <file> and the swipes: over the Library page.
pane_library_lines() { notches_at 800 450 -1 "$1"; }
pane_library_tp_lines() { PANE_AT="800 450" trackpad_at 8 "$1"; }
pane_library_tp60_lines() { PANE_AT="800 450" trackpad_at 16.667 "$1"; }
# smooth_idle_lines <file>: 5 notches over the editor 300 ms apart, then the idle CPU sample (cpu_lines) after the
# rest of the settle (the run's time as idle's).
smooth_idle_lines() {
  sleep 4; for i in 1 2 3 4 5; do echo "wheel 500 300 l 0 0,-1" >> "$1"; sleep 0.3; done
  IDLE_SETTLE=$(( ${IDLE_SETTLE:-12} - 6 )) cpu_lines "$1"
}
# smooth_lines <file>: 10 single notches down over the editor, 400 ms apart (each eases alone).
smooth_lines() { sleep "${FEEL_SETTLE:-4}"; for i in $(seq 1 10); do echo "wheel 500 300 l 0 0,-1" >> "$1"; sleep 0.4; done; }
# taps_long_lines <file>: 40 taps on text rows, 400 ms apart.
taps_long_lines() { sleep 3; for i in $(seq 1 40); do echo "tap 420 $((150 + i % 12 * 20)) 8 1" >> "$1"; sleep 0.4; done; }
# trackpad_at <ms> <file>: that swipe, its deltas <ms> apart (trackpad_lines: 8 ms; trackpad_60_lines: a 60 Hz
# replay of the same trace, 16.667 ms apart).
trackpad_lines() { trackpad_at 8 "$1"; }
trackpad_60_lines() { trackpad_at 16.667 "$1"; }
# pane_trackpad_lines <file>, pane_trackpad_60_lines <file>: the swipe over the Explorer at 120 and 60 Hz.
pane_trackpad_lines() { PANE_AT="150 400" trackpad_at 8 "$1"; }
pane_trackpad_60_lines() { PANE_AT="150 400" trackpad_at 16.667 "$1"; }
# trackpad_at <ms> <file>: the swipe's precise deltas <ms> apart, at PANE_AT (default the editor's text).
trackpad_at() { sleep "${PANE_SETTLE:-${FEEL_SETTLE:-4}}"; echo "wheel ${PANE_AT:-500 300} p $1 $(python3 -I -c '
sw = [0.5, 1.5, 3, 6, 9.5, 14, 18, 22, 20, 16, 12, 8, 4.5, 2, 1]
tl = [d for d in ((300 * 93 ** k // 100 ** k + 5) // 10 / 10 for k in range(60)) if d > 0]
print(" ".join("0,%s%g" % ("" if "'"${PANE_UP:-}"'" else "-", d) for d in sw + tl))')" >> "$2"; }
resize_script() {  # resize_script <col> <infoview 0|1>: the window, the caret, then idle
  echo "wait 1000"; echo "resize 1500 900 pt"; echo "wait 500"; echo "key C-Home"
  if [ "$1" -gt 100 ]; then echo "key End"; for i in $(seq 1 60); do echo "key Left"; done
  else for i in $(seq 1 "$1"); do echo "key Right"; done; fi
  [ "$2" = 1 ] && echo "menu View Toggle Infoview"
  echo "wait 300"
}
resize_script 5 0 > "$scratch/resize5.txt"; resize_script 200 0 > "$scratch/r200.txt"; resize_script 5 1 > "$scratch/ri.txt"
resize_script 200 0 | sed 's/^resize 1500 900 pt$/resize 900 900 pt/' > "$scratch/rg.txt"
# the caret on the last visible row of the 900-point window (row 37 of the editor's 38)
{ echo "wait 1000"; echo "resize 1500 900 pt"; echo "wait 500"; echo "key C-Home"
  for i in $(seq 1 37); do echo "key Down"; done; echo "wait 300"; } > "$scratch/rb.txt"
# two groups: the caret at column 200 in the left one, split, the same in the right one
{ resize_script 200 0; echo "menu View Split Editor Right"; echo "wait 300"; echo "key C-Home"; echo "key End"
  for i in $(seq 1 60); do echo "key Left"; done; echo "wait 300"; } > "$scratch/rs.txt"

# the pane scenarios' folder (1500 one-line files, a Markdown list of 900 items, 700 errors, a long #eval) and
# their scripts: the window at 1500 x 900 points, then the pane opened
mkdir -p "$scratch/many"
for i in $(seq 1 1500); do printf 'def f%04d := %d\n' "$i" "$i" > "$scratch/many/f$(printf %04d "$i").lean"; done
for i in $(seq 1 900); do printf -- '- item %d of the list\n' "$i"; done > "$scratch/many/list.md"
for i in $(seq 1 700); do printf 'example : %d = %d := rfl\n' "$i" "$((i + 1))"; done > "$scratch/many/errs.lean"
printf '#eval (List.range 6000)\n' > "$scratch/many/eval.lean"
# pane_script <step>...: the window at 1500 x 900 points, then the steps.
pane_script() { echo "wait 1000"; echo "resize 1500 900 pt"; echo "wait 500"; printf '%s\n' "$@"; echo "wait 300"; }
pane_script > "$scratch/p-tree.txt"
pane_script "menu Go Go to File…" "wait 1500" > "$scratch/p-pick.txt"
pane_script "wait 4000" "menu View Problems" > "$scratch/p-problems.txt"
pane_script "menu Edit Find in Files…" "type def" "key Enter" "wait 2000" > "$scratch/p-search.txt"
pane_script "menu View Toggle Infoview" "wait 4000" > "$scratch/p-info.txt"
pane_script "menu View Markdown: Open Preview" "wait 500" > "$scratch/p-md.txt"
# the last surfaces: the completion list of `#check Nat.s`, a failing build of 400 errors, a Library of 60 items
printf '' > "$scratch/many/c.lean"
pane_script "key C-End" "type #check Nat.s" "wait 9000" "probe cursorpt" "wait 12000" > "$scratch/p-completion.txt"
mkdir -p "$scratch/proj"; cp "$root/lean-toolchain" "$scratch/proj/"
printf 'name = "fe"\ndefaultTargets = ["Fe"]\n\n[[lean_lib]]\nname = "Fe"\n' > "$scratch/proj/lakefile.toml"
for i in $(seq 1 400); do printf 'example : %d = %d := rfl\n' "$i" "$((i + 1))"; done > "$scratch/proj/Fe.lean"
pane_script "menu Lean Build Project" "wait 14000" > "$scratch/p-build.txt"
for k in 1 2 3 4 5 6; do sed "s/^\[\(.*\)\]\$/[\1$k]/" "$root/mac/library/catalogue.txt"; done > "$scratch/catalogue.txt"
pane_script "menu Help Library" "wait 1500" > "$scratch/p-library.txt"
# the outline, key reference, scratchpad and hover scenarios' files and scripts
for i in $(seq 1 300); do printf 'def d%03d := %d\n' "$i" "$i"; done > "$scratch/many/outline.lean"
{ printf '/--'; for i in $(seq 1 60); do printf ' Paragraph %d of the docstring, long enough to fill a row of the hover.\n\n' "$i"; done
  printf -- '-/\ndef longDoc : Nat := 1\n\n#check longDoc'; } > "$scratch/many/hover.lean"
pane_script "expect 60000 progress = idle" "wait 1000" "probe mode" "wait 8000" > "$scratch/p-outline.txt"
pane_script "menu Help Key Reference" "expect 5000 mode = help" "probe mode" "wait 8000" > "$scratch/p-keyref.txt"
pane_script "expect 60000 progress = idle" "menu Lean Scratchpad" "wait 1000" \
  "type #eval for i in [0:200] do IO.println i" "key Enter" "expect 60000 scratchrows ~ 199" "wait 500" "probe mode" \
  "wait 8000" > "$scratch/p-scratch.txt"
pane_script "expect 60000 progress = idle" "key C-End" "key Left" "key Left" "menu Lean Show Hover" \
  "expect 30000 hovertext ~ Paragraph 60" "wait 500" "probe target hover" "wait 8000" > "$scratch/p-hover.txt"
printf 'version = 1\nsmoothScrolling = on\n' > "$scratch/smooth.conf"
printf 'wait 300\nidle 60000\nquit\n' > "$scratch/idle-step.txt"; printf 'wait 300\nwait 60000\nquit\n' > "$scratch/idle-wait.txt"
: > "$scratch/idle-none.txt"
printf 'wait 300\n' > "$scratch/idle-ed.txt"; printf 'wait 1500\nmenu Help Documentation\n' > "$scratch/idle-web.txt"
cp -R "$root/tests/fixtures/web-site" "$scratch/docs"
# idle_run <name> <script>: the CPU sample's line joins the figures (<out>/<name>.cpu)
idle_run() {
  TIMEOUT=$(( ${IDLE_SETTLE:-12} + ${IDLE_SECS:-10} + 4 )) drive "$1" "$2" "$root/tests/fixtures/${IDLE_FILE:-ok.lean}" \
    "${IDLE_PRODUCER:-cpu_lines}"
  cp "$scratch/$1/inject.txt.cpu" "$out/$1.cpu" 2>/dev/null; echo "feel-baseline: $1: $(cat "$out/$1.cpu" 2>/dev/null)"
}
take_lock
uptime | sed 's/^/feel-baseline: load: /'
for s in $want; do
  case "$s" in
    type) drive type "$scratch/type.txt" "$root/tests/fixtures/big5k.lean" ;;
    wheel) drive wheel "$scratch/wheel.txt" "$root/tests/fixtures/big5k.lean" ;;
    taps) TIMEOUT=14 drive taps "$scratch/idle.txt" "$root/tests/fixtures/big5k.lean" taps_lines ;;
    taps-long) TIMEOUT=24 drive taps-long "$scratch/idle.txt" "$root/tests/fixtures/big5k.lean" taps_long_lines ;;
    wheel-stream) TIMEOUT=12 drive wheel-stream "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" stream_lines ;;
    resize-c5) TIMEOUT=9 drive resize-c5 "$scratch/resize5.txt" "$scratch/wide.lean" shrink_lines ;;
    resize-c200) TIMEOUT=9 drive resize-c200 "$scratch/r200.txt" "$scratch/wide.lean" shrink_lines ;;
    resize-info) TIMEOUT=9 drive resize-info "$scratch/ri.txt" "$scratch/wide.lean" shrink_lines ;;
    resize-grow-c200) TIMEOUT=9 drive resize-grow-c200 "$scratch/rg.txt" "$scratch/wide.lean" grow_lines ;;
    resize-bottom) TIMEOUT=10 drive resize-bottom "$scratch/rb.txt" "$scratch/wide.lean" bottom_lines ;;
    resize-split) TIMEOUT=9 drive resize-split "$scratch/rs.txt" "$scratch/wide.lean" shrink_lines ;;
    wheel-notch) TIMEOUT=14 drive wheel-notch "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" notch_lines ;;
    wheel-burst) TIMEOUT=14 drive wheel-burst "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" burst_lines ;;
    wheel-precise) TIMEOUT=14 drive wheel-precise "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" precise_lines ;;
    wheel-trackpad) TIMEOUT=14 drive wheel-trackpad "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" trackpad_lines ;;
    wheel-trackpad-60) TIMEOUT=16 drive wheel-trackpad-60 "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" \
      trackpad_60_lines ;;
    drag) TIMEOUT=10 drive drag "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" drag_lines ;;
    pane-tree) TIMEOUT=16 drive pane-tree "$scratch/p-tree.txt" "$scratch/many" pane_tree_lines ;;
    pane-tree-trackpad) TIMEOUT=16 drive pane-tree-trackpad "$scratch/p-tree.txt" "$scratch/many" \
      pane_trackpad_lines ;;
    pane-tree-trackpad-60) TIMEOUT=16 drive pane-tree-trackpad-60 "$scratch/p-tree.txt" \
      "$scratch/many" pane_trackpad_60_lines ;;
    pane-pick) TIMEOUT=16 drive pane-pick "$scratch/p-pick.txt" "$scratch/many" pane_pick_lines ;;
    pane-problems) TIMEOUT=24 PANE_SETTLE=12 drive pane-problems "$scratch/p-problems.txt" \
      "$scratch/many/errs.lean" pane_panel_lines ;;
    pane-search) TIMEOUT=20 PANE_SETTLE=9 drive pane-search "$scratch/p-search.txt" "$scratch/many" \
      pane_panel_lines ;;
    pane-infoview) TIMEOUT=24 PANE_SETTLE=12 drive pane-infoview "$scratch/p-info.txt" "$scratch/many/eval.lean" \
      pane_info_lines ;;
    pane-markdown) TIMEOUT=16 drive pane-markdown "$scratch/p-md.txt" "$scratch/many/list.md" pane_md_lines ;;
    pane-completion) TIMEOUT=30 drive pane-completion "$scratch/p-completion.txt" "$scratch/many/c.lean" \
      pane_completion_lines ;;
    pane-completion-trackpad) TIMEOUT=30 drive pane-completion-trackpad "$scratch/p-completion.txt" \
      "$scratch/many/c.lean" pane_completion_tp_lines ;;
    pane-completion-trackpad-60) TIMEOUT=30 drive pane-completion-trackpad-60 "$scratch/p-completion.txt" \
      "$scratch/many/c.lean" pane_completion_tp60_lines ;;
    pane-build) TIMEOUT=24 PANE_SETTLE=10 DRIVE_CWD="$scratch/proj" drive pane-build "$scratch/p-build.txt" "$scratch/proj" pane_build_lines ;;
    pane-build-trackpad) TIMEOUT=24 PANE_SETTLE=10 DRIVE_CWD="$scratch/proj" drive pane-build-trackpad "$scratch/p-build.txt" "$scratch/proj" \
      pane_build_tp_lines ;;
    pane-build-trackpad-60) TIMEOUT=24 PANE_SETTLE=10 DRIVE_CWD="$scratch/proj" drive pane-build-trackpad-60 "$scratch/p-build.txt" \
      "$scratch/proj" pane_build_tp60_lines ;;
    pane-library) TIMEOUT=16 RUN_ENV="IDEIL_LIBRARY_CATALOGUE=$scratch/catalogue.txt" drive pane-library \
      "$scratch/p-library.txt" "$scratch/many/c.lean" pane_library_lines ;;
    pane-library-trackpad) TIMEOUT=16 RUN_ENV="IDEIL_LIBRARY_CATALOGUE=$scratch/catalogue.txt" \
      drive pane-library-trackpad "$scratch/p-library.txt" "$scratch/many/c.lean" pane_library_tp_lines ;;
    pane-library-trackpad-60) TIMEOUT=16 RUN_ENV="IDEIL_LIBRARY_CATALOGUE=$scratch/catalogue.txt" \
      drive pane-library-trackpad-60 "$scratch/p-library.txt" "$scratch/many/c.lean" pane_library_tp60_lines ;;
    pane-outline|pane-outline-trackpad|pane-outline-trackpad-60)
      f=pane_outline_lines; [ "$s" = pane-outline-trackpad ] && f=pane_outline_tp_lines
      [ "$s" = pane-outline-trackpad-60 ] && f=pane_outline_tp60_lines
      TIMEOUT=60 drive "$s" "$scratch/p-outline.txt" "$scratch/many/outline.lean" "$f" ;;
    pane-keyref|pane-keyref-trackpad|pane-keyref-trackpad-60)
      f=pane_keyref_lines; [ "$s" = pane-keyref-trackpad ] && f=pane_keyref_tp_lines
      [ "$s" = pane-keyref-trackpad-60 ] && f=pane_keyref_tp60_lines
      TIMEOUT=30 drive "$s" "$scratch/p-keyref.txt" "$scratch/many/c.lean" "$f" ;;
    pane-scratch|pane-scratch-trackpad|pane-scratch-trackpad-60)
      f=pane_scratch_lines; [ "$s" = pane-scratch-trackpad ] && f=pane_scratch_tp_lines
      [ "$s" = pane-scratch-trackpad-60 ] && f=pane_scratch_tp60_lines
      TIMEOUT=90 drive "$s" "$scratch/p-scratch.txt" "$scratch/many/c.lean" "$f" ;;
    pane-hover|pane-hover-trackpad|pane-hover-trackpad-60)
      f=pane_hover_lines; [ "$s" = pane-hover-trackpad ] && f=pane_hover_tp_lines
      [ "$s" = pane-hover-trackpad-60 ] && f=pane_hover_tp60_lines
      TIMEOUT=90 drive "$s" "$scratch/p-hover.txt" "$scratch/many/hover.lean" "$f" ;;
    wheel-smooth) TIMEOUT=14 RUN_ENV="IDEIL_CONFIG=$scratch/smooth.conf" drive wheel-smooth "$scratch/still.txt" \
      "$root/tests/fixtures/big5k.lean" smooth_lines ;;
    wheel-smooth-off) TIMEOUT=14 drive wheel-smooth-off "$scratch/still.txt" "$root/tests/fixtures/big5k.lean" \
      smooth_lines ;;
    idle) RUN_ENV="IDEIL_DOCS=off" idle_run idle "$scratch/idle-ed.txt" ;;
    idle-step|idle-wait|idle-none) RUN_ENV="IDEIL_DOCS=off" idle_run "$s" "$scratch/$s.txt" ;;
    idle-web) RUN_ENV="IDEIL_DOCS=$scratch/docs" idle_run idle-web "$scratch/idle-web.txt" ;;
    idle-smooth) RUN_ENV="IDEIL_DOCS=off IDEIL_CONFIG=$scratch/smooth.conf" IDLE_FILE=big5k.lean \
      IDLE_PRODUCER=smooth_idle_lines idle_run idle-smooth "$scratch/idle-ed.txt" ;;
    *) echo "feel-baseline: unknown scenario $s"; exit 2 ;;
  esac
done
uptime | sed 's/^/feel-baseline: load: /'
