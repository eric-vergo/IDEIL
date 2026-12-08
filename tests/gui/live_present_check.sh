#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# How live frames reach the screen, checked on hidden instances (IDEIL_GUI_BACKGROUND=1: never active,
# off-screen; no lock): an in-process corner drag (`drag` line of IDEIL_GUI_INJECT, c/ideil_gui_inject3.m)
# runs AppKit's live resize, and IDEIL_GUI_LIVE_LOG=1 says how each live frame was presented.
#   1. the default: every live frame inside the live resize is presented as the live layer's contents in
#      the window's resize transaction (`p=layer`, c/ideil_gui_livelayer.m), none swapped; the window
#      took the drag's size; after the drag the layer is dropped (`live layer dropped`), so the loop's
#      own frames show again;
#   2. the control, IDEIL_GUI_LIVE=swap: every live frame swapped (`p=swap`), no layer;
#   3. a window zoom performed from the main run loop (`zoomq`: where AppKit performs a menu item chosen
#      through Accessibility, Window > Zoom, mostly while the loop waits idle): AppKit's animated resize
#      draws live frames presented as the layer's contents, as in a drag, and the layer is dropped after.
# Each case needs at least one live frame inside the live resize, every one presented as the case says,
# the window at its final size and the layer dropped (or none): how many frames an animation of a fixed
# length presents depends on the machine's load, so their number is no check.
# What the screen shows is measured on the display by tests/gui/flicker_check.sh (the acceptance's
# locked tail); this is the part that runs anywhere.
#   bash tests/gui/live_present_check.sh [<binary>]   (default .lake/build/bin/ideil-gui)
#   bash tests/gui/live_present_check.sh --rejudge <log>   (the verdict of this rule on the summary lines a run
#                                                           printed, `live-present <case>: …`)
# Exit status: 0 when both cases hold; 1 otherwise.
# Shell, not Lean: it launches the built app and reads its log, as tests/gui/live_resize_check.sh does.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
cd "$root" || exit 1
source scripts/home-isolate.sh
# judge: the verdict of one case from its numbers (the rule above), shared by a run and --rejudge
judge='
def judge(want, frames, presented, sized, dropped):
    """Whether a case holds: a live frame, each presented as `want`, the final size, the layer dropped."""
    return frames >= 1 and presented == [want] and sized and dropped
'
if [ "${1:-}" = "--rejudge" ]; then
  python3 -I -c "$judge"'
import re, sys
bad = []
for line in open(sys.argv[1], errors="replace"):
    m = re.match(r"live-present (\w+): \w+ \((\d+) live frames in the live resize, presented (\S+); window (\d+)x(\d+) -> (\d+)x(\d+); layer (.*)\)", line)
    if not m:
        continue
    name, n, got, w0, h0, w1, h1, layer = m.groups()
    want = "p=swap" if name == "swap" else "p=layer"
    w0, h0, w1, h1 = map(int, (w0, h0, w1, h1))
    sized = (w1, h1) != (w0, h0) if name == "zoom" else (w1, h1) == (w0 + 60, h0 + 40)
    dropped = layer == ("none" if want == "p=swap" else "dropped after the resize")
    ok = judge(want, int(n), got.split("/") if got != "-" else [], sized, dropped)
    print("live-present %s: %s (rejudged)" % (name, "OK" if ok else "FAIL"))
    bad += [] if ok else [name]
print("live-present: %s" % ("PASS" if not bad else "FAIL (%s)" % ", ".join(bad)))
sys.exit(1 if bad else 0)' "$2"
  exit $?
fi
bin="${1:-.lake/build/bin/ideil-gui}"
tmp="$(mktemp -d /tmp/ideil-live-present.XXXXXX)"; pid=""
# stop: end the instance this script started (by its pid).
stop() { [ -n "$pid" ] && { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }; pid=""; }
trap 'stop; rm -rf "$tmp"; ideil_home_done' EXIT
cp Ideil/UI/Layout/Cells.lean "$tmp/Demo.lean"
res=0
# run <name> <IDEIL_GUI_LIVE value> [<inject line>]: one hidden instance, a corner drag 60 x 40 points
# outward (or the inject line); leaves its log in $tmp/<name>.out and the window's size before and
# after in $tmp/<name>.size
run() {
  local inj="$tmp/$1.inj" w h
  : >"$inj"
  IDEIL_GUI_BACKGROUND=1 IDEIL_GUI_INJECT="$inj" IDEIL_GUI_STDERR=1 IDEIL_GUI_LIVE_LOG=1 IDEIL_GUI_LIVE="$2" \
    IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_RECOVERY=off \
    IDEIL_ENGINE=off IDEIL_TRASH="$tmp/trash" IDEIL_BLUEPRINT_CACHE="$tmp/bp" \
    "$bin" "$tmp/Demo.lean" >"$tmp/$1.out" 2>&1 &
  pid=$!
  export IDEIL_PID=$pid
  for _ in $(seq 1 60); do bash scripts/mac-drive.sh window >/dev/null 2>&1 && break; sleep 0.5; done
  sleep 1
  read -r _ _ _ w h < <(bash scripts/mac-drive.sh window)
  echo "$w $h" >"$tmp/$1.size"
  echo "${3:-drag $((w - 2)) $((h - 2)) 60 40 10 30}" >>"$inj"
  sleep 2
  bash scripts/mac-drive.sh window | awk '{print $4, $5}' >>"$tmp/$1.size"
  stop
}
run layer on
run swap swap
run zoom on zoomq
python3 -I -c "$judge$(cat <<'PY'

import os, sys
tmp, bad = sys.argv[1], []
for name, want in (("layer", "p=layer"), ("swap", "p=swap"), ("zoom", "p=layer")):
    log = open(os.path.join(tmp, name + ".out"), errors="replace").read().splitlines()
    live = [l.split() for l in log if l.startswith("live ") and not l.startswith("live layer")]
    inside = [f for f in live if len(f) > 6 and f[6] == "1"]
    (w0, h0), (w1, h1) = (tuple(map(int, l.split())) for l in open(os.path.join(tmp, name + ".size")))
    got = sorted({f[-1] for f in inside})
    dropped = [i for i, l in enumerate(log) if l.startswith("live layer dropped")]
    last = max([i for i, l in enumerate(log) if l.startswith("live ") and not l.startswith("live layer")] or [-1])
    sized = (w1, h1) != (w0, h0) if name == "zoom" else (w1, h1) == (w0 + 60, h0 + 40)
    ok = judge(want, len(inside), got, sized,
               bool(dropped) and dropped[-1] > last if want == "p=layer" else not dropped)
    print("live-present %s: %s (%d live frames in the live resize, presented %s; window %dx%d -> %dx%d; layer %s)" % (
        name, "OK" if ok else "FAIL", len(inside), "/".join(got) or "-", w0, h0, w1, h1,
        "dropped after the resize" if dropped and dropped[-1] > last else "not dropped" if want == "p=layer" else "none"))
    bad += [] if ok else [name]
print("live-present: %s" % ("PASS" if not bad else "FAIL (%s)" % ", ".join(bad)))
sys.exit(1 if bad else 0)
PY
)" "$tmp" || res=1
exit $res
