#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The display link's pace, through the app's own input: tests/parity/ideil/feel.sh's `wheel-stream` (a hidden
# background instance of the test build, 240 wheel notches posted into the window's own scroll input over the
# text of tests/fixtures/big5k.lean, under the machine-wide timing lock; then the app idles) with the frame
# trace on, read by scripts/trace-stats.py. What it measures is scheduling: when the app ended a frame's wait
# and when its present call returned, against the display link's ticks. A hidden window takes no drawable, so
# nothing of it is shown; the trace says per frame whether a drawable was acquired (`ftc` `d`: taken and its
# present queued) and, from the drawable's presented handler, whether and when it reached the screen (`ftp`); both
# counts are printed apart from the scheduling figures.
# First, whatever the load and the number of frames, the mode (a failure here is FAIL, never SKIP):
#   1. the display link paced the run (`ft-pace src=link`; c/ideil_gui_link.m) and ticked (`ftk` lines);
#   2. the same run with IDEIL_GUI_PACE=timer is paced by the timer (`ft-pace src=timer`) with no tick;
#   3. every frame of both runs says whether it acquired a drawable (`ftc` `d`), and on a hidden run (not watched,
#      PACE_HIDDEN=0 says otherwise) no frame acquired one and none reached the screen (`ftp`).
# Then the timing, when the run is comparable (else SKIP, exit 0, with a `NOT COMPARABLE:` line on stderr):
# the one-minute load average (the higher of the readings before and after) is at most half the core count N
# (or IDEIL_TIMING_MAX_LOAD when that is lower), and the link run has at least PACE_MIN_PAIRS frame pairs
# (default 100; healthy runs have 118 to 121). PASS when
#   4. while the view scrolled, the frame pairs were scheduled on tick: the second frame's present call
#      returned within the tick the first frame's wait ended on, and its own wait ended on the next tick
#      (the share of present calls one refresh apart is printed too). How many may miss depends on the load:
#        load <= N/4: at least PACE_MIN_SHARE percent on tick (default 98.9, the share one refresh apart of
#          the timer pace on the GL build);
#        N/4 < load <= N/2: at most PACE_BUSY_MISSES pairs off tick (default 2: the allowance covers late
#          frame starts under moderate load, while a defect that hits every frame still fails check 5);
#   5. those waits ended at their tick: the 95th percentile of the time from the tick to the wait's end is at
#      most a quarter of a refresh (a wait that ends later in the refresh delays the next frame's work);
#   6. the link stopped when nothing moved: at most 3 ticks after the last frame, then no tick for at least a
#      second while the app idled.
# Usage: bash tests/gui/pace_check.sh [out-dir]       (default a private folder, kept on failure)
#        bash tests/gui/pace_check.sh --classify <link.json> <timer.json> <load-before> <load-after> <cores>
#        bash tests/gui/pace_check.sh --selftest      (classification and trace retention, no app runs)
# Runners: scripts/qa.sh (stage `pace`, and `--selftest` in its stage `gate-selftest`), scripts/gate.sh.
# Exit status: 0 on PASS or SKIP, 1 on a failed check, 2 when the binary is missing.
# Shell, not Lean: it runs the built app as a black box through the feel runner and reads its trace.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
# classify <link.json> <timer.json> <l0> <l1> <ncpu>: the verdict on two runs' statistics (exit 0 PASS or SKIP)
classify() {
  python3 -I - "$@" "${PACE_MIN_SHARE:-98.9}" "${PACE_BUSY_MISSES:-2}" "${PACE_MIN_PAIRS:-100}" \
    "${IDEIL_TIMING_MAX_LOAD:-}" "${PACE_HIDDEN:-1}" <<'EOF'
import json, sys
j, t = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
l0, l1, ncpu = float(sys.argv[3]), float(sys.argv[4]), int(sys.argv[5])
least, busy, minpairs = float(sys.argv[6]), int(sys.argv[7]), int(sys.argv[8])
load = max(l0, l1)
max_load = ncpu / 2 if not sys.argv[9] else min(ncpu / 2, float(sys.argv[9]))
k, m, tk = j["link"], j["main_pacing"], t["link"]
hidden = sys.argv[10] != "0"  # the runs were hidden instances (not watched): no drawable, nothing shown


def drawn(r):
    """The drawable and screen counts of one run, as text; whether every frame carried the flag; and whether
    no frame acquired a drawable or reached the screen."""
    d, p = r.get("drawable") or {}, r.get("presented") or {}
    return ("drawable acquired on %s of %s frames, shown on screen %s" % (d.get("acquired"), d.get("frames"),
                                                                         p.get("shown")),
            bool(d.get("frames")) and d.get("unknown") == 0, d.get("acquired") == 0 and p.get("shown") == 0)


def report(checks):
    """Print each check; the number that failed."""
    for name, ok, got in checks:
        print("pace-check: %s %s (%s)" % ("ok  " if ok else "FAIL", name, got))
    return sum(1 for _, ok, _ in checks if not ok)


(dl, dl_ok, dl_none), (dt, dt_ok, dt_none) = drawn(j), drawn(t)
mode = [("the display link paced the run and ticked", k["source"] == "link" and bool(k["ticks"]),
         "%s, %s ticks" % (k["source"], k["ticks"])),
        ("IDEIL_GUI_PACE=timer: the timer paced the run, no tick", tk["source"] == "timer" and not tk["ticks"],
         "%s, %s ticks" % (tk["source"], tk["ticks"])),
        ("every frame says whether it acquired a drawable", dl_ok and dt_ok, "link: %s; timer: %s" % (dl, dt))]
if hidden:  # a hidden window acquires no drawable and shows nothing; a run that does was not the hidden one
    mode.append(("hidden: no frame acquired a drawable or reached the screen", dl_none and dt_none,
                 "link: %s; timer: %s" % (dl, dt)))
if report(mode):
    print("pace-check: FAIL (the pacing mode)")
    sys.exit(1)
print("pace-check: link run %s; timer run %s (the stamps below are when frames were scheduled and their "
      "present calls returned, not when they were shown)" % (dl, dt))
why = None
if load > max_load:
    why = "load %g / %g above %g" % (l0, l1, max_load)
elif (k["pairs"] or 0) < minpairs:
    why = "%s frame pairs, at least %d needed" % (k["pairs"], minpairs)
if why:
    print("pace-check: SKIP (not comparable: %s)" % why)
    print("NOT COMPARABLE: pace-check timing (%s)" % why, file=sys.stderr)
    sys.exit(0)
got = "%s %% of %s pairs, %s off tick" % (k["on_tick"], k["pairs"], k["off_tick"])
if load <= ncpu / 4:
    share = ("frames scheduled on tick while scrolling (%%) >= %g (load %g <= %g)" % (least, load, ncpu / 4),
             (k["on_tick"] or 0) >= least, got)
else:
    share = ("frames scheduled off tick while scrolling <= %d (load %g above %g)" % (busy, load, ncpu / 4),
             k["off_tick"] is not None and k["off_tick"] <= busy, got)
war = k["wait_after_refresh"]
bad = report([share,
              ("waits end at their tick: p95 of the time after it <= a quarter refresh (ms)",
               war.get("p95") is not None and war["p95"] <= 250 / j["refresh_hz"], war),
              ("at most 3 ticks after the last frame", k["ticks_after_last_frame"] <= 3, k["ticks_after_last_frame"]),
              ("no tick for a quiet second", (k["quiet_ms"] or 0) >= 1000, "%s ms" % k["quiet_ms"])])
print("pace-check: timer run: present calls one refresh apart %s %%, %s fps" % (
    t["main_pacing"].get("one_refresh"), t["main_pacing"].get("rate")))
print("pace-check: %s at %g Hz, %s fps while scrolling, present calls one refresh apart %s %%, load %s / %s" % (
    "PASS" if not bad else "FAIL", j["refresh_hz"], m.get("rate"), m.get("one_refresh"), l0, l1))
sys.exit(1 if bad else 0)
EOF
}

