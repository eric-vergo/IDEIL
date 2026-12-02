#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Key presses through the GUI's own window, checked on a hidden instance (IDEIL_GUI_BACKGROUND=1 through
# scripts/gui-drive.sh: never active, off-screen; no lock): the `key` lines of IDEIL_GUI_INJECT
# (c/ideil_gui_inject2.m) post real key events into the app's queue, so AppKit hands them to the native
# view, whose key map (IdeilGui.NativeKeys, given by IdeilGui.Native at the start) makes the key words
# the editor reads. On tests/fixtures/ok.lean, with the caret at 1:1: Down then End put it at 2:14 (the
# end of `  constructor`), then Up and Home at 1:1 again. Text typed by a script step is a Lean event and
# does not pass the key map, so only posted keys can show that the window's keys reach the editor.
#   bash tests/gui/native_keys_check.sh
# Exit status: 0 when the caret is where the keys put it, 1 otherwise.
# Shell, not Lean: it launches the built app through gui-drive.sh and appends to its inject file from
# outside, as the parity runner does.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
tmp="$(mktemp -d /tmp/ideil-native-keys.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/work"; inj="$tmp/work/inject.txt"; : >"$inj"
printf 'wait 2500\nkey C-Home\nexpect cursor = 1:1\nwait 4000\nexpect cursor = 2:14\nwait 4000\nexpect cursor = 1:1\nquit\n' >"$tmp/keys.txt"
# after_ok <text>: wait (at most 30 s) until the script's log says `expect ok: <text>`.
after_ok() { for _ in $(seq 1 300); do grep -aqF "expect ok: $1" "$tmp/work/gui.log" 2>/dev/null && return; sleep 0.1; done; }
# the posted keys, each batch once the script checked the caret before it: Down (125) and End (119),
# then Up (126) and Home (115)
( after_ok 'cursor = 1:1'; printf 'key 125\nkey 119\n' >>"$inj"; after_ok 'cursor = 2:14'
  printf 'key 126\nkey 115\n' >>"$inj" ) &
out="$(GUI_DRIVE_NOBUILD="${GUI_DRIVE_NOBUILD:-0}" GUI_DRIVE_TIMEOUT=40 GUI_DRIVE_WORK="$tmp/work" \
  GUI_DRIVE_ENV="IDEIL_GUI_INJECT=$inj IDEIL_ENGINE=off" bash scripts/gui-drive.sh "$tmp/keys.txt" tests/fixtures/ok.lean 2>&1)"
st=$?; wait
grep -a '^inject key' "$tmp/work/gui.log" 2>/dev/null | sed 's/^/  /'
if [ "$st" = 0 ]; then echo "native-keys: PASS (Down, End, Up, Home posted to the window moved the caret)"
else echo "$out" | tail -5; echo "native-keys: FAIL (gui-drive exit $st)"; exit 1; fi
