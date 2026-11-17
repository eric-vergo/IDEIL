#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Recorded real resize drags of IDEiL's window, for the resize-flicker measurement
# (tests/gui/flicker_measure.py). Real input on the user's display: it runs under the GUI lock (it
# takes it itself when not inside `scripts/gui-lock.sh run`), drags with `mac-drive.sh edgedrag` (the
# guarded real drag: lock, frontmost pid, topmost window at the press, 2 s of rest first, bounded,
# released on every exit path) and records with tests/tools/wincap (ScreenCaptureKit, the display's
# region around the window with only IDEiL's windows drawn, at the display's refresh rate).
#   bash tests/gui/flicker_run.sh <binary> <out> <scenario> [<drag>...]
#     <binary>    IDEiL's executable: a build (.lake/build/bin/ideil-gui), the test bundle's or a copy under
#                 /tmp (`mac-drive.sh buildpath`; the user's dist/ product bundle is refused)
#     <scenario>  lean (one Lean file, the side bar), split (two editor groups), panel (the panel
#                 open), web (a web tab: Help > Documentation), full (split, panel and the side bar)
#     <drag>      name:zone:profile:dx,dy[,dx,dy...] (zone l r t b tl tr bl br; profile as
#                 mac-drive.sh edgedrag takes it: N points a second, ramp/A/B, step/A/B, stopgo/V/MS,
#                 sine/M/A/HZ, human/SEED/M; offsets from the press); default: right, bottom and
#                 bottom-right corner, each slow (300) and fast (1500), out and back; with
#                 FLICKER_EDGES=all also the left and top edges and the other three corners (the
#                 window then placed at 600 400 unless FLICKER_AT says otherwise, so it can grow
#                 there). name:zoom:in|out and name:fullscreen:in|out record Window > Zoom and View >
#                 Enter / Exit Full Screen chosen in IDEiL's menu bar (`mac-drive.sh menu`, after the
#                 same 2 s of rest edgedrag waits for): `in` from the placed window, `out` back to it
#                 (the first, unrecorded, choice takes the window there). Each attempt
#                 records afresh: a drag refused (the user's hand, another app in front) is retried
#                 after 3 s with a new recording, up to six times.
# Per drag <out>/<scenario>/<name>/: wincap's frames and frames.json, drag.txt (the drag and the
# driver's answer), pointer.txt (each posted event's time and commanded point) and trace.txt (what
# the app wrote during the drag: its frame trace, IDEIL_GUI_TRACE=1 and IDEIL_GUI_LIVE_LOG=1, each
# live frame's window size, pane layout and timing on the clock wincap's frame times use; and any
# other line); <out>/<scenario>/app.log. FLICKER_REPEAT=n runs every drag n times (named <name>-01
# ...), the kinds interleaved.
# The window is placed at FLICKER_AT="x y" (screen points, default 40 40) and sized to FLICKER_SIZE
# before every drag, moved and made smaller when it must be so that it and the edge the drag moves stay
# inside the visible frame of the display (`place`; `--selftest-place` checks it on made-up displays);
# the displays (mac-drive.sh display) are kept in <out>/<scenario>/display.txt and
# read again before every drag: a change stops the scenario, as do wincap's exit 5 (the display changed
# while it recorded) and edgedrag's own check (it releases the button). FLICKER_SIZE="w h" (points,
# default 1100 750), FLICKER_ENGINE=on (default off), FLICKER_MODE=window (default display),
# FLICKER_LAYERDUMP=1 (the instance loads tests/tools/layerdump's probe, which writes
# <out>/<scenario>/layers.txt: the window's view and layer tree at the start, after the scenario's
# set-up and inside the first live resize). Exit status: 0 when every drag was recorded; 1 otherwise;
# 2 on a usage error.
# Shell, not Lean: it launches the built app and drives and records it from outside.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
# place <x> <y> <w> <h> <visible "x y w h"> <zone> <offsets csv>: print `x y w h`, the window's frame for
# one drag: the wanted frame moved, and made smaller when it must be, so that the window and the edge the
# drag moves, at the drag's farthest waypoint, stay inside the visible frame of the display (4 points in
# from it). Exit 1 when less than 500 x 350 points would be left.
place() {
  python3 -I - "$@" <<'PY'
import sys
X, Y, W, H = (int(v) for v in sys.argv[1:5])
vx, vy, vw, vh = (int(v) for v in sys.argv[5].split())
zone = sys.argv[6] if sys.argv[6] in ("l", "r", "t", "b", "tl", "tr", "bl", "br") else ""
offs = [int(v) for v in sys.argv[7].split(",") if v] if len(sys.argv) > 7 else []
dxs, dys, m = offs[0::2], offs[1::2], 4
gl = max([0] + [-d for d in dxs]) if "l" in zone else 0
gr = max([0] + dxs) if "r" in zone else 0
gt = max([0] + [-d for d in dys]) if "t" in zone else 0
gb = max([0] + dys) if "b" in zone else 0
w, h = min(W, vw - 2 * m - gl - gr), min(H, vh - 2 * m - gt - gb)
if w < 500 or h < 350:
    sys.exit("flicker-run: the display's visible frame %dx%d is too small for a %s drag by %s" % (vw, vh, zone, sys.argv[7]))
x = min(max(X, vx + m + gl), vx + vw - m - gr - w)
y = min(max(Y, vy + m + gt), vy + vh - m - gb - h)
print(x, y, w, h)
PY
}
# --selftest-place: `place` on a 1080-point display (the bottom-left drag that once started below it),
# a 1440-point one (the wanted frame kept) and one too small.
if [ "${1:-}" = --selftest-place ]; then
  fails=0
  # want <expected> <args...>: `place <args>` must print <expected>
  want() { local e="$1" g; shift; g="$(place "$@" 2>&1)"; if [ "$g" = "$e" ]; then echo "  ok: place $* -> $g"; else echo "FAIL: place $* -> $g (want $e)"; fails=$((fails+1)); fi; }
  want "600 342 1100 750" 600 400 1100 750 "0 31 2560 1315" bl -400,250,0,0
  want "600 31 1100 750" 600 400 1100 750 "0 25 1920 1010" bl -400,250,0,0
  want "416 281 1100 750" 600 400 1100 750 "0 25 1920 1010" tr 400,-250,0,0
  want "600 281 1100 750" 600 400 1100 750 "0 25 1920 1010" tl -400,-250,0,0
  want "404 281 1100 750" 100 400 1100 750 "0 25 1920 1010" l -400,0,0,0
  want "40 31 1100 750" 40 40 1100 750 "0 25 1920 1010" br 400,250,0,0
  want "40 29 1100 742" 40 40 1100 750 "0 25 1920 1000" br 400,250,0,0
  want "600 281 1100 750" 600 400 1100 750 "0 25 1920 1010" zoom ""
  # the drag that once started below a 1080-point display: its press (2 points inside the bottom-left
  # corner) and its farthest waypoint are now on the display's visible frame
  read -r px py pw ph < <(place 600 400 1100 750 "0 25 1920 1010" bl -400,250,0,0)
  if [ $((py + ph - 2)) -lt 1035 ] && [ $((py + ph - 2 + 250)) -lt 1035 ] && [ $((px + 2 - 400)) -ge 0 ]; then echo "  ok: the bottom-left press and its waypoint are on the display"
  else echo "FAIL: the bottom-left press at $((px + 2)) $((py + ph - 2)) or its waypoint is off the display"; fails=$((fails+1)); fi
  if place 600 400 1100 750 "0 25 1024 600" bl -400,250,0,0 >/dev/null 2>&1; then echo "FAIL: a display too small was accepted"; fails=$((fails+1)); else echo "  ok: a display too small is refused"; fi
  [ $fails = 0 ] && echo "flicker-run place selftest: PASS" || echo "flicker-run place selftest: FAIL ($fails)"
  exit $fails
