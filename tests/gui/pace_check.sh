#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The display link's pace, through the app's own input: tests/parity/ideil/feel.sh's `wheel-stream` (a hidden
# background instance of the test build, 240 wheel notches posted into the window's own scroll input over the
# text of tests/fixtures/big5k.lean, under the machine-wide timing lock; then the app idles) with the frame
# trace on, read by scripts/trace-stats.py. PASS when
#   1. the display link paced the frames (`ft-pace src=link`; c/ideil_gui_link.m);
#   2. while the view scrolled, the frame pairs were on refresh: the second frame presented in the refresh the
#      first frame's wait ended on, and its own wait ended on the next one (the share of presents one refresh
#      apart is printed: a present late in its refresh after one early in the last is a long interval but two
#      frames shown on consecutive refreshes). How many may miss depends on the one-minute load average (the
#      higher of the readings before and after), against the core count N:
#        load <= N/4: at least PACE_MIN_SHARE percent on refresh (default 98.9, the share one refresh apart of
#          the timer pace on the GL build);
#        N/4 < load <= N/2: at most PACE_BUSY_MISSES pairs off refresh (default 2: the allowance covers
#          late frame starts under moderate load, while a defect that hits every frame still fails check 3,
#          the wait-after-refresh bound); a run needs at least PACE_MIN_PAIRS frame pairs (default 100;
#          healthy runs have 118 to 121) or it is not comparable, with the count printed;
#        load > N/2: not comparable (SKIP);
#   3. those waits ended at their refresh: the 95th percentile of the time from the refresh to the wait's end
#      is at most a quarter of a refresh (a wait that ends later in the refresh delays the next frame's work);
#   4. the link stopped when nothing moved: at most 3 ticks after the last frame, then no tick for at least a
#      second while the app idled;
#   5. the switch: the same run with IDEIL_GUI_PACE=timer is paced by the timer (`ft-pace src=timer`, no tick),
#      and its share of presents one refresh apart is printed beside the link's.
# The run is not comparable (SKIP, exit 0) when the one-minute load average is above half the core count, or
# above IDEIL_TIMING_MAX_LOAD when that is set lower, before or after it.
# Usage: bash tests/gui/pace_check.sh [out-dir]       (default a temporary folder, removed at the end)
# Exit status: 0 on PASS or SKIP, 1 on a failed check, 2 when the binary is missing.
# Shell, not Lean: it runs the built app as a black box through the feel runner and reads its trace.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"  # no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory, trust set
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "pace-check: SKIP (not macOS)"; exit 0; }
bin="$root/.lake/build/bin/ideil-gui"
[ -x "$bin" ] || { echo "pace-check: no $bin (lake build ideil-gui)"; exit 2; }
out="${1:-}"; own=0
[ -n "$out" ] || { out="$(mktemp -d /tmp/ideil-pace.XXXXXX)"; own=1; }
trap '[ "$own" = 1 ] && rm -rf "$out"; ideil_home_done' EXIT
ncpu="$(sysctl -n hw.ncpu)"
max_load="$(awk -v n="$ncpu" -v m="${IDEIL_TIMING_MAX_LOAD:-$ncpu}" 'BEGIN { print (m < n / 2 ? m : n / 2) }')"
# load: the one-minute load average.
load() { sysctl -n vm.loadavg | awk '{print $2}'; }
l0="$(load)"
FEEL_BIN="$bin" FEEL_PKG="${FEEL_PKG:-pace-check}" bash tests/parity/ideil/feel.sh "$out" wheel-stream || exit 1
FEEL_BIN="$bin" FEEL_PKG="${FEEL_PKG:-pace-check}" FEEL_ENV="IDEIL_GUI_PACE=timer" \
  bash tests/parity/ideil/feel.sh "$out/timer" wheel-stream || exit 1
l1="$(load)"
if awk -v a="$l0" -v b="$l1" -v m="$max_load" 'BEGIN { exit !(a > m || b > m) }'; then
  echo "pace-check: SKIP (not comparable: load $l0 / $l1 above $max_load)"; exit 0
fi
python3 -I - "$out/wheel-stream.json" "${PACE_MIN_SHARE:-98.9}" "$l0" "$l1" "$out/timer/wheel-stream.json" \
  "$ncpu" "${PACE_BUSY_MISSES:-2}" "${PACE_MIN_PAIRS:-100}" <<'EOF'
import json, sys
j, least, t = json.load(open(sys.argv[1])), float(sys.argv[2]), json.load(open(sys.argv[5]))
load, ncpu, busy = max(float(sys.argv[3]), float(sys.argv[4])), int(sys.argv[6]), int(sys.argv[7])
minpairs = int(sys.argv[8])
k, m = j["link"], j["main_pacing"]
if (k["pairs"] or 0) < minpairs:
    print("pace-check: SKIP (not comparable: %s frame pairs, at least %d needed)" % (k["pairs"], minpairs))
    sys.exit(0)
got = "%s %% of %s pairs, %s off refresh" % (k["on_refresh"], k["pairs"], k["misses"])
if load <= ncpu / 4:
    share = ("frames on refresh while scrolling (%%) >= %g (load %g <= %g)" % (least, load, ncpu / 4),
             (k["on_refresh"] or 0) >= least, got)
else:
    share = ("frames off refresh while scrolling <= %d (load %g above %g)" % (busy, load, ncpu / 4),
             k["misses"] is not None and k["misses"] <= busy, got)
checks = [("the display link paced the frames", k["source"] == "link", k["source"]), share,
          ("waits end at their refresh: p95 of the time after it <= a quarter refresh (ms)",
           k["wait_after_refresh"].get("p95") is not None and k["wait_after_refresh"]["p95"] <= 250 / j["refresh_hz"],
           k["wait_after_refresh"]),
          ("at most 3 ticks after the last frame", k["ticks_after_last_frame"] <= 3, k["ticks_after_last_frame"]),
          ("no tick for a quiet second", (k["quiet_ms"] or 0) >= 1000, "%s ms" % k["quiet_ms"]),
          ("IDEIL_GUI_PACE=timer: the timer paced the frames, no tick", t["link"]["source"] == "timer" and
           not t["link"]["ticks"], "%s, %s ticks; presents one refresh apart %s %%, %s fps" % (
               t["link"]["source"], t["link"]["ticks"], t["main_pacing"].get("one_refresh"), t["main_pacing"].get("rate")))]
for name, ok, got in checks:
    print("pace-check: %s %s (%s)" % ("ok  " if ok else "FAIL", name, got))
bad = sum(1 for _, ok, _ in checks if not ok)
print("pace-check: %s at %g Hz, %s fps while scrolling, presents one refresh apart %s %%, load %s / %s" % (
    "PASS" if not bad else "FAIL", j["refresh_hz"], m.get("rate"), m.get("one_refresh"), sys.argv[3], sys.argv[4]))
sys.exit(1 if bad else 0)
EOF
