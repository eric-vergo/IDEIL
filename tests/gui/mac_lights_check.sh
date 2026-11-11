#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# The traffic lights under the unified title bar take presses: in-process
# presses (IDEIL_GUI_INJECT, c/ideil_gui_inject.m; nothing posted to the system, docs/QA-GUI.md
# "Safety") on the yellow, green and red lights of a pinned test instance, checked through AX
# (AXMinimized, AXFullScreen, IDEiL's unsaved-changes dialog); then the same buttons pressed through
# AX (AXPress on the pinned pid's window buttons). Needs the GUI lock held by the caller.
#   bash tests/gui/mac_lights_check.sh <file.lean>
# Exit status: 0 when every check passed, else the number of failed checks; 2 when the helper
# library cannot be built.
# Shell, not Lean: it launches the built app and observes it from outside through System Events.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
tmp="$(mktemp -d /tmp/ideil-lights.XXXXXX)"; inj="$tmp/inject"; : >"$inj"; cp "$1" "$tmp/L.lean"
cc -Werror -dynamiclib -o "$tmp/aeguard.dylib" c/ideil_aeguard.c -framework CoreServices || exit 2
DYLD_INSERT_LIBRARIES="$tmp/aeguard.dylib" IDEIL_AEGUARD_LOG="$tmp/ae.log" IDEIL_GUI_INJECT="$inj" \
  IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_RECOVERY=off IDEIL_ENGINE=off .lake/build/bin/ideil-gui "$tmp/L.lean" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; rm -rf "$tmp"' EXIT
export IDEIL_PID=$pid IDEIL_GUI_INJECT="$inj"
# D <verb> [args...]: run scripts/mac-drive.sh against the pinned test instance.
D() { bash scripts/mac-drive.sh "$@"; }
# ax <attribute action>: run an AppleScript System Events action on the pinned process; prints its
# result (and its errors).
ax() { osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to $1" 2>&1; }
fails=0; ok() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (got '$2', want '$3')"; fails=$((fails+1)); fi; }
sleep 5; D activate
tap() { echo "tap $1 16 30 1" >>"$inj"; sleep "${2:-2}"; }  # the lights' centres: 17, 40, 63 (16 down)
tap 40; ok "yellow light minimises" "$(ax 'get value of attribute "AXMinimized" of window 1')" true
ax 'set value of attribute "AXMinimized" of window 1 to false' >/dev/null; sleep 1.5; D activate
tap 63 3; ok "green light enters full screen" "$(ax 'get value of attribute "AXFullScreen" of window 1')" true
ax 'set value of attribute "AXFullScreen" of window 1 to false' >/dev/null; sleep 3
ok "back from full screen" "$(ax 'get value of attribute "AXFullScreen" of window 1')" false
D activate; D type x; sleep 0.5
tap 17 1.5; ok "red light with unsaved changes: IDEiL's dialog" "$(D targets | grep -c '^dialog.button:Discard')" 1
D key Esc; sleep 0.5
ok "the dialog's Cancel / Esc keeps the window" "$(kill -0 $pid 2>/dev/null && echo alive)" alive
ax 'click (first button of window 1 whose subrole is "AXMinimizeButton")' >/dev/null; sleep 1.5
ok "AXPress minimise" "$(ax 'get value of attribute "AXMinimized" of window 1')" true
ax 'set value of attribute "AXMinimized" of window 1 to false' >/dev/null; sleep 1.5; D activate
ax 'click (first button of window 1 whose subrole is "AXFullScreenButton")' >/dev/null; sleep 3
ok "AXPress full screen" "$(ax 'get value of attribute "AXFullScreen" of window 1')" true
ax 'set value of attribute "AXFullScreen" of window 1 to false' >/dev/null; sleep 3
D activate; ax 'click (first button of window 1 whose subrole is "AXCloseButton")' >/dev/null; sleep 1.5
ok "AXPress close with unsaved changes: the dialog" "$(D targets | grep -c '^dialog.button:Discard')" 1
D itap dialog.button:Discard 30; sleep 2
ok "Discard closes the window (the app quits)" "$(kill -0 $pid 2>/dev/null && echo alive || echo gone)" gone
[ -s "$tmp/ae.log" ] && { echo "Apple Events refused:"; grep '^AE' "$tmp/ae.log"; }
[ $fails -eq 0 ] && echo "lights-check: PASS" || echo "lights-check: FAIL ($fails)"
exit $fails
