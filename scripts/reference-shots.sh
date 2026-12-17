#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
# The reference state for the chrome shots (the base of the golden images): ideil-gui on a fresh
# copy of tests/fixtures/review (folder argument,
# Review/Basic.lean open), Dark 2026 (IDEIL_THEME=off), engine off, the window 1440 x 900 points
# (the script's `resize 1440 900 pt`), under a mouse-only step script; prints the PNGs written.
# Usage: bash scripts/reference-shots.sh [script] [out-dir] or --selftest
#   End the script with quit. Use a file name without a folder for each shot.
#   script: default tests/gui/reference_chrome_mouse.txt; out-dir: default /tmp/ideil-reference-shots.<checkout name>
#   REFERENCE_SHOTS_ENV: extra "K=V ..." settings (e.g. IDEIL_WEB_TEST_URL=file://...).
#   IDEIL_GUI_SCALE=2 (2x on any display; REFERENCE_SHOTS_ENV=IDEIL_GUI_SCALE=1 overrides it).
#   REFERENCE_SHOTS_EMPTY=1: no folder and no file (the empty window: the Welcome tab).
# A background instance (IDEIL_GUI_BACKGROUND=1: never active, off-screen; no GUI lock needed);
# GUI_FOREGROUND=1: the visible, frontmost window (hold scripts/gui-lock.sh then).
# Exit status: 0 on success or SKIP (not macOS), 1 on build or collection failure, 2 when the repository
# cannot be entered.
# Shell, not Lean: it prepares a project copy and drives the built app from outside through
# gui-drive.sh.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
# collect_shots SCRIPT WORK OUT: accept only this launch's completed steps and private images.
collect_shots() {
  local script="$1" work="$2" out="$3" want got kw path
  [ -f "$script" ] && [ -f "$work/gui.log" ] && [ ! -e "$work/timeout" ] || return 1
  want="$(grep -cE '^[[:space:]]*expect[[:space:]]' "$script")"
  got="$(grep -c '^expect ok:' "$work/gui.log")"
  if [ -z "$want" ] || [ "$got" != "$want" ] || ! grep -qx 'ideil-gui script: final quit' "$work/gui.log"; then
    echo "reference-shots: FAIL (incomplete script, $got of $want expects)"
    return 1
  fi
  while read -r kw path; do
    [ "$kw" = shot ] || continue
    if [ ! -s "$work/shots/$path" ] || [ -L "$work/shots/$path" ]; then
      echo "shot missing: $out/$path"; return 1
    fi
    mv -f "$work/shots/$path" "$out/$path" || return 1
    echo "shot: $out/$path"
  done <"$script"
  echo "reference-shots: completed $(basename "$script") ($got expects)"
}

# A stale destination, missing completion or skipped expect must fail even when the process exited 0.
if [ "${1:-}" = --selftest ]; then
  work="$(mktemp -d "${TMPDIR:-/tmp}/reference-test.XXXXXX")" || exit 1
  trap 'rm -rf "$work"; ideil_home_done' EXIT
  mkdir "$work/shots" "$work/out" || exit 1
  printf 'expect dirty = true\nshot frame.png\nquit\n' >"$work/script"
  echo stale >"$work/out/frame.png"
  printf 'expect ok: dirty = true\nideil-gui script: final quit\n' >"$work/gui.log"
  collect_shots "$work/script" "$work" "$work/out" >/dev/null && exit 1
  echo fresh >"$work/shots/frame.png"
  echo 'expect ok: dirty = true' >"$work/gui.log"
  collect_shots "$work/script" "$work" "$work/out" >/dev/null && exit 1
  echo 'ideil-gui script: final quit' >"$work/gui.log"
  collect_shots "$work/script" "$work" "$work/out" >/dev/null && exit 1
  printf 'expect ok: dirty = true\nideil-gui script: final quit\n' >"$work/gui.log"
  touch "$work/timeout" || exit 1
  collect_shots "$work/script" "$work" "$work/out" >/dev/null && exit 1
  rm "$work/timeout" || exit 1
  collect_shots "$work/script" "$work" "$work/out" >/dev/null && grep -qx fresh "$work/out/frame.png" || exit 1
  echo "reference-shots: selftest PASS"
  exit 0
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
script="$(cd "$(dirname "${1:-$root/tests/gui/reference_chrome_mouse.txt}")" && pwd)/$(basename "${1:-$root/tests/gui/reference_chrome_mouse.txt}")"
out="${2:-/tmp/ideil-reference-shots.$(basename "$root")}"
mkdir -p "$out" || exit 1
out="$(cd "$out" && pwd)" || exit 1
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "reference-shots: SKIP (not macOS)"; exit 0; }
[ "${GUI_DRIVE_NOBUILD:-0}" = 1 ] || "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-gui >/dev/null || { echo "reference-shots: FAIL (build)"; exit 1; }
work="$(mktemp -d /tmp/ideil-reference-review.XXXXXX)" || exit 1
trap 'rm -rf "$work"; ideil_home_done' EXIT
mkdir "$work/shots" "$work/input" || exit 1
cp "$script" "$work/input/" || exit 1
script="$work/input/$(basename "$script")"
# The driver must write every requested image inside this run's private directory.
awk '$1 == "shot" && (NF < 2 || /\// || $2 == "." || $2 == "..") { exit 1 }' "$script" ||
  { echo "reference-shots: invalid shot name"; exit 1; }
cp -R tests/fixtures/review "$work/review" || exit 1
cfg="$work/ui.conf"
args=("$work/review" "$work/review/Review/Basic.lean")
[ "${REFERENCE_SHOTS_EMPTY:-0}" = 1 ] && args=()
# shellcheck disable=SC2086
bg=1; [ "${GUI_FOREGROUND:-0}" = 1 ] && bg=0
[ "${IDEIL_GUI_WATCH:-0}" = 1 ] && { bg=watch; script="$(bash "$root/scripts/watch.sh" pace "$script")"; }  # watched (scripts/watch.sh)
(cd "$work" && env IDEIL_GUI_BACKGROUND=$bg IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG="$cfg" IDEIL_THEME=off IDEIL_GIT=off IDEIL_CHROME=on \
  IDEIL_ENGINE=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_GUI_STDERR=1 \
  IDEIL_GUI_SCALE=2 ${REFERENCE_SHOTS_ENV:-} IDEIL_GUI_SCRIPT="$script" IDEIL_GUI_SHOT_DIR="$work/shots" \
  "$root/.lake/build/bin/ideil-gui" ${args[@]+"${args[@]}"} >"$work/gui.log" 2>&1) &
pid=$!
# the watchdog's output away from ours (as in gui-drive.sh: a caller's `$(…)` waited for its
# `sleep` to end, so every run took REFERENCE_SHOTS_TIMEOUT seconds), and its sleep killed with it
( sleep "${REFERENCE_SHOTS_TIMEOUT:-120}"; kill "$pid" 2>/dev/null && touch "$work/timeout" ) </dev/null >/dev/null 2>&1 &
dog=$!
wait "$pid"; code=$?
pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
[ -e "$work/timeout" ] && echo "reference-shots: timeout, killed"
grep -i "no target\|error\|expect failed" "$work/gui.log" | head -5
[ "$code" -eq 0 ] || exit "$code"
collect_shots "$script" "$work" "$out"
