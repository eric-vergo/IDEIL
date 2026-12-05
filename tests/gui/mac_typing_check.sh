#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Real-input check of two behaviours: more than 16 typed characters per frame all arrive,
# and F12 / Shift-F12 write no screenshotNNN.png into the cwd. Needs a display
# and Accessibility for the terminal (docs/QA-GUI.md): run by hand, not by the smoke scripts.
#   bash tests/gui/mac_typing_check.sh      PASS: the 65 typed characters are saved, no PNG written
# Exit status: 0 on PASS or SKIP (not macOS), 1 on a failure.
# Shell, not Lean: it types into the built app from outside with real key events (mac-drive.sh).
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = Darwin ] || { echo "mac_typing_check: SKIP (not macOS)"; exit 0; }
"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-gui >/dev/null || exit 1
dir="$(mktemp -d /tmp/ideil-typing.XXXXXX)"
# the app's workspace holds only the edited file: its log goes to the sibling folder, as gui-drive.sh's does
run="$dir.run"; mkdir -p "$run"
cp tests/fixtures/ok.lean "$dir/"
text='abcdefghijklmnopqrstuvwxyz0123456789 example (a b : Nat) : a = a'
(cd "$dir" && exec env IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG=off IDEIL_SESSION=off IDEIL_GUI_STDERR=1 \
  "$root/.lake/build/bin/ideil-gui" "$dir/ok.lean" >"$run/gui.log" 2>&1) &
pid=$!
sleep 3
# D <verb> [args...]: run scripts/mac-drive.sh against the app started above.
D() { IDEIL_PID=$pid bash scripts/mac-drive.sh "$@"; }
D activate; sleep 0.5
D key C-End; D key Enter
D type "$text"; sleep 0.5
D key F12; D key F12 shift; sleep 0.3
D key s cmd; sleep 0.8
kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
fail=0
last="$(tail -1 "$dir/ok.lean")"
if [ "$last" = "$text" ]; then echo "ok   typing: all ${#text} characters arrived"
else echo "FAIL typing: last line is '$last'"; fail=1; fi
shots="$(ls "$dir" | grep -c '^screenshot')"
if [ "$shots" = 0 ]; then echo "ok   screenshots: no screenshot written by F12 / Shift-F12"
else echo "FAIL screenshots: $shots screenshot file(s) in $dir"; fail=1; fi
rm -rf "$dir" "$run"
if [ $fail -eq 0 ]; then echo "mac_typing_check: PASS"; else echo "mac_typing_check: FAIL"; fi
exit $fail
