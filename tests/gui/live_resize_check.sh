#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Frames during AppKit's own live resize, and where a press resizes the window. In-process only
# (docs/QA-GUI.md "Safety"): `drag` lines (c/ideil_gui_inject3.m) post a left press, drags and a release
# into this app's own queue; AppKit takes a press in its resize margin as a resize and runs its
# live-resize loop (logged `inLiveResize` 1), nothing leaves the process.
#   1. zones: a press 1-2 points inside each of the eight resize zones (four edges, four
#      corners) dragged 40 points outward, then back: the window must resize by the drag with the
#      opposite edges fixed and come back, inside AppKit's live resize, and the title row must not
#      have taken the press as a window drag (IDEIL_GUI_LIVE_LOG's `title press ... drag`); a top-left
#      drag past the minimum stops at 640 x 420 with the bottom-right corner fixed; a press on the
#      title row away from its controls is a window drag (logged; a posted drag cannot move the
#      window: AppKit hands the move to the window server, which follows the real pointer).
#   2. pacing: a bottom-right drag with events 4 ms apart (faster than the display) and no captures;
#      the live frames per second, their intervals in display refreshes and the time of each part;
#      FAIL below LIVE_RESIZE_MIN_FPS (default three quarters of the display's refresh rate, `mac-drive.sh display`:
#      90 at 120 Hz, 45 at 60 Hz) or with fewer than 70 % of the intervals one refresh long (at 120 Hz the
#      build before F-7: 52-73 per second, 28 % at one; after: about 115, 96 %).
#   3. captures: shrink and grow from the bottom-right corner while `screencapture -l <window id>`
#      (passive) takes captures, and tests/gui/resize_probe.py checks in each that the frame shown was
#      drawn for the window's size at that moment (the size probe, IDEIL_GUI_LIVE_MARK=1); then `zoom`
#      (the green button's animated zoom) and back, and full screen on and off, with captures.
#   bash tests/gui/live_resize_check.sh [captures] [off]   (captures per drag, default 20; off:
#                                                       IDEIL_GUI_LIVE=off, no live layer)
# LIVE_RESIZE_BIN: the binary (default .lake/build/bin/ideil-gui; an older build shows what this check finds).
# Needs the GUI lock (/tmp/ideil-gui.lock) held by the caller. Exit 0 iff every zone resized, the title
# row dragged, the pacing met the bound, every capture matched and the live frames ran inside AppKit's
# live resize. The probe's scale (capture pixels per window point) is measured from a first
# capture, so a 1x display and a Retina one are both checked.
# Shell, not Lean: it launches the built app and observes it from outside with screencapture and a
# probe.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
n=${1:-20}; live=${2:-on}; bin=${LIVE_RESIZE_BIN:-.lake/build/bin/ideil-gui}; hz=$(bash scripts/mac-drive.sh display 2>/dev/null | awk 'NR == 1 && $NF + 0 >= 24 {print $NF + 0}'); hz=${hz:-120}
minfps=${LIVE_RESIZE_MIN_FPS:-$((hz * 3 / 4))}
tmp="$(mktemp -d /tmp/ideil-live-resize.XXXXXX)"; inj="$tmp/inject"; : >"$inj"
cp Ideil/UI/Layout/Cells.lean "$tmp/Demo.lean"  # a long Lean file (Layout.lean only re-exports)
cp IdeilGui/Loop.lean "$tmp/Loop.lean"          # a second tab
IDEIL_GUI_INJECT="$inj" IDEIL_GUI_STDERR=1 IDEIL_GUI_LIVE_LOG=1 IDEIL_GUI_LIVE_MARK=1 IDEIL_GUI_LIVE="$live" \
  IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_TRASH="$tmp/trash" IDEIL_RECOVERY=off IDEIL_ENGINE=off \
  "$bin" "$tmp/Demo.lean" "$tmp/Loop.lean" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; wait $pid 2>/dev/null; rm -rf "$tmp"; ideil_home_done' EXIT
