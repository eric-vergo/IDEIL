#!/usr/bin/env bash
# F-A: GUI regressions for the QA6-A fixes that need the real raylib app (scripted input via
# scripts/gui-drive.sh, docs/QA-GUI.md), with pixel checks on the window shots.
#   tests/gui/qa6_a12_ctrl_b.txt  on nav.lean   Ctrl-B leaves no sidebar edge line (QA6-A12)
#   tests/gui/qa6_a01_glyphs.txt  on wide.lean  CJK / ₖ / Hangul typed and drawn (QA6-A01; the
#                                               shot is for the eye: exit 0 and the shot written)
# PASS: every script exits 0, every shot is written, and the pixel checks hold.
# Usage: bash scripts/gui-regress.sh [out-dir]   (default /tmp/ideil-gui-regress)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-regress: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-gui-regress}"
mkdir -p "$out"
fail=0

run() {  # run <script> <fixture>
  local res code
  res="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_REGRESS_TIMEOUT:-60}" \
    bash scripts/gui-drive.sh "tests/gui/$1" "tests/fixtures/$2")"; code=$?
  echo "$res"
  if [ "$code" -ne 0 ]; then echo "FAIL $1: exit code $code"; fail=1; fi
  if echo "$res" | grep -q "^shot missing"; then echo "FAIL $1: a shot is missing"; fail=1; fi
}

# QA6-A12: the sidebar's edge (Dark+ #474747) is the column with the most such pixels before
# Ctrl-B; afterwards that column must not carry the line any more
run qa6_a12_ctrl_b.txt nav.lean
if [ -f "$out/qa6_a12_start.png" ] && [ -f "$out/qa6_a12_nosidebar.png" ]; then
  read -r ex en <<<"$(python3 tests/gui/png_probe.py maxcol "$out/qa6_a12_start.png" 71 71 71)"
  after="$(python3 tests/gui/png_probe.py count "$out/qa6_a12_nosidebar.png" "$ex" 71 71 71)"
  echo "qa6_a12: edge column x=$ex had $en line pixels, after Ctrl-B $after"
  if [ "$en" -lt 200 ] || [ "$after" -gt 40 ]; then echo "FAIL qa6_a12: sidebar line left after Ctrl-B"; fail=1; fi
fi

run qa6_a01_glyphs.txt wide.lean

if [ $fail -eq 0 ]; then echo "gui-regress: PASS"; else echo "gui-regress: FAIL"; fi
exit $fail
