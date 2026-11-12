#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Real-input regression for two fixed bugs: more than 16 typed characters per frame were dropped,
# and F12 / Shift-F12 wrote raylib's screenshotNNN.png into the cwd. Needs a display
# and Accessibility for the terminal (docs/QA-GUI.md): run by hand, not by the smoke scripts.
#   bash tests/gui/mac_qa6_a04_a08.sh      PASS: the 65 typed characters are saved, no PNG written
# Exit status: 0 on PASS or SKIP (not macOS), 1 on a failure.
# Shell, not Lean: it types into the built app from outside with real key events (mac-drive.sh).
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = Darwin ] || { echo "mac_qa6_a04_a08: SKIP (not macOS)"; exit 0; }
lake build ideil-gui >/dev/null || exit 1
dir="$(mktemp -d /tmp/ideil-a04.XXXXXX)"
cp tests/fixtures/ok.lean "$dir/"
text='abcdefghijklmnopqrstuvwxyz0123456789 example (a b : Nat) : a = a'
(cd "$dir" && exec env IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG=off IDEIL_SESSION=off IDEIL_GUI_STDERR=1 \
  "$root/.lake/build/bin/ideil-gui" "$dir/ok.lean" >"$dir/gui.log" 2>&1) &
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
if [ "$last" = "$text" ]; then echo "ok   QA6-A04: all ${#text} characters arrived"
else echo "FAIL QA6-A04: last line is '$last'"; fail=1; fi
shots="$(ls "$dir" | grep -c '^screenshot')"
if [ "$shots" = 0 ]; then echo "ok   QA6-A08: no screenshot written by F12 / Shift-F12"
else echo "FAIL QA6-A08: $shots screenshot file(s) in $dir"; fail=1; fi
rm -rf "$dir"
if [ $fail -eq 0 ]; then echo "mac_qa6_a04_a08: PASS"; else echo "mac_qa6_a04_a08: FAIL"; fi
exit $fail
