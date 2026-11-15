#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# GUI regressions for fixes that need the real raylib app (scripted input via
# scripts/gui-drive.sh, docs/QA-GUI.md), with pixel checks on the window shots.
#   tests/gui/qa6_a12_ctrl_b.txt  on nav.lean   Ctrl-B leaves no sidebar edge line
#   tests/gui/qa6_a01_glyphs.txt  on wide.lean  CJK / ₖ / Hangul typed and drawn (the
#                                               shot is for the eye: exit 0 and the shot written)
#   tests/gui/qa6_214_nhds.txt    on wide.lean  𝓝 𝔽 𝕜 𝒜 typed and drawn (shot for the eye)
#   tests/gui/qa7_403_modifiers.txt on wide.lean ᵏ ᵢ ᵀ ᵒᵈ ᵐᵒᵖ (U+1D00-1DBF) drawn (shot for the eye)
#   tests/gui/infoview_click.txt  on ok.lean    clicks on `▾ Tactic state` collapse it: the
#                                               goal rows' cells lose their ink
#   tests/gui/dialog_shot.txt     on ok.lean    the quit question in the shot, the chrome off and on: ink
#                                               in the dialog's box and in the status bar
#   tests/gui/v2_dark2026_mouse.txt on theme_sample.lean  Dark 2026's key roles in the editor, sidebar,
#                                               status band, palette and panel
# PASS: every script exits 0, every shot is written, and the pixel checks hold.
#   tests/gui/idle_cpu.sh         the idle GUI sleeps (a visible, frontmost window: under the GUI lock)
#   tests/gui/golden.sh           the golden images of the chrome's stable states
#   tests/gui/math_parity.sh      formulas of every path kind: LeAnTeX's pixels against stored shots of KaTeX in WebKit
# Round 6 X3 (docs/decisions/WP6-X3-parallel-tests.md): each check is a flow (the arms of `flow`) run by
# scripts/par.py on IDEIL_TEST_JOBS workers; the scripted ones are background instances
# (IDEIL_GUI_BACKGROUND=1: never active, off-screen) without the GUI lock; idle_cpu takes the lock
# itself (scripts/gui-lock.sh; re-entrant when the caller holds it); --no-idle leaves it out (a caller
# that runs it in its own locked tail). Round 6 W1: with the owner's watch toggle on for gui-regress or golden
# (scripts/watch.sh), those flows run one at a time on the display (scripts/watch.sh drive); a flow that
# fails watched runs once more hidden (`retried hidden`).
# Usage: bash scripts/gui-regress.sh [out-dir] [--update-goldens] [--serial] [--no-idle] [--flow NAME]
#   out-dir: default /tmp/ideil-gui-regress.<checkout name>; per-flow logs in <out-dir>/logs/<flow>.log
#   --update-goldens: rewrite tests/gui/golden/*.png from this run (review them before committing)
#   --serial: one flow at a time; --flow NAME: run that flow here and print its lines
# Environment: GUI_REGRESS_TIMEOUT (seconds per script), GUI_REGRESS_UPDATE_GOLDENS=1 (as the flag),
# IDEIL_TEST_JOBS (workers).
# Exit status: 0 on PASS or SKIP (not macOS), 1 when a script, shot or pixel check failed (each failed
# flow named with its log), 2 when the repository cannot be entered or on a bad argument.
# Shell, not Lean: it drives the built app from outside through gui-drive.sh and calls the Python
# pixel probes, as a black-box regression run.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-regress: SKIP (not macOS)"; exit 0; }
out=""; serial=0; one=""; idle=1
while [ $# -gt 0 ]; do
  case "$1" in
    --update-goldens) GUI_REGRESS_UPDATE_GOLDENS=1 ;;
    --serial) serial=1 ;;
    --no-idle) idle=0 ;;
    --flow) one="$2"; shift ;;
    -*) echo "gui-regress: unknown option $1" >&2; exit 2 ;;
    *) out="$1" ;;
  esac
  shift
done
out="${out:-/tmp/ideil-gui-regress.$(basename "$root")}"
mkdir -p "$out"
fail=0

