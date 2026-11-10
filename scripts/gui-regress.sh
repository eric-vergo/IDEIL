#!/usr/bin/env bash
# F-A: GUI regressions for the QA6-A fixes that need the real raylib app (scripted input via
# scripts/gui-drive.sh, docs/QA-GUI.md), with pixel checks on the window shots.
#   tests/gui/qa6_a12_ctrl_b.txt  on nav.lean   Ctrl-B leaves no sidebar edge line (QA6-A12)
#   tests/gui/qa6_a01_glyphs.txt  on wide.lean  CJK / ₖ / Hangul typed and drawn (QA6-A01; the
#                                               shot is for the eye: exit 0 and the shot written)
#   tests/gui/qa6_214_nhds.txt    on wide.lean  𝓝 𝔽 𝕜 𝒜 typed and drawn (QA6-214; shot for the eye)
#   tests/gui/qa7_403_modifiers.txt on wide.lean ᵏ ᵢ ᵀ ᵒᵈ ᵐᵒᵖ (U+1D00-1DBF) drawn (QA7-403; shot for the eye)
#   tests/gui/infoview_click.txt  on ok.lean    clicks on `▾ Tactic state` collapse it (U11): the
#                                               goal rows' cells lose their ink
# PASS: every script exits 0, every shot is written, and the pixel checks hold.
# Usage: bash scripts/gui-regress.sh [out-dir]   (default /tmp/ideil-gui-regress)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-regress: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-gui-regress}"
mkdir -p "$out"
fail=0

run() {  # run <script> <fixture>   (RUN_ENV: extra "K=V" settings for the app)
  local res code
  res="$(GUI_DRIVE_ENV="${RUN_ENV:-}" GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_REGRESS_TIMEOUT:-60}" \
    bash scripts/gui-drive.sh "tests/gui/$1" "tests/fixtures/$2")"; code=$?
  echo "$res"
  if [ "$code" -ne 0 ]; then echo "FAIL $1: exit code $code"; fail=1; fi
  if echo "$res" | grep -q "^shot missing"; then echo "FAIL $1: a shot is missing"; fail=1; fi
}

# QA6-A12: the sidebar's edge (`chrome.borderLine`: round 5 V2 Dark 2026 #2A2B2C, Dark+ #474747
# before) is the column with the most such pixels before Ctrl-B; afterwards that column must not
# carry the line any more
run qa6_a12_ctrl_b.txt nav.lean
if [ -f "$out/qa6_a12_start.png" ] && [ -f "$out/qa6_a12_nosidebar.png" ]; then
  read -r ex en <<<"$(python3 tests/gui/png_probe.py maxcol "$out/qa6_a12_start.png" 42 43 44)"
  after="$(python3 tests/gui/png_probe.py count "$out/qa6_a12_nosidebar.png" "$ex" 42 43 44)"
  echo "qa6_a12: edge column x=$ex had $en line pixels, after Ctrl-B $after"
  if [ "$en" -lt 200 ] || [ "$after" -gt 40 ]; then echo "FAIL qa6_a12: sidebar line left after Ctrl-B"; fail=1; fi
fi

run qa6_a01_glyphs.txt wide.lean
# F-3 (QA6-214): 𝓝 and the other math alphanumerics from STIX Two Math (shot for the eye)
run qa6_214_nhds.txt wide.lean
# final fix round (QA7-403): the modifier letters from Courier New (shot for the eye)
run qa7_403_modifiers.txt wide.lean

# U11: at 100x30 the goal rows are cells 61-99 x 4-12 of the infoview (WP3-U9: one row below the
# command bar); a click on the Tactic state row (64, 2) collapses them: text there before, none after
RUN_ENV="IDEIL_INFOVIEW_AUTO=off" run infoview_click.txt ok.lean
if [ -f "$out/infoview_click_open.png" ] && [ -f "$out/infoview_click_collapsed.png" ]; then
  before="$(python3 tests/gui/png_probe.py ink "$out/infoview_click_open.png" 100 30 61 4 100 13)"
  after="$(python3 tests/gui/png_probe.py ink "$out/infoview_click_collapsed.png" 100 30 61 4 100 13)"
  echo "infoview_click: goal-row ink $before before the click, $after after"
  if [ "$before" -lt 1000 ] || [ "$after" -gt 50 ]; then echo "FAIL infoview_click: the click did not collapse Tactic state"; fail=1; fi
fi

# F-2 (QA6-207): the idle GUI sleeps (< 3 % CPU over 10 s on ok.lean)
if ! bash tests/gui/idle_cpu.sh 2>/dev/null; then echo "FAIL idle_cpu"; fail=1; fi

if [ $fail -eq 0 ]; then echo "gui-regress: PASS"; else echo "gui-regress: FAIL"; fi
exit $fail
