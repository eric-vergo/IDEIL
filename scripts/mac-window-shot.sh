#!/usr/bin/env bash
# QA-0: capture the IDEiL window alone (`screencapture -l <window id>`); a clear message when
# Screen Recording is not granted to the terminal. Same as `mac-drive.sh shot`.
# Usage: bash scripts/mac-window-shot.sh <png>    (IDEIL_PID picks the process)
set -u
[ $# -eq 1 ] || { echo "usage: mac-window-shot.sh <png>" >&2; exit 2; }
if ! bash "$(dirname "$0")/mac-drive.sh" shot "$1"; then
  echo "mac-window-shot: no capture. Grant Screen Recording to the terminal (System Settings >" \
    "Privacy & Security > Screen Recording) and restart it; or use IDEIL_GUI_SHOT / gui-drive.sh," \
    "which need no permission." >&2
  exit 1
fi
