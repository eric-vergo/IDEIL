#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Short presses on the real app: `n` taps of 1, 8, 16 and 30 ms on three kinds
# of target (a tree folder row: it expands / collapses; the Explorer activity item: the side bar
# hides / shows; a tab: the window title follows), each checked after the tap. The taps are
# in-process NSEvents (IDEIL_GUI_INJECT, c/ideil_gui_inject.m): AppKit's and GLFW's real event path
# into c/ideil_gui_mbtn.c, with nothing posted to the system (docs/QA-GUI.md "Safety").
#   bash tests/gui/mac_tap_check.sh <project dir> <folder> <fileA> <fileB> [n]
# (<folder>: a top-level folder near the tree's top whose first child row then shows / goes)
# Needs the GUI lock (/tmp/ideil-gui.lock) held by the caller. Prints the rates; exit 0 iff 100 %.
# Shell, not Lean: it launches the built app and drives it from outside as a black-box test.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
proj=$1 dir=$2 fa=$3 fb=$4 n=${5:-20}
child="$(ls -A "$proj/$dir" | sort -f | head -1)"
tmp="$(mktemp -d /tmp/ideil-tap.XXXXXX)"; inj="$tmp/inject"; : >"$inj"
# the instance can send no Apple Event at all (c/ideil_aeguard.c; docs/decisions/WP5-F3-shutdown-incident.md)
cc -Werror -dynamiclib -o "$tmp/aeguard.dylib" c/ideil_aeguard.c -framework CoreServices || exit 2
DYLD_INSERT_LIBRARIES="$tmp/aeguard.dylib" IDEIL_AEGUARD_LOG="$tmp/ae.log" IDEIL_GUI_INJECT="$inj" IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off \
  IDEIL_SCRATCH_HISTORY=off IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_RECOVERY=off IDEIL_ENGINE=off \
  .lake/build/bin/ideil-gui "$proj/$fa" "$proj/$fb" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; rm -rf "$tmp"' EXIT
export IDEIL_PID=$pid IDEIL_GUI_INJECT="$inj"
# D <verb> [args...]: run scripts/mac-drive.sh against the pinned test instance.
D() { bash scripts/mac-drive.sh "$@"; }
sleep 5; D activate
# title: print the name (title) of the app's first window through System Events.
title() { osascript -e "tell application \"System Events\" to get name of window 1 of (first process whose unix id is $pid)" 2>/dev/null; }
rows() { D targets | grep -c "^tree:$child "; }  # the folder's first child shown or not
# side: print how many side bar cards the targets file shows (card:sidebar), 0 or 1.
side() { D targets | grep -c '^card:sidebar'; }
# waitfor <command> <op> <value>: poll up to 2 s (40 x 50 ms) until `<command> <op> <value>` holds;
# returns 0 when it did, 1 on timeout.
waitfor() { local i; for i in $(seq 1 40); do [ "$($1)" "$2" "$3" ] && return 0; sleep 0.05; done; return 1; }
# waittitle <text>: poll up to 2 s until the window title contains <text>; 0 when it does, else 1.
waittitle() { local i; for i in $(seq 1 40); do [[ "$(title)" == *"$1"* ]] && return 0; sleep 0.05; done; return 1; }
total=0
for ms in 1 8 16 30; do
  ok=0
  for i in $(seq 1 "$n"); do
    r0=$(rows); D itap "tree:$dir" "$ms"; if waitfor rows != "$r0"; then ok=$((ok+1)); else echo "  miss: tree:$dir ($ms ms)"; fi; sleep 0.75
    s0=$(side); D itap activity:explorer "$ms"; if waitfor side != "$s0"; then ok=$((ok+1)); else echo "  miss: activity:explorer ($ms ms)"; fi; sleep 0.75
    [ "$(side)" = 1 ] || { D itap activity:explorer 120; sleep 1; }
    want=$([ $((i % 2)) = 1 ] && echo "$fa" || echo "$fb"); want="${want##*/}"
    D itap "tab:$want" "$ms"; if waittitle "$want"; then ok=$((ok+1)); else echo "  miss: tab:$want ($ms ms): title $(title)"; fi; sleep 0.75
  done
  echo "tap ${ms} ms: $ok of $((3 * n))"
  [ "$ok" = $((3 * n)) ] || total=1
done
D key q cmd >/dev/null 2>&1; sleep 1
if [ -s "$tmp/ae.log" ]; then echo "Apple Events the instance tried to send (refused):"; grep '^AE\|DENIED' "$tmp/ae.log"; fi
exit $total
