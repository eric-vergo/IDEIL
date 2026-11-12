#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Frames during AppKit's own live resize. In-process only (docs/QA-GUI.md
# "Safety"): a `drag` line (c/ideil_gui_inject3.m) posts a left press just inside the window's
# bottom-right corner, drags and a release into this app's own queue; AppKit takes the press as a
# resize and runs its live-resize loop (logged `inLiveResize` 1), nothing leaves the process. While it
# runs, `screencapture -l <window id>` (passive) takes captures, and tests/gui/a4_probe.py checks in
# each that the frame shown was drawn for the window's size at that moment (the size probe,
# IDEIL_GUI_LIVE_MARK=1). Then `zoom` (the green button's animated zoom) and back, and full screen on and
# off, with captures.
#   bash tests/gui/a4_live_check.sh [captures] [off]   (captures per drag, default 20; off:
#                                                       IDEIL_GUI_LIVE=off, the old behaviour)
# Needs the GUI lock (/tmp/ideil-gui.lock) held by the caller. Exit 0 iff every capture matched and
# the live frames ran inside AppKit's live resize. Round 6 F-2: the probe's scale (capture pixels per
# window point) is measured from a first capture, so a 1x display and a Retina one are both checked.
# Shell, not Lean: it launches the built app and observes it from outside with screencapture and a
# probe.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
n=${1:-20}; live=${2:-on}
tmp="$(mktemp -d /tmp/ideil-a4-live.XXXXXX)"; inj="$tmp/inject"; : >"$inj"
cp Ideil/UI/Layout/Cells.lean "$tmp/Demo.lean"  # a long Lean file (Layout.lean only re-exports since B5a)
IDEIL_GUI_INJECT="$inj" IDEIL_GUI_STDERR=1 IDEIL_GUI_LIVE_LOG=1 IDEIL_GUI_LIVE_MARK=1 IDEIL_GUI_LIVE="$live" \
  IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_TRASH="$tmp/trash" IDEIL_RECOVERY=off IDEIL_ENGINE=off \
  .lake/build/bin/ideil-gui "$tmp/Demo.lean" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; wait $pid 2>/dev/null; rm -rf "$tmp"' EXIT
export IDEIL_PID=$pid
for _ in $(seq 1 40); do bash scripts/mac-drive.sh targets >/dev/null 2>&1 && break; sleep 0.5; done
sleep 1
read -r wid _ _ w h < <(bash scripts/mac-drive.sh window)
# the display's scale: a capture's pixel width over the window's width in points (2 on Retina, 1 at 1x)
screencapture -l "$wid" -o -x "$tmp/scale.png"
k=$(python3 -I -c "import sys; from PIL import Image; print(max(1, round(Image.open(sys.argv[1]).size[0] / int(sys.argv[2]))))" "$tmp/scale.png" "$w")
echo "display scale: $k (capture pixels per window point)"
# shots <dir> <count>: take <count> numbered window captures (c01.png, ...) of window $wid into
# <dir> with screencapture, back to back.
shots() { local i; mkdir -p "$1"; for i in $(seq -w 1 "$2"); do screencapture -l "$wid" -o -x "$1/c$i.png"; done; }
echo "drag $((w - 2)) $((h - 2)) -300 -220 120 25" >>"$inj"; shots "$tmp/shrink" "$n"; sleep 1.5
read -r _ _ _ w h < <(bash scripts/mac-drive.sh window)
echo "drag $((w - 2)) $((h - 2)) 300 220 120 25" >>"$inj"; shots "$tmp/grow" "$n"; sleep 1.5
(shots "$tmp/zoom" 8 &); sleep 0.1; echo zoom >>"$inj"; sleep 2; echo zoom >>"$inj"; sleep 2
# round 6 F-2: full screen on and off (AppKit's animation), captured the same way
(shots "$tmp/fullscreen" 8 &); sleep 0.1; echo fullscreen >>"$inj"; sleep 3; echo fullscreen >>"$inj"; sleep 3
res=0
for d in shrink grow zoom fullscreen; do
  python3 -I tests/gui/a4_probe.py "$k" "$tmp/$d"/*.png | tail -1 | sed "s/^/$d: /"
  python3 -I tests/gui/a4_probe.py "$k" "$tmp/$d"/*.png >/dev/null || res=1
done
[ -n "${A4_KEEP:-}" ] && mkdir -p "$A4_KEEP" && cp -R "$tmp/shrink" "$tmp/grow" "$tmp/zoom" "$tmp/fullscreen" "$tmp/out" "$A4_KEEP/"
inlive=$(grep -c '^live .* 1 t=' "$tmp/out"); all=$(grep -c '^live ' "$tmp/out")
echo "live frames: $all, inside AppKit's live resize: $inlive"
# the rate over the frames that follow another within 100 ms (the drags and the zoom, not the pauses)
grep '^live .* 1 t=' "$tmp/out" | awk '{n++; t=substr($8,3); if (p && t - p < 0.1) { sp += t - p; k++ } p = t; a+=$5; if ($5>m) m=$5}
  END { if (k > 0) printf "live-resize frames: %.1f per second while resizing; Lean side + compose to the swap: mean %.1f ms, max %.1f ms\n", k/sp, a/n, m }'
[ "$live" = off ] && exit $res
[ "$res" = 0 ] && [ "$inlive" -gt 0 ]