# trace_done <status> <path> <owned>: leave failed runs in their private per-run directory.
# On success (including a load skip) remove only an automatically allocated directory.
trace_done() {
  [ "$3" = 1 ] || return 0
  if [ "$1" = 0 ]; then
    rm -rf "$2"
  else
    echo "pace-check: retained private traces in $2" >&2
  fi
}

# selftest: the classifier on made-up statistics; each case's exit status and verdict line
selftest() {
  local d bad=0
  d="$(mktemp -d /tmp/ideil-pace-selftest.XXXXXX)" || return 1
  # stats <file> <source> <ticks> <pairs> <on_tick> <off_tick> <drawable-unknown> [<acquired> [<shown>]]
  stats() {
    python3 -I - "$@" <<'EOF'
import json, sys
f, src, ticks, pairs, on, off, unknown = sys.argv[1:8]
acq, shown = (int(x) for x in (sys.argv[8:] + ["0", "0"])[:2])
json.dump({"refresh_hz": 60.0, "main_pacing": {"rate": 60.0, "one_refresh": 100.0},
           "drawable": {"frames": 240, "acquired": acq, "not_acquired": 240 - int(unknown) - acq, "unknown": int(unknown)},
           "presented": {"frames": 240, "shown": shown, "not_shown": 240 - shown, "call_to_screen": {"n": shown}},
           "link": {"source": src, "ticks": int(ticks), "pairs": int(pairs), "on_tick": float(on) if on != "-" else None,
                    "off_tick": int(off) if off != "-" else None, "ticks_after_last_frame": 3 if int(ticks) else 0,
                    "quiet_ms": 2000.0 if int(ticks) else None,
                    "wait_after_refresh": {"n": 120, "median": 0.05, "p95": 0.2, "max": 0.3}}}, open(f, "w"))
EOF
  }
  stats "$d/link.json" link 400 120 100 0 0
  stats "$d/timer.json" timer 0 120 - - 0
  stats "$d/timer-only.json" timer 0 0 - - 0
  stats "$d/no-ticks.json" link 0 120 - - 0
  stats "$d/few.json" link 400 10 100 0 0
  stats "$d/no-flag.json" link 400 120 100 0 240
  stats "$d/late.json" link 400 120 80 24 0
  stats "$d/acquired.json" link 400 120 100 0 0 5
  stats "$d/shown.json" link 400 120 100 0 0 0 3
  # case <name> <want-exit> <want-line> <classify args...>
  case_() {
    local name="$1" want="$2" line="$3" out st; shift 3
    out="$(classify "$@" 2>&1)"; st=$?
    if [ "$st" != "$want" ] || ! printf '%s\n' "$out" | grep -q "$line"; then
      echo "pace-check selftest: FAIL $name (exit $st, want $want and \"$line\")"; printf '%s\n' "$out" | sed 's/^/    /'
      bad=1
    fi
  }
  case_ healthy 0 'pace-check: PASS' "$d/link.json" "$d/timer.json" 1 1 24
  case_ timer-only-idle 1 'FAIL (the pacing mode)' "$d/timer-only.json" "$d/timer.json" 0 0 24
  case_ timer-only-loaded 1 'FAIL (the pacing mode)' "$d/timer-only.json" "$d/timer.json" 20 20 24
  case_ link-without-ticks 1 'FAIL (the pacing mode)' "$d/no-ticks.json" "$d/timer.json" 1 1 24
  case_ timer-run-on-the-link 1 'FAIL (the pacing mode)' "$d/link.json" "$d/link.json" 1 1 24
  case_ no-drawable-flag 1 'FAIL (the pacing mode)' "$d/no-flag.json" "$d/timer.json" 1 1 24
  case_ loaded 0 'SKIP (not comparable: load' "$d/link.json" "$d/timer.json" 20 20 24
  case_ loaded-says-not-comparable 0 'NOT COMPARABLE: pace-check' "$d/link.json" "$d/timer.json" 20 20 24
  case_ few-pairs 0 'SKIP (not comparable: 10 frame pairs' "$d/few.json" "$d/timer.json" 1 1 24
  case_ off-tick 1 'pace-check: FAIL at' "$d/late.json" "$d/timer.json" 1 1 24
  # a hidden window acquires no drawable and shows no frame: a run that says otherwise measured something else
  case_ hidden-acquired 1 'FAIL (the pacing mode)' "$d/acquired.json" "$d/timer.json" 1 1 24
  case_ hidden-shown 1 'FAIL (the pacing mode)' "$d/shown.json" "$d/timer.json" 1 1 24
  PACE_HIDDEN=0 case_ watched-acquired 0 'pace-check: PASS' "$d/acquired.json" "$d/timer.json" 1 1 24
  # The classifier's failure status must survive the cleanup, along with both raw traces.
  mkdir -p "$d/run/timer" || { rm -rf "$d"; return 1; }
  echo frame >"$d/run/wheel-stream.trace"
  echo control >"$d/run/timer/wheel-stream.trace"
  # A fresh shell owns the home. A subshell shares its parent's PID and cannot release it.
  {
    declare -f trace_done classify
    cat <<'EOF'
source "$1/scripts/home-isolate.sh" || exit 2
printf '%s\n' "$HOME" >"$2/home"
trap 'trace_done "$?" "$2/run" 1; ideil_home_done' EXIT
classify "$2/late.json" "$2/timer.json" 1 1 24
EOF
  } | env -u IDEIL_REAL_HOME -u _IDEIL_HOME_MADE IDEIL_HOME_ROOT="$d" bash -s "$root" "$d" >"$d/result" 2>&1
  [ "$?" = 1 ] && grep -Fq "retained private traces in $d/run" "$d/result" &&
    grep -qx frame "$d/run/wheel-stream.trace" && grep -qx control "$d/run/timer/wheel-stream.trace" || bad=1
  case "$(cat "$d/home")" in
    "$d"/ideil-home.*) [ ! -e "$(cat "$d/home")" ] || bad=1 ;;
    *) bad=1 ;;
  esac
  trace_done 1 "$d/run" 0
  trace_done 0 "$d/run" 0
  [ -d "$d/run" ] || bad=1
  trace_done 0 "$d/run" 1
  [ ! -e "$d/run" ] || bad=1
  rm -rf "$d"
  if [ "$bad" = 0 ]; then echo "pace-check selftest: PASS"; return 0; fi
  echo "pace-check selftest: FAIL"; return 1
}

