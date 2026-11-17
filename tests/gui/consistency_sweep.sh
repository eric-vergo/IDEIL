#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Run tests/gui/consistency_sweep.txt in six configurations (Dark 2026 / Light 2026 × 1440 x 900 at 2x,
# 1024 x 700 at 2x, 1440 x 900 at 1x) and build one contact sheet per theme from the 1440 x 900 2x shots.
# Usage: bash tests/gui/consistency_sweep.sh <out-dir> [configs…]   (configs: d1440 d1024 d1x l1440 l1024 l1x; default all)
# Hold the GUI lock (docs/QA-GUI.md). The sheets: <out>/contact-dark.png, <out>/contact-light.png.
# Environment: GUI_SWEEP_TIMEOUT (seconds per run, default 240).
# Shell, not Lean: it drives the built app from outside through gui-drive.sh and calls the Python
# contact-sheet tool.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="${1:?usage: consistency_sweep.sh <out-dir> [configs…]}"; shift
mkdir -p "$out"
cfgs=("$@"); [ ${#cfgs[@]} -gt 0 ] || cfgs=(d1440 d1024 d1x l1440 l1024 l1x)
for c in "${cfgs[@]}"; do
  case "$c" in d*) theme=dark;; *) theme=light;; esac
  case "$c" in *1024) size="1024 700";; *) size="1440 900";; esac
  case "$c" in *1x) env1="IDEIL_GUI_SCALE=1";; *) env1="";; esac
  scr="$out/consistency_sweep_$c.txt"
  { echo "resize $size pt"
    if [ "$theme" = light ]; then echo "menu View Light 2026 Theme"; else echo "wait 200"; fi
    tail -n +8 "$root/tests/gui/consistency_sweep.txt"; } > "$scr"
  mkdir -p "$out/$c"
  r="$(GUI_DRIVE_OUT="$out/$c" GUI_DRIVE_TIMEOUT="${GUI_SWEEP_TIMEOUT:-240}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off $env1" \
    bash "$root/scripts/gui-drive.sh" "$scr" "$root/tests/fixtures/pixel/Goals.lean" "$root/tests/fixtures/nav.lean" \
    "$root/tests/fixtures/img/alpha.png" "$root/tests/fixtures/md/basic.md")"
  echo "$c: $(echo "$r" | grep -c '^shot: ') shots, $(echo "$r" | grep -c '^shot missing') missing, $(echo "$r" | tail -1)"
  echo "$r" | grep -E "expect failed|no target|exception" | head -3
done
python3 "$root/tests/gui/contact_sheet.py" "$out" d1440 "$out/contact-dark.png" 2>/dev/null
python3 "$root/tests/gui/contact_sheet.py" "$out" l1440 "$out/contact-light.png" 2>/dev/null
exit 0
