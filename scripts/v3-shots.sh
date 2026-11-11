#!/usr/bin/env bash
# Round 5 V3: the reference state for the chrome shots (docs/decisions/WP5-V3-chrome.md, "Reference
# state"; T1 part 2's goldens): ideil-gui on a fresh copy of tests/fixtures/v3review (folder argument,
# Review/Basic.lean open), Dark 2026 (IDEIL_THEME=off), engine off, the window 1440 x 900 points
# (the script's `resize 1440 900 pt`), under a mouse-only step script; prints the PNGs written.
# Usage: bash scripts/v3-shots.sh [script] [out-dir]
#   script: default tests/gui/v3_reference_mouse.txt; out-dir: default /tmp/ideil-v3-shots
#   V3_SHOTS_ENV: extra "K=V ..." settings (e.g. IDEIL_WEB_TEST_URL=file://...).
#   Round 6 T0: IDEIL_GUI_SCALE=2 (2x on any display; V3_SHOTS_ENV=IDEIL_GUI_SCALE=1 overrides it).
#   V3_SHOTS_EMPTY=1: no folder and no file (the empty window: the Welcome tab).
# Take the GUI lock first (docs/PLAN-5.md): until mkdir /tmp/ideil-gui.lock ...; rmdir after.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
root="$(cd "$(dirname "$0")/.." && pwd)"
script="$(cd "$(dirname "${1:-$root/tests/gui/v3_reference_mouse.txt}")" && pwd)/$(basename "${1:-$root/tests/gui/v3_reference_mouse.txt}")"
out="${2:-/tmp/ideil-v3-shots}"
mkdir -p "$out"
cd "$root" || exit 2
export PATH="$HOME/.elan/bin:$PATH"
[ "$(uname -s)" = "Darwin" ] || { echo "v3-shots: SKIP (not macOS)"; exit 0; }
lake build ideil-gui >/dev/null || { echo "v3-shots: FAIL (build)"; exit 1; }
work="$(mktemp -d /tmp/ideil-v3-review.XXXXXX)"
cp -R tests/fixtures/v3review "$work/review"
cfg="$work/ui.conf"
args=("$work/review" "$work/review/Review/Basic.lean")
[ "${V3_SHOTS_EMPTY:-0}" = 1 ] && args=()
# shellcheck disable=SC2086
(cd "$work" && env IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG="$cfg" IDEIL_THEME=off IDEIL_GIT=off IDEIL_CHROME=on \
  IDEIL_ENGINE=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_GUI_STDERR=1 \
  IDEIL_GUI_SCRIPT="$script" IDEIL_GUI_SHOT_DIR="$out" IDEIL_GUI_SCALE=2 ${V3_SHOTS_ENV:-} \
  "$root/.lake/build/bin/ideil-gui" ${args[@]+"${args[@]}"} >"$work/gui.log" 2>&1) &
pid=$!
( sleep "${V3_SHOTS_TIMEOUT:-120}"; kill "$pid" 2>/dev/null && echo "v3-shots: timeout, killed" ) &
dog=$!
wait "$pid"; code=$?
kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
grep -i "no target\|error" "$work/gui.log" | head -5
while read -r kw path; do
  [ "$kw" = shot ] || continue
  if [ -s "$out/$path" ]; then echo "shot: $out/$path"; else echo "shot missing: $out/$path"; fi
done < <(sed -e 's/^[[:space:]]*//' "$script")
rm -rf "$work"
exit "$code"
