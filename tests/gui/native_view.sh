#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The native view's suite: runs ideil-native-test (LeanTests/NativeView.lean) from the checkout under a
# scratch home with crash dumps off, as a background instance (IDEIL_GUI_BACKGROUND=1, c/ideil_gui_bg.m).
# The program opens the native window hidden (transparent, off every screen, the app never active), posts real NSEvents to it, checks the key and mouse words the view packs,
# the window's size, focus and close request, the arrival stamps, and ImageIO's decoder against recorded fingerprints;
# it prints the time from an event's arrival to the poll that drained it. No lock is needed: nothing is
# shown and no input leaves the process.
# Usage: bash tests/gui/native_view.sh
# Exit status: 0 when every check passed or SKIP (not macOS), 1 on a failed check, 2 when the binary is
# missing (lake build ideil-native-test).
# Shell, not Lean: it sets the scratch home and the crash-dump guard before the program starts.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "native-view: SKIP (not macOS)"; exit 0; }
bin="$root/.lake/build/bin/ideil-native-test"
[ -x "$bin" ] || { echo "native-view: no $bin (lake build ideil-native-test)"; exit 2; }
IDEIL_GUI_BACKGROUND=1 "$bin"
