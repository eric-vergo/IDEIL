#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Text an input method composes (marked text) when a quit is asked, checked on hidden instances
# (IDEIL_GUI_BACKGROUND=1 through scripts/gui-drive.sh: never active, off-screen; no lock). The `mark` line of
# IDEIL_GUI_INJECT makes the call an input method makes on the native view (c/ideil_native_inject_ime.m); `close`
# presses the window's close button (performClose:, the request a log-out also sends) and `menupick` chooses a
# menu item (c/ideil_gui_inject.m). Each quit request commits the marked text into the tab first, as a text view
# does when it loses the focus (c/ideil_native_window.m, c/ideil_gui_menu.m), so the quit sees ordinary unsaved
# text. On tests/fixtures/ok.lean, its tab clean, with かな marked at 1:1:
#   1. copies on, the close button: the app hot-exits with no dialog, the recovery copy holds かな, and the next
#      start on the same settings folder shows it in the line;
#   2. copies off, the close button: the quit dialog names ok.lean and the line holds かな; Esc keeps it unsaved;
#   3. copies off, the menu's Quit IDEiL: the same.
# Without the commit the tab is clean at the quit: case 1 ends with no copy and case 2 quits without a word.
#   bash tests/gui/ime_quit_check.sh
# Exit status: 0 when every case held, 1 otherwise.
# Shell, not Lean: it launches the built app through gui-drive.sh and appends to its inject file from
# outside, as tests/gui/inline_ime_check.sh does.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
tmp="$(mktemp -d /tmp/ideil-ime-quit.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
fail=0

# after_ok <dir> <text>: wait (at most 30 s) until the run in <dir> logs `expect ok: <text>`.
after_ok() { for _ in $(seq 1 300); do grep -aq "^expect ok: $2" "$1.run/gui.log" 2>/dev/null && return; sleep 0.1; done; }

# marked <steps-after>: the steps file of a run that marks かな at 1:1, then runs <steps-after>.
marked() {
  printf 'wait 2500\nkey C-Home\nexpect cursor = 1:1\nexpect 8000 composition = かな|2|0\n%s\n' "$1"
}

# drive <work> <env> <steps> <request>: one hidden run on ok.lean in <work>, with `mark` and then the quit
# request line <request> appended to the inject file once the composition shows; the gui-drive exit status.
drive() {
  local w="$1" env="$2" steps="$3" req="$4" inj="$1.inject"
  mkdir -p "$w"; : >"$inj"; printf '%s\n' "$steps" >"$w.steps"
  ( after_ok "$w" 'cursor = 1:1'; printf 'mark 2 0 かな\n' >>"$inj"
    after_ok "$w" 'composition = かな|2|0'; sleep 0.3; printf '%s\n' "$req" >>"$inj" ) &
  GUI_DRIVE_NOBUILD="${GUI_DRIVE_NOBUILD:-0}" GUI_DRIVE_TIMEOUT=90 GUI_DRIVE_WORK="$w" \
    GUI_DRIVE_ENV="IDEIL_GUI_INJECT=$inj IDEIL_ENGINE=off $env" \
    bash scripts/gui-drive.sh "$w.steps" tests/fixtures/ok.lean >"$w.out" 2>&1
  local st=$?; wait; return $st
}

# 1. copies on: hot exit with the committed text in its copy, restored by the next start
home="$tmp/home"; on="IDEIL_RECOVERY=on IDEIL_HOME=$home"
drive "$tmp/on" "$on" "$(marked 'wait 20000')" close; st=$?
kept="$(grep -rl 'かな' "$home/recover" 2>/dev/null | grep -c .)"
printf 'wait 2500\nexpect 8000 line ~ かな\nexpect dirty = true\nquit\n' >"$tmp/restore.steps"
GUI_DRIVE_NOBUILD=1 GUI_DRIVE_TIMEOUT=60 GUI_DRIVE_WORK="$tmp/on" GUI_DRIVE_ENV="IDEIL_ENGINE=off $on" \
  bash scripts/gui-drive.sh "$tmp/restore.steps" tests/fixtures/ok.lean >"$tmp/restore.out" 2>&1; st2=$?
if [ "$st" = 0 ] && [ "$kept" -ge 1 ] && [ "$st2" = 0 ]; then echo "ime-quit: ok (copies on, the close button)"
else echo "ime-quit: FAIL (copies on: exit $st, copies with the text $kept, restart exit $st2)"
  tail -5 "$tmp/on.out" "$tmp/restore.out"; fail=1; fi

# 2 and 3. copies off: the quit dialog names the tab, whose line has the committed text
asked="$(printf 'expect 8000 overlay = dialog Quit [Save All, Discard, Cancel]\nexpect message ~ Unsaved changes in ok.lean\nexpect line ~ かな\nkey Esc\nexpect overlay = none\nexpect dirty = true\nquit')"
for req in close 'menupick IDEiL Quit IDEiL'; do
  w="$tmp/off-${req%% *}"
  if drive "$w" "IDEIL_RECOVERY=off IDEIL_HOME=$tmp/home-off" "$(marked "$asked")" "$req"; then
    echo "ime-quit: ok (copies off, $req)"
  else echo "ime-quit: FAIL (copies off, $req)"; tail -8 "$w.out"; fail=1; fi
done
[ "$fail" = 0 ] && echo "ime-quit: PASS (marked text committed at the close button and the menu's Quit: kept by hot exit and restored, or named by the quit dialog)"
exit "$fail"
