#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The golden-image comparison of the chrome's stable states (scripts/gui-regress.sh; docs/QA-GUI.md
# "Golden images"). Runs tests/gui/golden_mouse.txt (the reference state, scripts/reference-shots.sh's
# steps) on a copy of tests/fixtures/review at a FIXED folder name (<base>/review, <base> =
# /tmp/ideil-golden.<checkout name>/ideil-golden: no random folder name in the side bar, the title or the
# status bar; one base per checkout, so worktrees can compare at the same time) and
# tests/gui/golden_empty_mouse.txt (the empty window, cwd <base>),
# 1440 x 900 points, Dark 2026, engine off, and tests/gui/golden_half_tile_mouse.txt (golden_mouse.txt's first state with
# every canvas tile drawn half a point off, IDEIL_GUI_TILE_SHIFT=50,50, and IdeilGui.Render's sample of the sub-point
# ops, IDEIL_GUI_SUBPT_SAMPLE=1: the sub-point placement) and tests/gui/golden_theme_mouse.txt (the theme designer with
# its composed preview) and tests/gui/golden_pane_math.txt (formulas in the hover and the infoview, on
# tests/fixtures/math/Panes.lean with the embedded engine) and tests/gui/golden_status_mouse.txt (the status bar
# hidden, the product's default, and shown again) and tests/gui/golden_compose_mouse.txt (an input method's
# composition at the caret, underlined) and tests/gui/golden_compose_over.txt (a composition in the place of
# the letter before the caret); then compares each shot with tests/gui/golden/<name>.png
# (tests/gui/golden_cmp.py: per channel ±8, ≤ 0.5 % of the unmasked pixels at point resolution). Masked: the text
# cursor (blink), the status bar card (`@card:status`: the check's timing). The math scripts run
# with the preview on.
# The app runs with IDEIL_GUI_SCALE=2, so the shots are 2x on any display (a 2x offscreen frame on a
# 1x display); a shot of another size is a FAIL, not a skip.
#   bash tests/gui/golden.sh [out-dir]                    compare (exit 1 on a difference; diff PNGs in out-dir)
#   bash tests/gui/golden.sh [out-dir] --update-goldens   rewrite tests/gui/golden/*.png from this run
#   GOLDEN_ENV: extra "K=V …" settings for the app (a mutation check:
#     GOLDEN_ENV=IDEIL_GUI_FONT=/System/Library/Fonts/SFNSMono.ttf, another editor font on the same grid, must fail).
# Background instances (IDEIL_GUI_BACKGROUND=1, never active, off-screen): no GUI lock needed;
# GUI_FOREGROUND=1 gives the visible window (hold scripts/gui-lock.sh then). Exit status: 0 on PASS, SKIP (not macOS) or after an update, 1 on a difference,
# a failed run or a shot of the wrong size.
# Shell, not Lean: it runs the built app from outside and compares pictures with the Python probes.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "golden: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-golden-out.$(basename "$root")}"; update=0
for a in "$@"; do [ "$a" = --update-goldens ] && update=1; done
[ "$out" = --update-goldens ] && out="/tmp/ideil-golden-out.$(basename "$root")"
mkdir -p "$out"; rm -f "$out"/*.png
gold="$root/tests/gui/golden"
[ "${GUI_DRIVE_NOBUILD:-0}" = 1 ] || "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-gui ideil-art-logo ideil-art-icons >/dev/null || { echo "golden: FAIL (build)"; exit 1; }
bg=1; [ "${GUI_FOREGROUND:-0}" = 1 ] && bg=0
[ "${IDEIL_GUI_WATCH:-0}" = 1 ] && bg=watch  # a watched run (scripts/watch.sh): shown, one run at a time, paced
# base <n>: a fresh, empty `<checkout>.<n>/ideil-golden` directory for run n (printed)
base() { local b="/tmp/ideil-golden.$(basename "$root").$1/ideil-golden"; rm -rf "$b"; mkdir -p "$b"; echo "$b"; }
# run <script> <log> <base> [args…]: the app as scripts/reference-shots.sh runs it, from <base>
run() {
  local name="$1" script="$root/tests/gui/$1" log="$2" base="$3"; shift 3
  [ "$bg" = watch ] && script="$(bash "$root/scripts/watch.sh" pace "$script")"
  (cd "$base" && env IDEIL_GUI_BACKGROUND=$bg IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG="$base/ui.conf" IDEIL_THEME=off IDEIL_GIT=off \
    IDEIL_TRASH=off IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
    IDEIL_BLUEPRINT_CACHE=off IDEIL_GUI_STDERR=1 IDEIL_GUI_SCRIPT="$script" IDEIL_GUI_SHOT_DIR="$out" \
    IDEIL_GUI_SCALE=2 ${GOLDEN_ENV:-} "$root/.lake/build/bin/ideil-gui" "$@" >"$log" 2>&1) &
  local pid=$!
  ( sleep "${GOLDEN_TIMEOUT:-120}"; kill "$pid" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
  local dog=$!
  wait "$pid"; local code=$?
  pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
  [ "$code" -eq 0 ] || { grep -E "expect failed|no target|error" "$log" | head -3; echo "golden: FAIL ($name: exit $code)"; return 1; }
}
# The runs at once, each on its own base, except that the Markdown run follows the Lean math run
# in the same folder (its tree shows the ui.conf that run leaves); in the foreground one after the other
b1="$(base 1)"; cp -R tests/fixtures/review "$b1/review"; b2="$(base 2)"
b3="$(base 3)"; cp tests/fixtures/math/Doc.lean tests/fixtures/math/Notes.md "$b3/"
b4="$(base 4)"; cp -R tests/fixtures/review "$b4/review"
b5="$(base 5)"; cp -R tests/fixtures/review "$b5/review"
b6="$(base 6)"; cp tests/fixtures/math/Panes.lean "$b6/"
b7="$(base 7)"; cp -R tests/fixtures/review "$b7/review"
b8="$(base 8)"; cp -R tests/fixtures/review "$b8/review"
b9="$(base 9)"; cp -R tests/fixtures/review "$b9/review"
# status: the status bar hidden (the product's default) and shown again by View > Status Bar
status() { GOLDEN_ENV="IDEIL_STATUS_BAR=off ${GOLDEN_ENV:-}" run golden_status_mouse.txt "$out/golden_status.log" "$b7" "$b7/review" "$b7/review/Review/Basic.lean"; }
# compose: an input method's composition at the caret (the underlines)
compose() { run golden_compose_mouse.txt "$out/golden_compose.log" "$b8" "$b8/review" "$b8/review/Review/Basic.lean"; }
# over: a composition in the place of the letter before the caret (press-and-hold)
over() { run golden_compose_over.txt "$out/golden_compose_over.log" "$b9" "$b9/review" "$b9/review/Review/Basic.lean"; }
# theme: the theme designer, its preview the composed scene embedded in the window
theme() { run golden_theme_mouse.txt "$out/golden_theme.log" "$b5" "$b5/review" "$b5/review/Review/Basic.lean"; }
# half: the tiles half a point off and the sub-point sample (the sub-point golden), on its own copy of the project
half() { GOLDEN_ENV="IDEIL_GUI_TILE_SHIFT=50,50 IDEIL_GUI_SUBPT_SAMPLE=1 ${GOLDEN_ENV:-}" run golden_half_tile_mouse.txt "$out/golden_half.log" "$b4" "$b4/review" "$b4/review/Review/Basic.lean"; }
# math: the two math runs in order (rendered math: LeAnTeX in the KaTeX fonts of vendor/katex, the preview on)
math() {
  GOLDEN_ENV="IDEIL_MATH_PREVIEW=on ${GOLDEN_ENV:-}" run golden_math_mouse.txt "$out/golden_math.log" "$b3" "$b3/Doc.lean" &&
    GOLDEN_ENV="IDEIL_MATH_PREVIEW=on ${GOLDEN_ENV:-}" run golden_math_md_mouse.txt "$out/golden_math_md.log" "$b3" "$b3/Notes.md"
}
# panes: formulas in the hover and the infoview (the embedded engine elaborates the file first)
panes() { GOLDEN_ENV="IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off IDEIL_MATH_PREVIEW=on ${GOLDEN_ENV:-}" run golden_pane_math.txt "$out/golden_pane_math.log" "$b6" "$b6/Panes.lean"; }
bad=0
if [ "$bg" = 1 ]; then
  run golden_mouse.txt "$out/golden.log" "$b1" "$b1/review" "$b1/review/Review/Basic.lean" & p1=$!
  run golden_empty_mouse.txt "$out/golden_empty.log" "$b2" & p2=$!
  math & p3=$!
  half & p4=$!
  theme & p5=$!
  panes & p6=$!
  status & p7=$!
  compose & p8=$!
  over & p9=$!
  for p in $p1 $p2 $p3 $p4 $p5 $p6 $p7 $p8 $p9; do wait "$p" || bad=1; done
else
  run golden_mouse.txt "$out/golden.log" "$b1" "$b1/review" "$b1/review/Review/Basic.lean" &&
    run golden_empty_mouse.txt "$out/golden_empty.log" "$b2" && math && half && theme && panes && status && compose && over || bad=1
fi
rm -rf "$(dirname "$b1")" "$(dirname "$b2")" "$(dirname "$b3")" "$(dirname "$b4")" "$(dirname "$b5")" "$(dirname "$b6")" "$(dirname "$b7")" "$(dirname "$b8")" "$(dirname "$b9")"
[ "$bad" = 0 ] || exit 1
# the cursor points, in shot order, per log
shots=(reference_1_project reference_2_split_tabs reference_3_problems reference_4_palette reference_5_tab_menu reference_6_find)
cur1=(); while IFS= read -r l; do cur1+=("$l"); done < <(sed -n 's/^probe cursorpt	//p' "$out/golden.log")
cur0=(); while IFS= read -r l; do cur0+=("$l"); done < <(sed -n 's/^probe cursorpt	//p' "$out/golden_empty.log")
w="$(python3 -c "import sys; sys.path.insert(0,'tests/gui'); from png_probe import read_png; print(read_png('$out/reference_1_project.png')[0])")"
if [ "$w" != 2880 ]; then echo "golden: FAIL (the shots are $w pixels wide, not 2880: IDEIL_GUI_SCALE=2 did not take)"; exit 1; fi
# a window whose backing store was not resized leaves part of the shot black (the chrome never draws pure black)
blackcorner="$(python3 -I -c "
import sys; sys.path.insert(0, 'tests/gui')
from png_probe import read_png
for f in sys.argv[1:]:
    w, h, bpp, rows = read_png(f)
    for x, y in ((w - 1, 0), (w - 1, h - 1), (0, 0)):
        if tuple(rows[y][x * bpp:x * bpp + 3]) == (0, 0, 0): print(f.rsplit('/', 1)[-1]); break
" "$out"/*.png 2>/dev/null | grep -v '\.diff\.png' | head -3 | tr '\n' ' ')"
if [ -n "$blackcorner" ]; then echo "golden: FAIL (black corners in: $blackcorner: the window's backing was not resized for the shot)"; exit 1; fi
fail=0
cmp1() {  # cmp1 <name> <log> <cursor "x y" or none>
  local n="$1" log="$2" c="$3" cm=()
  [ "$c" != none ] && [ -n "$c" ] && cm=(--cursor "${c// /,}")
  if [ "$update" = 1 ]; then python3 tests/gui/golden_cmp.py --half "$out/$n.png" "$gold/$n.png"; return; fi
  [ -f "$gold/$n.png" ] || { echo "golden $n: no golden (run with --update-goldens)"; fail=1; return; }
  python3 tests/gui/golden_cmp.py --targets "$log" ${cm[@]+"${cm[@]}"} "$gold/$n.png" "$out/$n.png" "$out/$n.diff.png" @card:status cursor || fail=1
}
mkdir -p "$gold"
cmp1 reference_0_empty "$out/golden_empty.log" "${cur0[0]:-none}"
for i in "${!shots[@]}"; do cmp1 "${shots[$i]}" "$out/golden.log" "${cur1[$i]:-none}"; done
curS=(); while IFS= read -r l; do curS+=("$l"); done < <(sed -n 's/^probe cursorpt	//p' "$out/golden_status.log")
cmp1 reference_7_status_hidden "$out/golden_status.log" "${curS[0]:-none}"  # the status bar hidden
cmp1 reference_8_status_shown "$out/golden_status.log" "${curS[1]:-none}"  # and shown again
for m in "math_golden_doc golden_math" "math_golden_preview golden_math_md" "half_tile golden_half" "theme_designer golden_theme" "pane_math golden_pane_math" "ime_composition golden_compose" "ime_composition_over golden_compose_over"; do  # the sub-point golden
  set -- $m; cmp1 "$1" "$out/$2.log" "$(sed -n 's/^probe cursorpt	//p' "$out/$2.log" | head -1)"
done
if [ "$update" = 1 ]; then echo "golden: goldens updated in tests/gui/golden ($(ls "$gold" | wc -l | tr -d ' ') files)"; exit 0; fi
[ "$fail" = 0 ] && echo "golden: PASS" || echo "golden: FAIL (diff images in $out)"
exit "$fail"
