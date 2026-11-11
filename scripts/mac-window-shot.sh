#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Capture the IDEiL window alone (`screencapture -l <window id>`); a clear message when
# Screen Recording is not granted to the terminal. Same as `mac-drive.sh shot`.
# Usage: bash scripts/mac-window-shot.sh <png>    (IDEIL_PID picks the process)
# Exit status: 0 when the PNG was written, 1 when the capture failed, 2 on a wrong argument count.
# Shell, not Lean: it is a thin wrapper over mac-drive.sh (osascript, screencapture) that observes
# the app from outside.
set -u
[ $# -eq 1 ] || { echo "usage: mac-window-shot.sh <png>" >&2; exit 2; }
if ! bash "$(dirname "$0")/mac-drive.sh" shot "$1"; then
  echo "mac-window-shot: no capture. Grant Screen Recording to the terminal (System Settings >" \
    "Privacy & Security > Screen Recording) and restart it; or use IDEIL_GUI_SHOT / gui-drive.sh," \
    "which need no permission." >&2
  exit 1
fi