# round 6 T0: a probe that crashes or prints nothing is a FAIL (on a 1x display before T0 the infoview probe's
# rectangle fell outside the shot and the comparison errored into a pass)
isnum() { local v; for v in "$@"; do case "$v" in ''|*[!0-9]*) return 1;; esac; done; }
run() {  # run <script> <fixture>   (RUN_ENV: extra "K=V" settings for the app)
  local res code
  res="$(GUI_DRIVE_ENV="${RUN_ENV:-}" GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_REGRESS_TIMEOUT:-60}" \
    bash scripts/gui-drive.sh "tests/gui/$1" "tests/fixtures/$2")"; code=$?
  echo "$res"
  if [ "$code" -ne 0 ]; then echo "FAIL $1: exit code $code"; fail=1; fi
  if echo "$res" | grep -q "^shot missing"; then echo "FAIL $1: a shot is missing"; fail=1; fi
}

# flow <name>: one check in this process; prints its lines and exits 1 when it failed.
flow() {
case "$1" in
qa6_a12)  # QA6-A12: Ctrl-B leaves no sidebar edge line
# QA6-A12: the sidebar's edge (`chrome.borderLine`: round 5 V2 Dark 2026 #2A2B2C, Dark+ #474747
# before) is the column with the most such pixels before Ctrl-B; afterwards that column must not
# carry the line any more
run qa6_a12_ctrl_b.txt nav.lean
if [ -f "$out/qa6_a12_start.png" ] && [ -f "$out/qa6_a12_nosidebar.png" ]; then
  # round 5 V3: right of the activity bar card (its own border is the same colour): from x 112 px
  read -r ex en <<<"$(python3 tests/gui/png_probe.py maxcol "$out/qa6_a12_start.png" 42 43 44 112)"
  after="$(python3 tests/gui/png_probe.py count "$out/qa6_a12_nosidebar.png" "$ex" 42 43 44)"
  echo "qa6_a12: edge column x=$ex had $en line pixels, after Ctrl-B $after"
  if ! isnum "$en" "$after"; then echo "FAIL qa6_a12: the pixel probe gave no number"; fail=1
  elif [ "$en" -lt 200 ] || [ "$after" -gt 40 ]; then echo "FAIL qa6_a12: sidebar line left after Ctrl-B"; fail=1; fi
fi
;;
# TX4 begin
math_parity)  # formulas of every path kind, LeAnTeX against stored shots of KaTeX in WebKit, at 1x and 2x
bash tests/gui/math_parity.sh "$out/math_parity" || fail=1
;;
# TX4 end
qa6_a01)  # QA6-A01: CJK / subscripts / Hangul drawn (shot for the eye)
run qa6_a01_glyphs.txt wide.lean
;;
qa6_214)  # F-3 (QA6-214): math alphanumerics (shot for the eye)
# F-3 (QA6-214): 𝓝 and the other math alphanumerics from STIX Two Math (shot for the eye)
run qa6_214_nhds.txt wide.lean
;;
qa7_403)  # QA7-403: modifier letters (shot for the eye)
# final fix round (QA7-403): the modifier letters from Courier New (shot for the eye)
run qa7_403_modifiers.txt wide.lean
;;
infoview_click)  # U11: a click on Tactic state collapses the goals
# U11: at 100x30 cells the goal rows are cells 61-99 x 4-12 of the infoview (WP3-U9: one row below the
# command bar); a click on the Tactic state row (64, 2) collapses them: text there before, none after.
# Round 5 V3: the composed layout puts the infoview's body (cells 60-99 from row 2) in its tile at
# x 486, y 65 (points; the side bar 28 cells, the editor card from 252): the probe is the points
# 490-740 x 103-281 (rows 4-13, inside the card's border)
RUN_ENV="IDEIL_INFOVIEW_AUTO=off" run infoview_click.txt ok.lean
if [ -f "$out/infoview_click_open.png" ] && [ -f "$out/infoview_click_collapsed.png" ]; then
  before="$(python3 tests/gui/png_probe.py inkpt "$out/infoview_click_open.png" 0 490 103 740 281)"
  after="$(python3 tests/gui/png_probe.py inkpt "$out/infoview_click_collapsed.png" 0 490 103 740 281)"
  echo "infoview_click: goal-row ink $before before the click, $after after"
  if ! isnum "$before" "$after"; then echo "FAIL infoview_click: the pixel probe gave no number"; fail=1
  elif [ "$before" -lt 1000 ] || [ "$after" -gt 50 ]; then echo "FAIL infoview_click: the click did not collapse Tactic state"; fail=1; fi