case "${1:-}" in
  --selftest) selftest; exit $? ;;
  --classify) shift; classify "$@"; exit $? ;;
esac
source "$root/scripts/crashpad-off.sh"  # no crash dumps from test children
source "$root/scripts/home-isolate.sh"  # HOME is a scratch directory, trust set
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "pace-check: SKIP (not macOS)"; exit 0; }
bin="$root/.lake/build/bin/ideil-gui"
[ -x "$bin" ] || { echo "pace-check: no $bin (lake build ideil-gui)"; exit 2; }
out="${1:-}"; own=0
[ -n "$out" ] || { out="$(mktemp -d /tmp/ideil-pace.XXXXXX)" || exit 2; own=1; }
trap 'trace_done "$?" "$out" "$own"; ideil_home_done' EXIT
# load: the one-minute load average.
load() { sysctl -n vm.loadavg | awk '{print $2}'; }
l0="$(load)"
# a watched run (scripts/watch.sh drive) shows the window: only a hidden one must acquire nothing
[ "${IDEIL_GUI_WATCH:-0}" = 1 ] && export PACE_HIDDEN=0
# the notches come at the display's rate: at 120 a second a faster display has ticks with nothing to draw. The trace
# names the rate, so on such a display the link run is made again with the notches one refresh apart
FEEL_BIN="$bin" FEEL_PKG="${FEEL_PKG:-pace-check}" bash tests/parity/ideil/feel.sh "$out" wheel-stream || exit 1
FEEL_STREAM_MS="$(python3 -I -c 'import json, sys; hz = json.load(open(sys.argv[1]))["refresh_hz"]
print("%.3f" % min(8.333, 1000 / hz))' "$out/wheel-stream.json")" || exit 1
export FEEL_STREAM_MS
[ "$FEEL_STREAM_MS" = 8.333 ] ||
  FEEL_BIN="$bin" FEEL_PKG="${FEEL_PKG:-pace-check}" bash tests/parity/ideil/feel.sh "$out" wheel-stream || exit 1
FEEL_BIN="$bin" FEEL_PKG="${FEEL_PKG:-pace-check}" FEEL_ENV="IDEIL_GUI_PACE=timer" \
  bash tests/parity/ideil/feel.sh "$out/timer" wheel-stream || exit 1
l1="$(load)"
classify "$out/wheel-stream.json" "$out/timer/wheel-stream.json" "$l0" "$l1" "$(sysctl -n hw.ncpu)"
