#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The traffic lights under the unified title bar take presses: in-process
# presses (IDEIL_GUI_INJECT, c/ideil_gui_inject.m; nothing posted to the system, docs/QA-GUI.md
# "Safety") on the yellow, green and red lights of a pinned test instance, checked through AX
# (AXMinimized, AXFullScreen, IDEiL's unsaved-changes dialog); then the same buttons pressed through
# AX (AXPress on the pinned pid's window buttons). Needs the GUI lock held by the caller.
#   bash tests/gui/mac_lights_check.sh <file.lean>
# The dialog is found through the named targets (`mac-drive.sh targets`), which the test build writes
# for an instance started with IDEIL_GUI_INJECT, as this one is.
# Environment: MAC_LIGHTS_PLANT=clean plants a run without unsaved changes (the dialog checks fail).
# Exit status: 0 when every check passed, else the number of failed checks; 2 when the helper
# library cannot be built.
# Shell, not Lean: it launches the built app and observes it from outside through System Events.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
tmp="$(mktemp -d /tmp/ideil-lights.XXXXXX)"; inj="$tmp/inject"; : >"$inj"; cp "$1" "$tmp/L.lean"
cc -Werror -dynamiclib -o "$tmp/aeguard.dylib" c/ideil_aeguard.c -framework CoreServices || exit 2
DYLD_INSERT_LIBRARIES="$tmp/aeguard.dylib" IDEIL_AEGUARD_LOG="$tmp/ae.log" IDEIL_GUI_INJECT="$inj" \
  IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_RECOVERY=off IDEIL_ENGINE=off .lake/build/bin/ideil-gui "$tmp/L.lean" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; rm -rf "$tmp"; ideil_home_done' EXIT
export IDEIL_PID=$pid IDEIL_GUI_INJECT="$inj"
# D <verb> [args...]: run scripts/mac-drive.sh against the pinned test instance.
D() { bash scripts/mac-drive.sh "$@"; }
# ax <attribute action>: run an AppleScript System Events action on the pinned process; prints its
# result (and its errors).
ax() { osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to $1" 2>&1; }
fails=0; ok() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (got '$2', want '$3')"; fails=$((fails+1)); fi; }
# The app's document window, by role rather than index: while a full-screen transition runs,
# System Events can list another window first, and `window 1` then named that one.
W='(first window whose subrole is "AXStandardWindow")'
# until_ax <attribute> <want> [secs]: poll the window's attribute every 0.25 s until it reads
# <want> (at most secs, default 10, so a loaded machine's slow animation is waited for, not
# guessed); prints the last value read.
until_ax() {
  local v="" i=0 n=$(( ${3:-10} * 4 ))
  while [ $i -lt $n ]; do
    v="$(ax "get value of attribute \"$1\" of $W")"; [ "$v" = "$2" ] && break
    sleep 0.25; i=$((i+1))
  done
  echo "$v"
}
# set_ax <attribute> <value>: set the window's attribute and wait until it reads so, setting it again
# every 2 s for at most 20 s (a set that arrives while a full-screen transition still animates is
# dropped by the window server); prints the last value read.
set_ax() {
  local v="" k=0
  while [ $k -lt 10 ]; do
    ax "set value of attribute \"$1\" of $W to $2" >/dev/null
    v="$(until_ax "$1" "$2" 2)"; [ "$v" = "$2" ] && break
    k=$((k+1))
  done
  echo "$v"
}
# until_targets <regex> [secs]: poll `mac-drive.sh targets` until a line matches; prints the count.
until_targets() {
  local c=0 i=0 n=$(( ${2:-10} * 4 ))
  while [ $i -lt $n ]; do
    c="$(D targets | grep -c "$1")"; [ "$c" -ge 1 ] && break
    sleep 0.25; i=$((i+1))
  done
  echo "$c"
}
# until_gone [secs]: wait until the pinned process ended; prints alive or gone.
until_gone() {
  local i=0 n=$(( ${1:-10} * 4 ))
  while [ $i -lt $n ] && kill -0 $pid 2>/dev/null; do sleep 0.25; i=$((i+1)); done
  kill -0 $pid 2>/dev/null && echo alive || echo gone
}
until_ax AXMinimized false 20 >/dev/null; D activate
tap() { echo "tap $1 16 30 1" >>"$inj"; }  # the lights' centres: 17, 40, 63 (16 down)
tap 40; ok "yellow light minimises" "$(until_ax AXMinimized true)" true
set_ax AXMinimized false >/dev/null; D activate
tap 63; ok "green light enters full screen" "$(until_ax AXFullScreen true)" true
ok "back from full screen" "$(set_ax AXFullScreen false)" false
# MAC_LIGHTS_PLANT=clean leaves the file unchanged: no dialog can come, so the two dialog checks
# and the Discard check must fail (the proof that they look at the dialog).
D activate; [ "${MAC_LIGHTS_PLANT:-}" = clean ] || D type x; sleep 0.5
tap 17; ok "red light with unsaved changes: IDEiL's dialog" "$(until_targets '^dialog.button:Discard')" 1
D key Esc; sleep 0.5
ok "the dialog's Cancel / Esc keeps the window" "$(kill -0 $pid 2>/dev/null && echo alive)" alive
ax "click (first button of $W whose subrole is \"AXMinimizeButton\")" >/dev/null
ok "AXPress minimise" "$(until_ax AXMinimized true)" true
set_ax AXMinimized false >/dev/null; D activate
ax "click (first button of $W whose subrole is \"AXFullScreenButton\")" >/dev/null
ok "AXPress full screen" "$(until_ax AXFullScreen true)" true
set_ax AXFullScreen false >/dev/null
D activate; ax "click (first button of $W whose subrole is \"AXCloseButton\")" >/dev/null
ok "AXPress close with unsaved changes: the dialog" "$(until_targets '^dialog.button:Discard')" 1
D itap dialog.button:Discard 30
ok "Discard closes the window (the app quits)" "$(until_gone)" gone
[ -s "$tmp/ae.log" ] && { echo "Apple Events refused:"; grep '^AE' "$tmp/ae.log"; }
[ $fails -eq 0 ] && echo "lights-check: PASS" || echo "lights-check: FAIL ($fails)"
exit $fails