fi
;;
# FX13 begin
dialog_shot)  # a dialog and the status bar in the window's shot, with the VS Code chrome off and on
for ch in off on; do
  w="$(mktemp -d /tmp/ideil-dialog-shot.XXXXXX)"
  res="$(GUI_DRIVE_ENV="IDEIL_CHROME=$ch" GUI_DRIVE_OUT="$out/dialog_shot_$ch" GUI_DRIVE_WORK="$w" \
    GUI_DRIVE_TIMEOUT="${GUI_REGRESS_TIMEOUT:-60}" bash scripts/gui-drive.sh tests/gui/dialog_shot.txt tests/fixtures/ok.lean)"
  code=$?; echo "$res"
  if [ "$code" -ne 0 ]; then echo "FAIL dialog_shot ($ch): exit code $code"; fail=1; rm -rf "$w"; continue; fi
  set -- $(sed -n "s/^probe target dialog"$'\t'"//p" "$w/gui.log" | head -1)
  png="$out/dialog_shot_$ch/dialog_shot.png"
  if [ $# != 4 ] || [ ! -s "$png" ]; then echo "FAIL dialog_shot ($ch): no dialog target or no shot"; fail=1; rm -rf "$w"; continue; fi
  id="$(python3 tests/gui/png_probe.py inkpt "$png" 1440 "$1" "$2" $(($1 + $3)) $(($2 + $4)))"
  is="$(python3 tests/gui/png_probe.py inkpt "$png" 1440 0 878 1440 900)"
  echo "dialog_shot ($ch): dialog box ink $id, status bar ink $is"
  if ! isnum "$id" "$is" || [ "$id" -lt 2000 ] || [ "$is" -lt 1000 ]; then
    echo "FAIL dialog_shot ($ch): the dialog or the status bar is missing from the shot"; fail=1
  fi
  rm -rf "$w"
done
;;
# FX13 end
v2_dark2026)  # round 5 V2: Dark 2026's key roles
# Round 5 V2: Dark 2026, the GUI default (tests/gui/v2_dark2026_mouse.txt on theme_sample.lean, chrome
# on): per mille of the pixels near a role's colour (`nearpt`). Round 5 V3: the window is 1200 x 800
# points and the rectangles are points of the composed layout: the editor background #121314 right
# of the text, the side bar card #191A1B under the tree, the status area (the shell #191A1B), line 6's
# `def` (text x 291, row 6 at y 177: keyword #FF7B72 ink, no Dark+ #569CD6), the palette's rows
# #202122 under its selected first row #297AA0 (the widget at x 300-900, its rows from y 68), the
# Problems tab's pill #2C2D2E (`list.inactiveSelectionBackground`) in the panel header (V3 dropped
# V2's `panel-edge`: VS Code 1.145.2's panel has no accent edge)
RUN_ENV="IDEIL_CHROME=on" run v2_dark2026_mouse.txt theme_sample.lean
if [ -f "$out/v2_editor.png" ] && [ -f "$out/v2_palette.png" ]; then
  # v2near <png> <winW> <x0> <y0> <x1> <y1> <r> <g> <b> <tol>: print the share (per thousand) of the
  # pixels in a rectangle (window points; the window is <winW> points wide) within <tol> of the
  # colour, through tests/gui/png_probe.py nearpt.
  v2near() { python3 tests/gui/png_probe.py nearpt "$@"; }
  v2fail=0
  v2check() {  # v2check <name> <value> <op> <limit>
    echo "v2_dark2026: $1 = $2 (want $3 $4)"
    if ! isnum "$2" || ! [ "$2" "-$3" "$4" ]; then v2fail=1; fi
  }
  v2check editor-bg "$(v2near "$out/v2_editor.png" 1200 800 420 1150 700 18 19 20 2)" ge 900
  v2check sidebar-bg "$(v2near "$out/v2_editor.png" 1200 60 560 230 620 25 26 27 2)" ge 900
  v2check status-band "$(v2near "$out/v2_editor.png" 1200 0 774 1200 800 25 26 27 2)" ge 700
  v2check keyword-ink "$(v2near "$out/v2_editor.png" 1200 290 177 314 195 255 123 114 24)" ge 30
  v2check darkplus-keyword "$(v2near "$out/v2_editor.png" 1200 290 177 314 195 86 156 214 24)" le 5
  v2check palette-bg "$(v2near "$out/v2_palette.png" 1200 320 96 880 300 32 33 34 2)" ge 800
  v2check palette-sel "$(v2near "$out/v2_palette.png" 1200 320 70 880 88 41 122 160 2)" ge 700
  v2check panel-pill "$(v2near "$out/v2_panel.png" 1200 250 380 800 790 44 45 46 2)" ge 3
  if [ $v2fail -ne 0 ]; then echo "FAIL v2_dark2026: a Dark 2026 role has the wrong colour"; fail=1; fi
