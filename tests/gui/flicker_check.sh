#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The resize-flicker check of the acceptance's locked tail: real drags of IDEiL's window edge on the
# display, recorded and measured (tests/gui/flicker_run.sh, tests/gui/flicker_measure.py), against the pass
# bar of docs/qa/round8/flicker/RESULT.md: not one affected frame (a text jump, a stretched frame, a pane
# edge off its place, a corner patch off its corner, content lost, a near-black strip along an edge, a
# weight shift: the frame a resize left on screen unlike the ordinary frame of that size).
#   bash tests/gui/flicker_check.sh <binary>     IDEiL's executable: a build, the test bundle's or one under
#                                                /tmp (`mac-drive.sh buildpath`); there is no default, and
#                                                the owner's dist/ product bundle is refused (copy it to
#                                                /tmp first)
#   bash tests/gui/flicker_check.sh --can-run    exit 0 when a display and the Screen Recording permission
#                                                are there; else print `flicker: SKIPPED (<why>)`, exit 3
#   bash tests/gui/flicker_check.sh --selftest   the binary guard: no argument, the main checkout's dist/
#                                                product, an installed app and a home-folder path refused
#                                                before anything runs; a build and a /tmp copy accepted;
#                                                and the window's placement on made-up displays
# The set: the six drag kinds (right edge, bottom edge, corner; 300 and 1500 points a second) twice with
# one Lean file and the side bar, once with a split, the panel and the side bar; the left and top edges
# and the other three corners once each (the window wanted at 600 400 and placed, for each drag, inside
# the visible frame of the display with room for the edge that moves); Window > Zoom chosen in the menu
# bar, out and back (AppKit's animated resize); then the control, two
# drags with IDEIL_GUI_LIVE=swap (live frames swapped as before the fix), of which at least one must be
# affected, or the instrument is not seeing what it should. Real input: it runs under the GUI lock
# (flicker_run.sh takes it) and drags only through the guarded `mac-drive.sh edgedrag`.
# Prints one line per recording and `flicker: PASS|FAIL (...)`; the recordings stay in the printed folder
# on a failure and are removed after a pass. Exit status: 0 pass, 1 fail, 3 skipped, 2 usage.
# Shell, not Lean: it drives the app and the recorder from outside, as flicker_run.sh does.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
cd "$root" || exit 2
# can_run: the display and the permission the recording needs, or the SKIPPED line and status 3.
can_run() {
  bash scripts/mac-drive.sh display 2>/dev/null | grep -q . || { echo "flicker: SKIPPED (no display)"; return 3; }
  local cap; cap="$(bash tests/tools/wincap/build.sh 2>/dev/null)" || { echo "flicker: SKIPPED (no swiftc for the recorder)"; return 3; }
  "$cap" --pid $$ --list >/dev/null 2>&1
  [ $? = 4 ] && { echo "flicker: SKIPPED (no Screen Recording permission for this terminal)"; return 3; }
  return 0
}
[ "${1:-}" = --can-run ] && { can_run; exit $?; }
# selftest: the guard below, on paths that must be refused (status 2, nothing run: none, the main
# checkout's dist/ product, installed apps, files elsewhere in the home folder) and paths it accepts.
selftest() {
  local t fails=0 o main; t="$(mktemp -d /tmp/ideil-flicker-guard.XXXXXX)"
  main="$(git -C "$root" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  mkdir -p "$t/IDEiL.app/Contents/MacOS" "$t/Applications/IDEiL.app/Contents/MacOS"
  : >"$t/IDEiL.app/Contents/MacOS/IDEiL"; : >"$t/Applications/IDEiL.app/Contents/MacOS/IDEiL"
  chmod +x "$t/IDEiL.app/Contents/MacOS/IDEiL" "$t/Applications/IDEiL.app/Contents/MacOS/IDEiL"
  for p in "" "${main:-$root}/dist/IDEiL.app/Contents/MacOS/IDEiL" "$t/Applications/IDEiL.app/Contents/MacOS/IDEiL" \
      "/Applications/IDEiL.app/Contents/MacOS/IDEiL" "$HOME/Desktop/IDEiL" "${main:-$root}/scripts/env.sh"; do
    o="$(bash "$0" "$p" 2>&1)"; st=$?
    if [ $st = 2 ] && printf '%s' "$o" | grep -q REFUSED; then echo "  refused as wanted: '${p}'"
    else echo "FAIL: '${p}' not refused (status $st): $o"; fails=$((fails+1)); fi
  done
  for p in "$t/IDEiL.app/Contents/MacOS/IDEiL" "$root/.lake/build/bin/ideil-gui"; do
    [ -e "$p" ] || continue
    if bash scripts/mac-drive.sh buildpath "$p" >/dev/null 2>&1; then echo "  accepted as wanted: $p"
    else echo "FAIL: $p refused"; fails=$((fails+1)); fi
  done
  rm -rf "$t"
  # the window's placement inside the display's visible frame (flicker_run.sh `place`)
  bash tests/gui/flicker_run.sh --selftest-place | sed 's/^/  /'; [ "${PIPESTATUS[0]}" = 0 ] || fails=$((fails+1))
  [ $fails = 0 ] && echo "flicker guard selftest: PASS" || { echo "flicker guard selftest: FAIL ($fails)"; return 1; }
}
[ "${1:-}" = --selftest ] && { selftest; exit $?; }
[ $# -ge 1 ] || { echo "flicker: REFUSED (name the binary: a build, the test bundle or a /tmp copy; no default)"; exit 2; }
bin="$(bash scripts/mac-drive.sh buildpath "$1" 2>&1)" || { echo "flicker: $bin"; exit 2; }
[ -x "$bin" ] || { echo "flicker: FAIL (no executable $bin)"; exit 1; }
can_run || exit 3
out="$(mktemp -d /tmp/ideil-flicker-check.XXXXXX)"
FLICKER_REPEAT=2 bash tests/gui/flicker_run.sh "$bin" "$out/fix" lean >"$out/run.log" 2>&1; r1=$?
bash tests/gui/flicker_run.sh "$bin" "$out/fix" full >>"$out/run.log" 2>&1; r2=$?
FLICKER_AT="600 400" bash tests/gui/flicker_run.sh "$bin" "$out/fix" lean l-fast:l:1500:-400,0,0,0 \
  t-slow:t:300:0,-250,0,0 tl-fast:tl:1500:-400,-250,0,0 tr-slow:tr:300:400,-250,0,0 bl-fast:bl:1500:-400,250,0,0 \
  zin:zoom:in zout:zoom:out >>"$out/run.log" 2>&1; r2=$((r2 | $?))
IDEIL_GUI_LIVE=swap bash tests/gui/flicker_run.sh "$bin" "$out/control" lean r-fast:r:1500:400,0,0,0 \
  br-slow:br:300:400,250,0,0 >>"$out/run.log" 2>&1; r3=$?
recs=("$out"/fix/*/*/ "$out"/control/*/*/)
printf '%s\n' "${recs[@]}" | xargs -P 8 -n 1 python3 -I tests/gui/flicker_measure.py >"$out/measure.log" 2>&1
sed 's/^/  /' "$out/measure.log"
python3 -I - "$out" "$r1$r2$r3" <<'PY'
import glob, json, os, sys
out, runs = sys.argv[1], sys.argv[2]
def affected(kind):
    got = {}
    for d in sorted(glob.glob(os.path.join(out, kind, "*", "*", ""))):
        try:
            got[d] = json.load(open(os.path.join(d, "flicker.json")))["summary"]["affected_frames"]
        except (OSError, ValueError, KeyError):
            got[d] = None
    return got
fix, ctl = affected("fix"), affected("control")
lost = [d for d, v in fix.items() if v is None]
bad = {d: v for d, v in fix.items() if v}
frames = sum(json.load(open(os.path.join(d, "flicker.json")))["summary"]["drag_frames"] for d in fix if fix[d] is not None)
seen = sum(1 for v in ctl.values() if v)
ok = runs == "000" and len(fix) >= 25 and not lost and not bad and seen >= 1
why = []
if runs != "000": why.append("a recording run failed")
if len(fix) < 25 or lost: why.append("%d of 25 drags measured" % (len(fix) - len(lost)))
if bad: why.append("affected: " + ", ".join("%s %d" % (os.path.relpath(d, out), v) for d, v in bad.items()))
if seen < 1: why.append("the control (IDEIL_GUI_LIVE=swap) showed no flicker: the instrument is blind")
print("flicker: %s (%d drags, %d frames, %d affected; control %d of %d drags affected)%s" % (
    "PASS" if ok else "FAIL", len(fix), frames, sum(v or 0 for v in fix.values()), seen, len(ctl),
    "" if ok else "; " + "; ".join(why)))
sys.exit(0 if ok else 1)
PY
st=$?
if [ $st = 0 ]; then rm -rf "$out"; else echo "flicker: recordings kept in $out"; fi
exit $st
