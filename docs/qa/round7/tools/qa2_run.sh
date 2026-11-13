#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): run one GUI step script on a background instance of a given IDEiL executable,
# with the QA isolation settings (own config, session, theme, cache and trash dirs; nothing of the
# user's read or written), the pixel chrome and git on, and every stderr line stamped with the
# milliseconds since the launch (so `expect ok` lines time the steps).
#   qa2_run.sh <name> <script> [app args…]
# Environment: BIN (default dist/IDEiL.app/Contents/MacOS/IDEiL of this checkout), QA2 (work root,
# default /tmp/qa2), TIMEOUT (seconds, default 600), ENV ("K=V …" more settings, last wins),
# KEEPCFG=1 keeps the run's config dir from an earlier run of the same name (session restore).
# Output: $QA2/runs/<name>/{gui.log,shots/,cfg/…}, the app's pid in pid and the caller's QA2_LAUNCH token in
# launch (written after pid: a reader that waits for its token reads this launch's pid); exit status: the app's (124
# on the timeout).
# Shell, not Lean: it starts the built app from outside and stamps its output (perl).
set -u
source "$(cd "$(dirname "$0")/../../../.." && pwd)/scripts/crashpad-off.sh"
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/../../../.." && pwd)"
name="$1"; script="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"; shift 2
QA2="${QA2:-/tmp/qa2}"; d="$QA2/runs/$name"
bin="${BIN:-$root/dist/IDEiL.app/Contents/MacOS/IDEiL}"
[ "${KEEPCFG:-0}" = 1 ] || rm -rf "$d"
mkdir -p "$d/shots" "$d/cfg" "$d/bpcache" "$d/trash"
export PATH="${ELAN_HOME:-$HOME/.elan}/bin:$PATH"
# start(): the app in the background with the isolation settings; its stderr stamped into gui.log,
# its pid in $d/pid, its exit status in $d/exit
start() {
  rm -f "$d/exit" "$d/pid" "$d/launch"
  { env IDEIL_GUI_BACKGROUND=1 IDEIL_CONFIG="$d/cfg/config" IDEIL_RECENT=off IDEIL_THEME=off \
      IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_BLUEPRINT_CACHE="$d/bpcache" IDEIL_TRASH="$d/trash" \
      IDEIL_RECOVERY=off IDEIL_CHROME=on IDEIL_GUI_NO_DIALOGS=1 IDEIL_GUI_STDERR=1 IDEIL_GUI_SCALE=2 \
      IDEIL_OPEN_URL="$root/docs/qa/round7/tools/qa2_openurl.sh" QA2_OPEN_LOG="$d/open.log" \
      IDEIL_GUI_SCRIPT="$script" IDEIL_GUI_SHOT_DIR="$d/shots" ${ENV:-} "$bin" "$@" 2>&1 &
    echo $! >"$d/pid"; echo "${QA2_LAUNCH:-}" >"$d/launch"; wait $!; echo $? >"$d/exit"; } \
    | perl -MTime::HiRes=time -ne 'BEGIN{$|=1;$t0=time} printf "%7d %s", (time-$t0)*1000, $_' >"$d/gui.log" &
}
start "$@"
job=$!
t0=$(date +%s); code=""
while kill -0 "$job" 2>/dev/null; do
  if [ $(( $(date +%s) - t0 )) -ge "${TIMEOUT:-600}" ]; then
    kill "$(cat "$d/pid")" 2>/dev/null; code=124; break
  fi
  sleep 1
done
wait "$job" 2>/dev/null
[ -n "$code" ] || code="$(cat "$d/exit" 2>/dev/null || echo 125)"
grep -E 'expect failed|uncaught|panic|PANIC' "$d/gui.log" | tail -5
fails=$(grep -c 'expect failed' "$d/gui.log"); oks=$(grep -c 'expect ok' "$d/gui.log")
echo "qa2_run $name: expects ok $oks, failed $fails, shots $(ls "$d/shots" | wc -l | tr -d ' '), log $d/gui.log"
exit "$code"