fi
;;
idle_cpu)  # F-2 (QA6-207): the idle GUI sleeps (< 3 % CPU over 10 s on ok.lean); a visible frontmost window, so under the GUI lock
if ! bash scripts/gui-lock.sh run --why "gui-regress idle_cpu ($root)" bash tests/gui/idle_cpu.sh; then echo "FAIL idle_cpu"; fail=1; fi
;;
golden)  # WP5-T1b: the golden images of the chrome's stable states (tests/gui/golden.sh; `--update-goldens` rewrites them)
if ! bash tests/gui/golden.sh "$out/golden" ${GUI_REGRESS_UPDATE_GOLDENS:+--update-goldens}; then echo "FAIL golden images"; fail=1; fi
;;
*) echo "gui-regress: no flow $1"; exit 2 ;;
esac
exit $fail
}

if [ -n "$one" ]; then flow "$one"; fi
# the GUI and the pictures it shows from the build folder (the Welcome mark, the drawn file icons)
lake build ideil-gui ideil-art-logo ideil-art-icons >/dev/null || { echo "gui-regress: FAIL (build)"; exit 1; }
export GUI_DRIVE_NOBUILD=1
all="golden v2_dark2026 qa6_a12 qa6_a01 qa6_214 qa7_403 infoview_click math_parity dialog_shot"; [ "$idle" = 1 ] && all="$all idle_cpu"
logs="$out/logs"; rm -rf "$logs"; mkdir -p "$logs"; jobs="$logs/jobs.tsv"; : >"$jobs"
for f in $all; do printf '%s\tbash scripts/gui-regress.sh %q --flow %s%s\n' "$f" "$out" "$f" "${GUI_REGRESS_UPDATE_GOLDENS:+ --update-goldens}" >>"$jobs"; done
par=(python3 -I scripts/par.py --logs "$logs" --title gui-regress --print-logs); [ "$serial" = 1 ] && par+=(--serial)
wsel=""; [ "$serial" = 0 ] && wsel="$(bash scripts/watch.sh want gui-regress)"  # round 6 W1: the owner's watch toggle
if [ -n "$wsel" ]; then bash scripts/watch.sh drive "$wsel" -- "${par[@]}" "$jobs" || fail=1; else "${par[@]}" "$jobs" || fail=1; fi
if [ $fail = 1 ] && [ "$serial" = 0 ]; then  # a flow that failed in parallel: once more, alone
  fail=0
  for f in $all; do
    [ "$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")" = ok ] && continue
    cp "$logs/$f.log" "$logs/$f.log.first"
    if bash scripts/gui-regress.sh "$out" --flow "$f" ${GUI_REGRESS_UPDATE_GOLDENS:+--update-goldens} >"$logs/$f.log" 2>&1; then
      w1=alone; [ -n "$wsel" ] && grep -q "^$f	" "$logs/watch-summary.tsv" 2>/dev/null && w1=hidden  # round 6 W1
      how="failed in parallel"; [ "$w1" = hidden ] && how="failed while watched"
      sed -i '' "s/^$f	[^	]*	/$f	ok	/" "$logs/summary.tsv"; echo "gui-regress: retried $w1: $f ($how, log $logs/$f.log.first; passed $w1)"
    else fail=1; fi
  done
fi
if [ $fail -eq 0 ]; then echo "gui-regress: PASS"; else
  for f in $all; do [ "$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")" = ok ] || echo "gui-regress: FAIL ($f; log $logs/$f.log)"; done
  echo "gui-regress: FAIL"; fi
exit $fail