fi
[ $# -ge 3 ] || { sed -n '4,43p' "$0"; exit 2; }
# the binary must be a build, the test bundle's or a /tmp copy (`mac-drive.sh buildpath`), never the
# user's dist/ product bundle
bin="$(bash "$root/scripts/mac-drive.sh" buildpath "$1" 2>&1)" || { echo "flicker-run: $bin" >&2; exit 2; }
out="$2"; scen="$3"; shift 3
case "$scen" in lean|split|panel|web|full) ;; *) echo "flicker-run: unknown scenario $scen" >&2; exit 2 ;; esac
if [ -z "${IDEIL_GUI_LOCK_TOKEN:-}" ]; then
  exec bash "$root/scripts/gui-lock.sh" run --why "flicker recording ($scen)" bash "$0" "$bin" "$out" "$scen" "$@"
fi
source "$root/scripts/home-isolate.sh"
cd "$root" || exit 2
drags=("$@")
[ ${#drags[@]} -gt 0 ] || drags=(r-slow:r:300:400,0,0,0 r-fast:r:1500:400,0,0,0 b-slow:b:300:0,250,0,0
  b-fast:b:1500:0,250,0,0 br-slow:br:300:400,250,0,0 br-fast:br:1500:400,250,0,0)
if [ "${FLICKER_EDGES:-}" = all ] && [ $# = 0 ]; then
  drags+=(l-slow:l:300:-400,0,0,0 l-fast:l:1500:-400,0,0,0 t-slow:t:300:0,-250,0,0 t-fast:t:1500:0,-250,0,0
    tl-slow:tl:300:-400,-250,0,0 tl-fast:tl:1500:-400,-250,0,0 tr-slow:tr:300:400,-250,0,0
    tr-fast:tr:1500:400,-250,0,0 bl-slow:bl:300:-400,250,0,0 bl-fast:bl:1500:-400,250,0,0)
  : "${FLICKER_AT:=600 400}"
fi
# FLICKER_REPEAT=n: every drag n times (name-01 ... name-n), the kinds interleaved
rep_n="${FLICKER_REPEAT:-1}"; all=()
for ((k = 1; k <= rep_n; k++)); do
  for d in "${drags[@]}"; do
    if [ "$rep_n" = 1 ]; then all+=("$d"); else all+=("${d%%:*}-$(printf %02d "$k"):${d#*:}"); fi
  done
done
drags=("${all[@]}")
cap="$(bash tests/tools/wincap/build.sh)" || exit 1
read -r W H <<<"${FLICKER_SIZE:-1100 750}"
dir="$out/$scen"; mkdir -p "$dir"
tmp="$(mktemp -d /tmp/ideil-flicker.XXXXXX)"; work="$(cd "$tmp" && pwd -P)/work"; mkdir -p "$work"
cp Ideil/UI/Layout/Cells.lean "$work/Demo.lean"; cp IdeilGui/Loop.lean "$work/Loop.lean"
echo "$work" >"$tmp/trust"  # the folder trusted in the run's own settings directory: no trust prompt
eng=off; [ "${FLICKER_ENGINE:-off}" = on ] && eng=on
env_args=(IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_RECOVERY=off
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_TRASH="$tmp/trash" IDEIL_GUI_TRACE=1 IDEIL_GUI_LIVE_LOG=1)
[ "$eng" = off ] && env_args+=(IDEIL_ENGINE=off)
if [ "${FLICKER_LAYERDUMP:-0}" = 1 ]; then
  dl="$(bash tests/tools/layerdump/build.sh)" || exit 1
  env_args+=(DYLD_INSERT_LIBRARIES="$dl" IDEIL_LAYERDUMP="$dir/layers.txt"); rm -f "$dir/layers.txt"
fi
# a subshell with exports, not /usr/bin/env: a protected system binary drops DYLD_* variables
( export "${env_args[@]}"; exec "$bin" "$work/Demo.lean" "$work/Loop.lean" ) >"$dir/app.log" 2>&1 &
pid=$!
# cleanup: stop the instance this script started (by its pid) and remove the scratch folder.
cleanup() { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
export IDEIL_PID=$pid
drive() { bash scripts/mac-drive.sh "$@"; }  # the guarded driver, pinned to this instance
# rested: succeed after 2 s without mouse or keyboard use (the user's hands), as edgedrag requires
rested() { [ "$(ioreg -c IOHIDSystem -d 4 | awk '/HIDIdleTime/ { print int($NF / 1000000); exit }')" -ge 2000 ]; }
# menu_item <kind> <in|out>: the menu and item that zoom or toggle full screen, as `Menu<TAB>Item`
menu_item() {
  case "$1:$2" in
    zoom:*) printf 'Window\tZoom' ;; fullscreen:in) printf 'View\tEnter Full Screen' ;;
    fullscreen:out) printf 'View\tExit Full Screen' ;;
  esac
}
for _ in $(seq 1 60); do drive window >/dev/null 2>&1 && break; sleep 0.5; done
drive window >/dev/null || { echo "flicker-run: no window" >&2; exit 1; }
read -r X0 Y0 <<<"${FLICKER_AT:-40 40}"; W_START=$W; H_START=$H
vis="$(drive visible)"; [ -n "$vis" ] || { echo "flicker-run: no display" >&2; exit 1; }
# the wanted frame inside the display's visible frame; every drag places the window again for itself
read -r X Y W H < <(place "$X0" "$Y0" "$W_START" "$H_START" "$vis" "" "") || exit 1
sleep 1.5; drive activate; drive axmove "$X" "$Y"; drive axsize "$W" "$H"; sleep 1
drive display >"$dir/display.txt"  # the displays at the start; every drag checks them again
case "$scen" in
  split) drive menu View "Split Editor Right" ;;
  panel) drive menu View "Toggle Panel" ;;
  web) drive menu Help Documentation; sleep 3 ;;
  full) drive menu View "Split Editor Right"; sleep 0.5; drive menu View "Toggle Panel" ;;
