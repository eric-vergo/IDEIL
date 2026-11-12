#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The reference state for the chrome shots (the base of the golden images): ideil-gui on a fresh
# copy of tests/fixtures/v3review (folder argument,
# Review/Basic.lean open), Dark 2026 (IDEIL_THEME=off), engine off, the window 1440 x 900 points
# (the script's `resize 1440 900 pt`), under a mouse-only step script; prints the PNGs written.
# Usage: bash scripts/v3-shots.sh [script] [out-dir]
#   script: default tests/gui/v3_reference_mouse.txt; out-dir: default /tmp/ideil-v3-shots.<checkout name>
#   V3_SHOTS_ENV: extra "K=V ..." settings (e.g. IDEIL_WEB_TEST_URL=file://...).
#   IDEIL_GUI_SCALE=2 (2x on any display; V3_SHOTS_ENV=IDEIL_GUI_SCALE=1 overrides it).
#   V3_SHOTS_EMPTY=1: no folder and no file (the empty window: the Welcome tab).
# Round 6 X3: a background instance (IDEIL_GUI_BACKGROUND=1: never active, off-screen; no GUI lock needed);
# GUI_FOREGROUND=1: the visible, frontmost window (hold scripts/gui-lock.sh then).
# Exit status: 0 on success or SKIP (not macOS), 1 when the build fails, 2 when the repository
# cannot be entered.
# Shell, not Lean: it prepares a project copy and drives the built app from outside through
# gui-drive.sh.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
script="$(cd "$(dirname "${1:-$root/tests/gui/v3_reference_mouse.txt}")" && pwd)/$(basename "${1:-$root/tests/gui/v3_reference_mouse.txt}")"
out="${2:-/tmp/ideil-v3-shots.$(basename "$root")}"
mkdir -p "$out"
cd "$root" || exit 2
export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"
[ "$(uname -s)" = "Darwin" ] || { echo "v3-shots: SKIP (not macOS)"; exit 0; }
[ "${GUI_DRIVE_NOBUILD:-0}" = 1 ] || lake build ideil-gui >/dev/null || { echo "v3-shots: FAIL (build)"; exit 1; }
work="$(mktemp -d /tmp/ideil-v3-review.XXXXXX)"
cp -R tests/fixtures/v3review "$work/review"
cfg="$work/ui.conf"
args=("$work/review" "$work/review/Review/Basic.lean")
[ "${V3_SHOTS_EMPTY:-0}" = 1 ] && args=()
# shellcheck disable=SC2086
bg=1; [ "${GUI_FOREGROUND:-0}" = 1 ] && bg=0
[ "${IDEIL_GUI_WATCH:-0}" = 1 ] && { bg=watch; script="$(bash "$root/scripts/watch.sh" pace "$script")"; }  # round 6 W1: watched (scripts/watch.sh)
(cd "$work" && env IDEIL_GUI_BACKGROUND=$bg IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG="$cfg" IDEIL_THEME=off IDEIL_GIT=off IDEIL_CHROME=on \
  IDEIL_ENGINE=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_GUI_STDERR=1 \
  IDEIL_GUI_SCRIPT="$script" IDEIL_GUI_SHOT_DIR="$out" IDEIL_GUI_SCALE=2 ${V3_SHOTS_ENV:-} \
  "$root/.lake/build/bin/ideil-gui" ${args[@]+"${args[@]}"} >"$work/gui.log" 2>&1) &
pid=$!
# round 6 X3: the watchdog's output away from ours (as in gui-drive.sh: a caller's `$(…)` waited for its
# `sleep` to end, so every run took V3_SHOTS_TIMEOUT seconds), and its sleep killed with it
( sleep "${V3_SHOTS_TIMEOUT:-120}"; kill "$pid" 2>/dev/null && touch "$work/timeout" ) </dev/null >/dev/null 2>&1 &
dog=$!
wait "$pid"; code=$?
pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
[ -e "$work/timeout" ] && echo "v3-shots: timeout, killed"
grep -i "no target\|error" "$work/gui.log" | head -5
while read -r kw path; do
  [ "$kw" = shot ] || continue
  if [ -s "$out/$path" ]; then echo "shot: $out/$path"; else echo "shot missing: $out/$path"; fi
done < <(sed -e 's/^[[:space:]]*//' "$script")
rm -rf "$work"
exit "$code"