export IDEIL_PID=$pid
for _ in $(seq 1 40); do bash scripts/mac-drive.sh targets >/dev/null 2>&1 && break; sleep 0.5; done
sleep 1
res=0
# frame: the window's frame "x y w h" (screen points, top-left origin)
frame() { bash scripts/mac-drive.sh window | awk '{print $2, $3, $4, $5}'; }
# count <regex>: lines of the app's log that match
count() { grep -c -E "$1" "$tmp/out"; }
# zpt <zone> <w> <h>: the content point (top-left origin) of a zone, 1-2 points inside the frame
zpt() { local x=$(($2 / 2)) y=$(($3 / 2))
  case $1 in l | tl | bl) x=1 ;; r | tr | br) x=$(($2 - 2)) ;; esac
  case $1 in t | tl | tr) y=1 ;; b | bl | br) y=$(($3 - 2)) ;; esac
  echo "$x $y"; }
# zdir <zone>: the outward direction (dx dy) of a zone, 40 points
zdir() { local dx=0 dy=0
  case $1 in l | tl | bl) dx=-40 ;; r | tr | br) dx=40 ;; esac; case $1 in t | tl | tr) dy=-40 ;; b | bl | br) dy=40 ;; esac
  echo "$dx $dy"; }
# near <a> <b>: |a - b| <= 2
near() { [ $(($1 - $2)) -le 2 ] && [ $(($2 - $1)) -le 2 ]; }
# drag1 <x> <y> <dx> <dy>: one in-process drag of 10 steps 30 ms apart, then a pause. The hook turns
# each target point into a window point with the frame of the moment it posts, and AppKit turns it back
# with the frame of the moment it dispatches: while the left or top edge moves, a late dispatch adds
# the difference (a physical event carries screen coordinates and cannot); 30 ms leaves time.
drag1() { echo "drag $1 $2 $3 $4 10 30" >>"$inj"; sleep 0.9; }
# zone <z>: drag the zone outward and back; prints one line, returns 1 on a failure
zone() { local z=$1 x0 y0 w0 h0 x1 y1 w1 h1 x2 y2 w2 h2 px py dx dy l0 t0 ok=1 why=""
  read -r x0 y0 w0 h0 < <(frame); read -r px py < <(zpt "$z" "$w0" "$h0"); read -r dx dy < <(zdir "$z")
  l0=$(count '^live .* 1 t='); t0=$(count '^title press .* drag$')
  drag1 "$px" "$py" "$dx" "$dy"; read -r x1 y1 w1 h1 < <(frame)
  local ew=$((w0 + (dx < 0 ? -dx : dx))) eh=$((h0 + (dy < 0 ? -dy : dy)))
  near "$w1" "$ew" && near "$h1" "$eh" || { ok=0; why="size ${w1}x${h1}, wanted ${ew}x${eh}"; }
  # the opposite edges stay: left (x) unless dragging left, right (x+w) when dragging left; the same for y
  if [ "$dx" -lt 0 ]; then near $((x1 + w1)) $((x0 + w0)) || { ok=0; why="$why; right edge moved"; }
  else near "$x1" "$x0" || { ok=0; why="$why; left edge moved"; }; fi
  if [ "$dy" -lt 0 ]; then near $((y1 + h1)) $((y0 + h0)) || { ok=0; why="$why; bottom edge moved"; }
  else near "$y1" "$y0" || { ok=0; why="$why; top edge moved"; }; fi
  [ "$(count '^live .* 1 t=')" -gt "$l0" ] || { ok=0; why="$why; no live resize"; }
  [ "$(count '^title press .* drag$')" -eq "$t0" ] || { ok=0; why="$why; the title row took it as a window drag"; }
  read -r px py < <(zpt "$z" "$w1" "$h1"); drag1 "$px" "$py" $((-dx)) $((-dy)); read -r x2 y2 w2 h2 < <(frame)
  near "$x2" "$x0" && near "$y2" "$y0" && near "$w2" "$w0" && near "$h2" "$h0" || { ok=0; why="$why; back: $x2,$y2 ${w2}x$h2"; }
  printf 'zone %-2s press (%d,%d) %+d %+d: %s,%s %sx%s -> %s,%s %sx%s -> %s,%s %sx%s  %s\n' "$z" "$px" "$py" \
    "$dx" "$dy" "$x0" "$y0" "$w0" "$h0" "$x1" "$y1" "$w1" "$h1" "$x2" "$y2" "$w2" "$h2" \
    "$([ $ok = 1 ] && echo RESIZE || echo "FAIL (${why#; })")"
  [ $ok = 1 ]; }
# ---- 1. zones (after a warm-up drag: the first live frames of a process are slow, see drag1)
bash scripts/mac-drive.sh axsize 1000 700 >/dev/null; sleep 0.8
read -r _ _ w h < <(frame); drag1 $((w - 2)) $((h - 2)) -60 -60; drag1 $((w - 62)) $((h - 62)) 60 60
bash scripts/mac-drive.sh axsize 1000 700 >/dev/null; sleep 0.8
zf=0
for z in l r t b tl tr bl br; do zone "$z" || zf=$((zf + 1)); done
# the minimum size: top-left past 640 x 420; the bottom-right corner stays
bash scripts/mac-drive.sh axsize 700 480 >/dev/null; sleep 0.8
read -r x0 y0 w0 h0 < <(frame); drag1 1 1 150 150; read -r x1 y1 w1 h1 < <(frame)
if [ "$w1 $h1" = "640 420" ] && near $((x1 + w1)) $((x0 + w0)) && near $((y1 + h1)) $((y0 + h0)); then
  echo "zone min: top-left +150 +150 from ${w0}x$h0 -> ${w1}x$h1, bottom-right fixed: OK"
else echo "zone min: top-left +150 +150 from $x0,$y0 ${w0}x$h0 -> $x1,$y1 ${w1}x$h1: FAIL"; zf=$((zf + 1)); fi
bash scripts/mac-drive.sh axsize 1000 700 >/dev/null; sleep 0.8
# the title row away from its controls: between the command centre and the right-hand items
read -r x0 y0 w0 h0 < <(frame)
tx=$(bash scripts/mac-drive.sh targets | awk '$1 == "title.centre" { c = $2 + $4 } $1 ~ /^title\./ && $2 > 0 && $1 != "title.centre" { if (!r || $2 < r) if ($2 > c) r = $2 }
  END { if (c && r > c) print int((c + r) / 2); else print 0 }')
[ "$tx" -gt 0 ] || tx=$((w0 * 3 / 4))
t0=$(count '^title press .* drag$'); drag1 "$tx" 16 40 40; read -r x1 y1 w1 h1 < <(frame)
if [ "$(count '^title press .* drag$')" -gt "$t0" ] && [ "$w1 $h1" = "$w0 $h0" ]; then
  echo "zone title: press ($tx,16): a window drag, the size kept: OK"
else echo "zone title: press ($tx,16): no window drag logged or the size changed (${w1}x$h1): FAIL"; zf=$((zf + 1)); fi
echo "zones: $((11 - zf)) of 11 OK"
[ "$zf" = 0 ] || res=1
# ---- 2. pacing: a bottom-right drag, 375 events 4 ms apart, shrinking 300 x 200, and back
read -r _ _ w h < <(frame); p0=$(count '^live ')
echo "drag $((w - 2)) $((h - 2)) -300 -200 375 4" >>"$inj"; sleep 2.2
read -r _ _ w h < <(frame); echo "drag $((w - 2)) $((h - 2)) 300 200 375 4" >>"$inj"; sleep 2.2
grep '^live ' "$tmp/out" | tail -n +$((p0 + 1)) >"$tmp/pace.txt"
python3 -I - "$tmp/pace.txt" "$minfps" "$hz" <<'PY' || res=1
import sys, statistics as st
from collections import Counter
L = [l.split() for l in open(sys.argv[1]) if l.split()[6:7] == ['1']]
t = [float(l[7][2:]) for l in L]; iv = [(b - a) * 1000 for a, b in zip(t, t[1:]) if b - a < 0.1]
if len(iv) < 10: print("pacing: FAIL (fewer than 10 live frames)"); sys.exit(1)
f = lambda k: [float(l[k].split('=')[-1]) for l in L if len(l) > k]
q = lambda v, p: sorted(v)[min(len(v) - 1, int(p * len(v)))]
hz = float(sys.argv[3])
fps = len(iv) / (sum(iv) / 1000); ticks = Counter(max(1, round(x / (1000 / hz))) for x in iv)
lean, tot, comp, swap = f(4), f(5), f(8), f(9)
print(f"pacing: {len(t)} live frames, {fps:.1f} per second; intervals median {st.median(iv):.1f} ms, p90 {q(iv, .9):.1f}, "
      f"max {max(iv):.1f}; in {hz:g} Hz refreshes {dict(sorted(ticks.items()))} ({100 * ticks[1] / len(iv):.0f} % at one)")
print(f"pacing: per frame median Lean side {st.median(lean):.1f} ms, compose {st.median(comp) if comp else 0:.1f}, "
      f"swap {st.median(swap) if swap else 0:.1f}, whole {st.median(tot):.1f} (p90 {q(tot, .9):.1f})")
one = 100 * ticks[1] / len(iv); ok = fps >= float(sys.argv[2]) and one >= 70
print(f"pacing: {'OK' if ok else 'FAIL'} ({fps:.1f} per second, {one:.0f} % one refresh apart; bounds {sys.argv[2]} and 70 %)")
sys.exit(0 if ok else 1)
PY
# ---- 3. captures
read -r wid _ _ w h < <(bash scripts/mac-drive.sh window)
# the display's scale: a capture's pixel width over the window's width in points (2 on Retina, 1 at 1x)
screencapture -l "$wid" -o -x "$tmp/scale.png"
k=$(python3 -I -c "import sys; from PIL import Image; print(max(1, round(Image.open(sys.argv[1]).size[0] / int(sys.argv[2]))))" "$tmp/scale.png" "$w")
echo "display scale: $k (capture pixels per window point)"
# shots <dir> <count>: take <count> numbered window captures (shot-01.png, ...) of window $wid into
# <dir> with screencapture, back to back.
shots() { local i; mkdir -p "$1"; for i in $(seq -w 1 "$2"); do screencapture -l "$wid" -o -x "$1/c$i.png"; done; }
echo "drag $((w - 2)) $((h - 2)) -300 -220 120 25" >>"$inj"; shots "$tmp/shrink" "$n"; sleep 1.5
read -r _ _ _ w h < <(bash scripts/mac-drive.sh window)
echo "drag $((w - 2)) $((h - 2)) 300 220 120 25" >>"$inj"; shots "$tmp/grow" "$n"; sleep 1.5
(shots "$tmp/zoom" 8 &); sleep 0.1; echo zoom >>"$inj"; sleep 2; echo zoom >>"$inj"; sleep 2
# full screen on and off (AppKit's animation), captured the same way
(shots "$tmp/fullscreen" 8 &); sleep 0.1; echo fullscreen >>"$inj"; sleep 3; echo fullscreen >>"$inj"; sleep 3
# zoom: AppKit's large steps (--animated); full screen: AppKit's own scaled snapshot while it animates,
# the last capture after it must match (--transition)
for d in shrink grow zoom fullscreen; do
  a=(); [ "$d" = zoom ] && a=(--animated); [ "$d" = fullscreen ] && a=(--transition)
  python3 -I tests/gui/resize_probe.py ${a[@]+"${a[@]}"} "$k" "$tmp/$d"/*.png | tail -1 | sed "s/^/$d: /"
  python3 -I tests/gui/resize_probe.py ${a[@]+"${a[@]}"} "$k" "$tmp/$d"/*.png >/dev/null || res=1
done
[ -n "${LIVE_RESIZE_KEEP:-}" ] && mkdir -p "$LIVE_RESIZE_KEEP" && cp -R "$tmp/shrink" "$tmp/grow" "$tmp/zoom" "$tmp/fullscreen" "$tmp/out" "$LIVE_RESIZE_KEEP/"
inlive=$(grep -c '^live .* 1 t=' "$tmp/out"); all=$(grep -c '^live ' "$tmp/out")
echo "live frames: $all, inside AppKit's live resize: $inlive"
[ "$inlive" -gt 0 ] || res=1
if [ "$live" = off ]; then echo "live-resize-check: done (IDEIL_GUI_LIVE=off baseline)"; exit $res; fi
[ "$res" = 0 ] && echo "live-resize-check: PASS" || echo "live-resize-check: FAIL"
exit $res
