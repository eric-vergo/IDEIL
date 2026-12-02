#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# A window that was covered shows its newest frame when it is uncovered, and the Metal layer is untagged:
# builds tests/tools/uncover (the GUI's Metal backend from the built archive) and runs it. The program
# shows a small window without focus (it never activates), draws red, orders the window out, draws
# green while it is out (a frame that is not presented), orders it in again and checks in a capture
# that the window shows green; it also checks that the layer's colour space is none.
#   bash tests/gui/uncover_check.sh
# Needs the GUI lock (scripts/gui-lock.sh) held by the caller (the window is on the screen for about
# two seconds) and the Screen Recording permission of the terminal's app for the captures.
# Exit status: 0 PASS; 1 FAIL; 2 when the program cannot be built (lake build ideil-gui); 3 SKIP (no
# display or no capture). Captures in a scratch folder, removed at the end.
# Shell, not Lean: it builds a test-only native program with the system's clang and runs it.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "uncover: SKIP (not macOS)"; exit 3; }
bin="$(bash tests/tools/uncover/build.sh)" || exit 2
tmp="$(mktemp -d /tmp/ideil-uncover.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
"$bin" "$tmp"
