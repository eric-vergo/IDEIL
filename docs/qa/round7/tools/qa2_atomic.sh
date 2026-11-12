#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): settings files are written whole (B2 Q5). Runs qa2_atomic.txt (a palette toggle of the
# math preview, 150 times: each writes the settings file) on a background instance and
# kills it (SIGKILL, or SIGTERM every third round, which also writes the session) at a random moment; then
# checks the palette history (`commands`), the settings file (when written) and the session files: ending
# in a newline, every line whole.
#   qa2_atomic.sh [rounds] [file to open]       (defaults: 40, tests/fixtures/ok.lean copied)
# Output: one line per round and a summary; exit 1 when a file was found cut short.
# Shell, not Lean: it starts and kills the app from outside and reads the files it left.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/../../../.." && pwd)"
source "$root/scripts/crashpad-off.sh"
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
n="${1:-40}"; bin="${BIN:-$root/dist/IDEiL.app/Contents/MacOS/IDEiL}"
w=/tmp/qa2/atomic; mkdir -p "$w/cfg" "$w/sessions" "$w/files"
cp "$root/tests/fixtures/ok.lean" "$w/files/ok.lean"
bad=0; tmps=0
# check <file>: print "ok" when the file ends in a newline and every non-blank, non-comment line is key = value
check() {
  [ -s "$1" ] || { echo "empty"; return; }
  [ "$(tail -c 1 "$1" | od -An -c | tr -d ' ')" = '\n' ] || { echo "no final newline"; return; }
  if grep -v -E '^\s*(#.*)?$' "$1" | grep -q -v -E '^[A-Za-z0-9_.]+ *= *'; then echo "odd line"; return; fi
  echo ok
}
for i in $(seq 1 "$n"); do
  sig=9; [ $((i % 3)) = 0 ] && sig=15
  env IDEIL_GUI_BACKGROUND=1 IDEIL_CONFIG="$w/cfg/config" IDEIL_RECENT=off IDEIL_THEME=off \
    IDEIL_SESSION="$w/sessions" IDEIL_SCRATCH_HISTORY=off IDEIL_BLUEPRINT_CACHE="$w/bp" IDEIL_TRASH="$w/trash" \
    IDEIL_RECOVERY=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_ENGINE=off IDEIL_GUI_SCRIPT="$here/qa2_atomic.txt" \
    "$bin" "$w/files/ok.lean" >/dev/null 2>&1 &
  p=$!
  ms=$(( 1200 + RANDOM % 4000 ))
  perl -e "select(undef,undef,undef,$ms/1000)"
  kill -$sig $p 2>/dev/null; wait $p 2>/dev/null
  c="$(check "$w/cfg/config")"; [ -e "$w/cfg/config" ] || c="absent"
  # the palette history: whole lines of command names, at least one
  h=ok; [ -s "$w/cfg/commands" ] || h=empty
  [ "$h" = ok ] && { [ "$(tail -c 1 "$w/cfg/commands" | od -An -c | tr -d ' ')" = '\n' ] || h="no final newline"; }
  [ "$h" = ok ] && grep -q -v -E '^[A-Za-z]+$' "$w/cfg/commands" && h="odd line"
  s="ok"; for f in "$w"/sessions/*; do [ -f "$f" ] || continue; case "$f" in *.tmp) continue ;; esac
    r="$(check "$f")"; [ "$r" = ok ] || s="$(basename "$f"): $r"; done
  t=$(ls "$w/cfg" "$w/sessions" | grep -c '\.tmp$')
  { [ "$c" = ok ] || [ "$c" = absent ]; } && [ "$s" = ok ] && [ "$h" = ok ] || bad=$((bad + 1)); tmps=$((tmps + t))
  echo "round $i sig $sig after ${ms} ms: commands $h ($(wc -l <"$w/cfg/commands" | tr -d ' ') lines); config $c; sessions $s; leftover .tmp $t; $(grep -s -E 'mathPreview|errorLens' "$w/cfg/config" | tr '\n' ' ')"
done
echo "qa2_atomic: $n rounds, $bad with a cut file, $tmps leftover .tmp files"
[ "$bad" = 0 ]