esac
sleep 2
if [ "${FLICKER_LAYERDUMP:-0}" = 1 ]; then touch "$dir/layers.txt.req"; sleep 1; fi
res=0
for d in "${drags[@]}"; do
  IFS=: read -r name zone speed offs <<<"$d"
  IFS=, read -r -a o <<<"$offs"
  rec="$dir/$name"; rm -rf "$rec"; mkdir -p "$rec"
  # this drag's frame: inside the visible frame with room for the edge it moves (`place`)
  if ! read -r X Y W H < <(place "$X0" "$Y0" "$W_START" "$H_START" "$vis" "$zone" "$offs" 2>"$rec/place.err"); then
    cat "$rec/place.err" >&2; res=1; continue
  fi
  rm -f "$rec/place.err"
  drive activate; drive axmove "$X" "$Y"; drive axsize "$W" "$H"; sleep 0.8
  if [ "$zone" = zoom ] || [ "$zone" = fullscreen ]; then  # a menu choice, not a drag
    IFS=$'\t' read -r mm mi <<<"$(menu_item "$zone" "$speed")"
    [ -n "$mm" ] || { echo "flicker-run: $name: unknown $zone direction '$speed'" >&2; res=1; continue; }
    if [ "$speed" = out ]; then  # to the zoomed (full-screen) window first, unrecorded
      IFS=$'\t' read -r m0 i0 <<<"$(menu_item "$zone" in)"
      drive menu "$m0" "$i0"; sleep 2.5
    fi
    l0=$(wc -l <"$dir/app.log"); ok=0; tries=0
    for _ in 1 2 3 4 5 6; do
      tries=$((tries + 1)); rm -f "$rec"/f*.png "$rec/frames.json"
      rested || { sleep 3; continue; }
      if [ "$speed" = in ]; then mg="$((X + 40)),$((Y + 40)),3000,2000"; else mg=40,40,40,40; fi
      "$cap" --pid "$pid" --out "$rec" --duration 3 --mode "${FLICKER_MODE:-display}" --margin "$mg" \
        --ready "$tmp/ready" >"$rec/wincap.txt" 2>&1 &
      cpid=$!
      for _ in $(seq 1 100); do [ -f "$tmp/ready" ] && break; sleep 0.05; done; rm -f "$tmp/ready"
      sleep 0.3
      drive menu "$mm" "$mi" >"$rec/drag.out" 2>&1 && ok=1
      wait "$cpid"; crc=$?; break
    done
    { echo "drag $name scenario=$scen zone=$zone speed=$speed offsets= size=${W}x$H ok=$ok tries=$tries"
      cat "$rec/drag.out" 2>/dev/null; } >"$rec/drag.txt"
    rm -f "$rec/drag.out"
    tail -n +$((l0 + 1)) "$dir/app.log" >"$rec/trace.txt"
    echo "flicker-run: $scen $name: $(tail -1 "$rec/wincap.txt"); $mm > $mi ok=$ok; live frames $(grep -c '^live [0-9]' "$rec/trace.txt")"
    [ "$ok" = 1 ] || res=1
    if [ "$zone" = fullscreen ] && [ "$speed" = in ]; then
      IFS=$'\t' read -r m0 i0 <<<"$(menu_item fullscreen out)"; drive menu "$m0" "$i0"; sleep 2.5
    fi
    [ "$zone" = zoom ] && [ "$speed" = in ] && { drive menu Window Zoom; sleep 1.5; }
    sleep 2.2; continue
  fi
  if [ "$(drive display)" != "$(cat "$dir/display.txt")" ]; then
    echo "flicker-run: the display configuration changed since the scenario started; stopping" >&2; res=1; break
  fi
  # the recorded region: the window widened by the drag's largest outward offsets
  mr=8; mb=8; ml=8; mt=8
  for ((i = 0; i < ${#o[@]}; i += 2)); do
    [ "${o[i]}" -gt "$mr" ] && mr=${o[i]}; [ $((-o[i])) -gt "$ml" ] && ml=$((-o[i]))
    [ "${o[i+1]}" -gt "$mb" ] && mb=${o[i+1]}; [ $((-o[i+1])) -gt "$mt" ] && mt=$((-o[i+1]))
  done
  # the drag's planned time, from the helper's own plan (a dry run posts nothing)
  # (the dry run plans against the window's real frame: a left or top drag is bounded by the screen)
  read -r _ wfx wfy wfw wfh < <(drive window)
  plan=$(IDEIL_DRIVE_DRYFRAME="${wfx%.*} ${wfy%.*} ${wfw%.*} ${wfh%.*}" IDEIL_DRIVE_DRYRUN=1 \
    drive edgedrag "$zone" "$speed" "${o[@]}" 2>/dev/null | sed -n 's/^ok [0-9]* drags in \([0-9]*\) ms$/\1/p')
  if [ -z "$plan" ]; then echo "flicker-run: $scen $name: the drag is refused ($speed)" >&2; res=1; continue; fi
  dur=$(python3 -I -c "import sys; print(round(int(sys.argv[1]) / 1000 + 1.4, 2))" "$plan")
  l0=$(wc -l <"$dir/app.log")
  ok=0; crc=0; tries=0
  for _ in 1 2 3 4 5 6; do  # the user's input or another app in front: wait and retry, never fight
    tries=$((tries + 1)); rm -f "$rec"/f*.png "$rec/frames.json" "$rec/pointer.txt"
    "$cap" --pid "$pid" --out "$rec" --duration "$dur" --mode "${FLICKER_MODE:-display}" \
      --margin "$((ml + 40)),$((mt + 40)),$((mr + 40)),$((mb + 40))" --ready "$tmp/ready" >"$rec/wincap.txt" 2>&1 &
    cpid=$!
    for _ in $(seq 1 100); do [ -f "$tmp/ready" ] && break; sleep 0.05; done; rm -f "$tmp/ready"
    sleep 0.3
    if IDEIL_DRIVE_LOG="$rec/pointer.txt" drive edgedrag "$zone" "$speed" "${o[@]}" >"$rec/drag.out" 2>&1; then
      ok=1; wait "$cpid"; crc=$?; break
    fi
    kill "$cpid" 2>/dev/null; wait "$cpid" 2>/dev/null  # a refused drag: this recording is void
    grep -q REFUSED "$rec/drag.out" || break; sleep 3
  done
  { echo "drag $name scenario=$scen zone=$zone speed=$speed offsets=$offs size=${W}x$H ok=$ok tries=$tries"
    cat "$rec/drag.out"; } >"$rec/drag.txt"
  rm -f "$rec/drag.out"
  tail -n +$((l0 + 1)) "$dir/app.log" >"$rec/trace.txt"  # the frame trace and all else the app said
  echo "flicker-run: $scen $name: $(tail -1 "$rec/wincap.txt"); drag ok=$ok; live frames $(grep -c '^live ' "$rec/trace.txt")"
  [ "$ok" = 1 ] || res=1
  if [ "$crc" = 5 ]; then echo "flicker-run: the display changed during $name; stopping" >&2; res=1; break; fi
  sleep 2.2
done
exit $res
