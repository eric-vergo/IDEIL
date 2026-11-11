#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# The golden-image comparison of the chrome's stable states (scripts/gui-regress.sh; docs/QA-GUI.md
# "Golden images"). Runs tests/gui/golden_mouse.txt (the reference state, scripts/v3-shots.sh's
# steps) on a copy of tests/fixtures/v3review at a FIXED path (/tmp/ideil-golden/review: no random
# folder name in the side bar, the title or the status bar) and tests/gui/golden_empty_mouse.txt
# (the empty window, cwd /tmp/ideil-golden),
# 1440 x 900 points, Dark 2026, engine off; then compares each shot with tests/gui/golden/<name>.png
# (tests/gui/golden_cmp.py: per channel ±8, ≤ 0.5 % of the unmasked pixels at point resolution). Masked: the text
# cursor (blink), the status bar card (`@card:status`: the check's timing). The math scripts run
# with the preview on.
# The app runs with IDEIL_GUI_SCALE=2, so the shots are 2x on any display (a 2x offscreen frame on a
# 1x display); a shot of another size is a FAIL, not a skip.
#   bash tests/gui/golden.sh [out-dir]                    compare (exit 1 on a difference; diff PNGs in out-dir)
#   bash tests/gui/golden.sh [out-dir] --update-goldens   rewrite tests/gui/golden/*.png from this run
#   GOLDEN_ENV: extra "K=V …" settings for the app (a mutation check: GOLDEN_ENV=IDEIL_UI_TEXT=stb must fail).
# Hold the GUI lock. Exit status: 0 on PASS, SKIP (not macOS) or after an update, 1 on a difference,
# a failed run or a shot of the wrong size.
# Shell, not Lean: it runs the built app from outside and compares pictures with the Python probes.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "golden: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-golden-out}"; update=0
for a in "$@"; do [ "$a" = --update-goldens ] && update=1; done
[ "$out" = --update-goldens ] && out=/tmp/ideil-golden-out
mkdir -p "$out"; rm -f "$out"/*.png
gold="$root/tests/gui/golden"
export PATH="$HOME/.elan/bin:$PATH"
lake build ideil-gui >/dev/null || { echo "golden: FAIL (build)"; exit 1; }
base=/tmp/ideil-golden
# run <script> <log> [args…]: the app as scripts/v3-shots.sh runs it, from $base
run() {
  local script="$1" log="$2"; shift 2
  (cd "$base" && env IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG="$base/ui.conf" IDEIL_THEME=off IDEIL_GIT=off \
    IDEIL_TRASH=off IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
    IDEIL_BLUEPRINT_CACHE=off IDEIL_GUI_STDERR=1 IDEIL_GUI_SCRIPT="$root/tests/gui/$script" IDEIL_GUI_SHOT_DIR="$out" \
    IDEIL_GUI_SCALE=2 ${GOLDEN_ENV:-} "$root/.lake/build/bin/ideil-gui" "$@" >"$log" 2>&1) &
  local pid=$!
  ( sleep "${GOLDEN_TIMEOUT:-120}"; kill "$pid" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
  local dog=$!
  wait "$pid"; local code=$?
  pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
  [ "$code" -eq 0 ] || { grep -E "expect failed|no target|error" "$log" | head -3; echo "golden: FAIL ($script: exit $code)"; return 1; }
}
rm -rf "$base"; mkdir -p "$base"; cp -R tests/fixtures/v3review "$base/review"
run golden_mouse.txt "$out/golden.log" "$base/review" "$base/review/Review/Basic.lean" || exit 1
rm -rf "$base"; mkdir -p "$base"
run golden_empty_mouse.txt "$out/golden_empty.log" || exit 1
rm -rf "$base"; mkdir -p "$base"; cp tests/fixtures/math/Doc.lean tests/fixtures/math/Notes.md "$base/"
# round 6 M2: rendered math (KaTeX from vendor/katex), the preview on
GOLDEN_ENV="IDEIL_MATH_PREVIEW=on ${GOLDEN_ENV:-}" run golden_math_mouse.txt "$out/golden_math.log" "$base/Doc.lean" || exit 1
GOLDEN_ENV="IDEIL_MATH_PREVIEW=on ${GOLDEN_ENV:-}" run golden_math_md_mouse.txt "$out/golden_math_md.log" "$base/Notes.md" || exit 1
rm -rf "$base"
# the cursor points, in shot order, per log
shots=(v3_1_project v3_2_split_tabs v3_3_problems v3_4_palette v3_5_tab_menu v3_6_find)
cur1=(); while IFS= read -r l; do cur1+=("$l"); done < <(sed -n 's/^probe cursorpt	//p' "$out/golden.log")
cur0=(); while IFS= read -r l; do cur0+=("$l"); done < <(sed -n 's/^probe cursorpt	//p' "$out/golden_empty.log")
w="$(python3 -c "import sys; sys.path.insert(0,'tests/gui'); from png_probe import read_png; print(read_png('$out/v3_1_project.png')[0])")"
if [ "$w" != 2880 ]; then echo "golden: FAIL (the shots are $w pixels wide, not 2880: IDEIL_GUI_SCALE=2 did not take)"; exit 1; fi
fail=0
cmp1() {  # cmp1 <name> <log> <cursor "x y" or none>
  local n="$1" log="$2" c="$3" cm=()
  [ "$c" != none ] && [ -n "$c" ] && cm=(--cursor "${c// /,}")
  if [ "$update" = 1 ]; then python3 tests/gui/golden_cmp.py --half "$out/$n.png" "$gold/$n.png"; return; fi
  [ -f "$gold/$n.png" ] || { echo "golden $n: no golden (run with --update-goldens)"; fail=1; return; }
  python3 tests/gui/golden_cmp.py --targets "$log" ${cm[@]+"${cm[@]}"} "$gold/$n.png" "$out/$n.png" "$out/$n.diff.png" @card:status cursor || fail=1
}
mkdir -p "$gold"
cmp1 v3_0_empty "$out/golden_empty.log" "${cur0[0]:-none}"
for i in "${!shots[@]}"; do cmp1 "${shots[$i]}" "$out/golden.log" "${cur1[$i]:-none}"; done
for m in "m2_golden_doc golden_math" "m2_golden_preview golden_math_md"; do  # round 6 M2
  set -- $m; cmp1 "$1" "$out/$2.log" "$(sed -n 's/^probe cursorpt	//p' "$out/$2.log" | head -1)"
done
if [ "$update" = 1 ]; then echo "golden: goldens updated in tests/gui/golden ($(ls "$gold" | wc -l | tr -d ' ') files)"; exit 0; fi
[ "$fail" = 0 ] && echo "golden: PASS" || echo "golden: FAIL (diff images in $out)"
exit "$fail"
