#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Key presses through the GUI's own window, checked on a hidden instance (IDEIL_GUI_BACKGROUND=1 through
# scripts/gui-drive.sh: never active, off-screen; no lock): the `key` lines of IDEIL_GUI_INJECT
# (c/ideil_gui_inject2.m) post real key events into the app's queue, so AppKit hands them to the native
# view, whose key map (IdeilGui.NativeKeys, given by IdeilGui.Native at the start) makes the key words
# the editor reads. On tests/fixtures/ok.lean, with the caret at 1:1: Down then End put it at 2:14 (the
# end of `  constructor`), then Up and Home at 1:1 again; Return splits the line (caret 2:1, one line
# more), Backspace joins it again (1:1, one line less), Tab inserts an indent (1:3); with the command
# palette open (a script step), Esc closes it. Text typed by a script step is a Lean event and does not
# pass the key map, so only posted keys can show that the window's keys reach the editor.
#   bash tests/gui/native_keys_check.sh
# Exit status: 0 when the caret is where the keys put it, 1 otherwise.
# Shell, not Lean: it launches the built app through gui-drive.sh and appends to its inject file from
# outside, as the parity runner does.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
tmp="$(mktemp -d /tmp/ideil-native-keys.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/work"; inj="$tmp/work/inject.txt"; : >"$inj"
cat >"$tmp/keys.txt" <<'STEPS'
wait 2500
key C-Home
expect cursor = 1:1
expect lines = 8
expect 8000 cursor = 2:14
expect 8000 cursor = 1:1
expect 8000 cursor = 2:1
expect lines = 9
expect 8000 cursor = 1:1
expect lines = 8
expect 8000 cursor = 1:3
key C-S-p
expect 5000 overlay ~ pick
expect 8000 overlay = none
quit
STEPS
# after_ok <text> [n]: wait (at most 30 s) until the script's log says `expect ok: <text>` n times (1).
after_ok() {
  for _ in $(seq 1 300); do
    local n; n="$(grep -acF "expect ok: $1" "$tmp/work.run/gui.log" 2>/dev/null)"
    [ "${n:-0}" -ge "${2:-1}" ] && return; sleep 0.1
  done
}
# the posted keys (macOS key codes), each batch once the script checked the caret before it: Down (125)
# and End (119); Up (126) and Home (115); Return (36); Backspace (51); Tab (48); Esc (53)
( after_ok 'lines = 8'; printf 'key 125\nkey 119\n' >>"$inj"; after_ok 'cursor = 2:14'
  printf 'key 126\nkey 115\n' >>"$inj"; after_ok 'cursor = 1:1' 2
  printf 'key 36\n' >>"$inj"; after_ok 'lines = 9'
  printf 'key 51\n' >>"$inj"; after_ok 'lines = 8' 2
  printf 'key 48\n' >>"$inj"; after_ok 'overlay ~ pick'
  printf 'key 53\n' >>"$inj" ) &
poster=$!
out="$(GUI_DRIVE_NOBUILD="${GUI_DRIVE_NOBUILD:-0}" GUI_DRIVE_TIMEOUT=40 GUI_DRIVE_WORK="$tmp/work" \
  GUI_DRIVE_ENV="IDEIL_GUI_INJECT=$inj IDEIL_ENGINE=off" bash scripts/gui-drive.sh "$tmp/keys.txt" tests/fixtures/ok.lean 2>&1)"
st=$?; kill "$poster" 2>/dev/null; wait "$poster" 2>/dev/null  # the poster, if the app ended first
grep -a '^inject key' "$tmp/work.run/gui.log" 2>/dev/null | sed 's/^/  /'
if [ "$st" = 0 ]; then echo "native-keys: PASS (Down, End, Up, Home, Return, Backspace, Tab and Esc posted to the window acted)"
else echo "$out" | tail -5; echo "native-keys: FAIL (gui-drive exit $st)"; exit 1; fi
