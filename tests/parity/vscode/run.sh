#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# One measured session of the VS Code side of the parity harness, with every guard around it:
#   bash tests/parity/vscode/run.sh <session> [--runs N] [--project DIR] [--out DIR]
# Sessions (metrics.mjs): prepare, probe, launch (M4), feel (M1 M2 M3), large (M6), lean (M5 M7 M8
# M9 M10; --project an APFS copy of /tmp/rok6), load (M10 alone; same), pnt (M11 M12; --project a
# copy of /tmp/pnt7), hotexit (no measurement, no timing lock: VS Code's hot exit observed, hotexit.mjs),
# quitdialog (as hotexit: a quit while a modal dialog is open),
# scrollobs and smoothobs (observations of scrolling; no timing lock).
# Order of what it does:
#   1. crashpad-off, a scratch HOME (scripts/home-isolate.sh), the user's VS Code environment removed
#      (isolate.sh); refuses when the pinned copy is missing (run fetch.sh), HOME is the real one, or the
#      scratch folder or --out is inside the account's home;
#   2. vscode_guard.py snapshot of the installed VS Code, its data folders and processes;
#   3. the GUI lock (scripts/gui-lock.sh run: the copy's window is visible), and inside it (run.sh
#      --inner) for every measuring session (not prepare, probe) the machine-wide timing lock
#      /tmp/ideil-timing.lock (owner file "vscode-parity <pid> ..."; a lock older than 30 minutes whose owner
#      process is gone is removed), released on every exit; then the session (metrics.mjs);
#   5. vscode_guard.py compare with the session's lsof samples; Launch Services forgets the copy
#      (lsregister -u on its path only) and the dump is checked for it.
# Output: <out>/<session>.json (default out: <scratch>/results/<date>), the guard report on stdout.
# Exit status: 0 session and guard clean; 1 the guard found a change by the copy or the session
# failed; 2 bad usage or a missing copy; 75 a lock could not be taken.
# Shell, not Lean: it sequences locks, the environment and the guards around the Node driver.
source "$(dirname "${BASH_SOURCE[0]}")/../../../scripts/crashpad-off.sh" || exit 2
source "$(dirname "${BASH_SOURCE[0]}")/../../../scripts/home-isolate.sh" || exit 2
source "$(dirname "${BASH_SOURCE[0]}")/isolate.sh" || exit 2
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
inner=0
[ "${1:-}" = --inner ] && { inner=1; shift; }
session="${1:-}"; shift || true
[ -n "$session" ] || { echo "usage: run.sh <session> [--runs N] [--project DIR] [--out DIR]" >&2; exit 2; }
scratch="$VSCODE_SCRATCH"
ver="$(awk '$1 == "vscode_version" {print $2}' "$here/pins.txt")"
commit="$(awk '$1 == "vscode_commit" {print $2}' "$here/pins.txt")"
app="$scratch/app/VSCode-$ver.app"
[ -d "$app" ] || { echo "run: $app missing: bash tests/parity/vscode/fetch.sh" >&2; exit 2; }
exe="$app/Contents/MacOS/$(defaults read "$app/Contents/Info.plist" CFBundleExecutable)"
out="$scratch/results/$(date +%Y%m%d)"
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --out) out="$2"; shift 2 ;;
    *) args+=("$1"); shift ;;
  esac
done
vscode_outside_home "$out" --out || exit 2
mkdir -p "$out"
lock=/tmp/ideil-timing.lock
lsreg=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Takes the timing lock (retry every 10 s; a stale lock of a dead owner after 30 minutes goes).
take_lock() {
  local waited=0 opid age
  until mkdir "$lock" 2>/dev/null; do
    opid="$(awk '{print $2; exit}' "$lock/owner" 2>/dev/null || true)"
    age=$(( $(date +%s) - $(stat -f %m "$lock" 2>/dev/null || date +%s) ))
    if [ "$age" -gt 1800 ] && [ -n "$opid" ] && ! kill -0 "$opid" 2>/dev/null; then
      echo "run: removing a stale timing lock ($(cat "$lock/owner" 2>/dev/null))"; rm -rf "$lock"; continue
    fi
    [ $((waited % 60)) -eq 0 ] && echo "run: waiting for the timing lock: $(cat "$lock/owner" 2>/dev/null)"
    sleep 10; waited=$((waited + 10))
    [ "$waited" -gt 5400 ] && { echo "run: timing lock not free after $waited s" >&2; exit 75; }
  done
  echo "vscode-parity $$ $(date '+%F %T') vscode-$session" > "$lock/owner"
}

# Releases the timing lock if this run holds it.
drop_lock() {
  if [ "$(awk '{print $1, $2; exit}' "$lock/owner" 2>/dev/null)" = "vscode-parity $$" ]; then rm -rf "$lock"; fi
}

# Makes Launch Services forget the scratch copy and reports whether its path is still registered.
forget_copy() {
  "$lsreg" -u "$app" >/dev/null 2>&1 || true
  if "$lsreg" -dump 2>/dev/null | grep -q "$scratch/app/"; then
    echo "run: Launch Services still lists the copy's path (handler claims: none, its Info.plist has none)"
  else
    echo "run: Launch Services does not list the copy"
  fi
}

if [ "$inner" = 1 ]; then
  # Inside the GUI lock: the timing lock for measuring sessions, then the driver.
  case "$session" in prepare|probe|hotexit|quitdialog|scrollobs|smoothobs) ;; *) take_lock ;; esac
  trap 'drop_lock; ideil_home_done' EXIT
  trap 'drop_lock; exit 143' TERM INT
  node "$here/metrics.mjs" "$session" --exe "$exe" --scratch "$scratch" --out "$out" ${args[@]+"${args[@]}"}
  exit $?
fi
export VSCODE_GUARD_MARKERS="$commit,$scratch,VSCode-$ver.app"
: > "$out/lsof-hits.txt"
python3 -I "$here/vscode_guard.py" snapshot "$out/guard-before-$session.json"
bash "$root/scripts/gui-lock.sh" run --why "VS Code harness session $session (window visible)" \
  bash "$here/run.sh" --inner "$session" --out "$out" ${args[@]+"${args[@]}"}
rc=$?
echo "run: session $session exit $rc; results $out/$session.json"
sleep 15  # ReportCrash writes a crash report some seconds after the process ended
python3 -I "$here/vscode_guard.py" compare "$out/guard-before-$session.json" "$out/lsof-hits.txt"
grc=$?
forget_copy
[ "$rc" -eq 0 ] && [ "$grc" -eq 0 ] && exit 0
exit 1
