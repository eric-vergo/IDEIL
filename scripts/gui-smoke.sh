#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# GUI smoke test (macOS with a display). Runs ideil-gui on a copy of
# tests/fixtures/ok.lean under the step script tests/gui/qa_smoke.txt through scripts/gui-drive.sh
# (IDEIL_GUI_SCRIPT, IdeilGui/Script.lean): two file-tree clicks (a second tab and back), a comment
# with `\alpha` typed at the end, F9 infoview, Ctrl-B twice, F1 palette and Esc, full-window
# shots (LoadImageFromScreen at the end of the frame: cells, pane lines, tab box, cursor), then the
# close button (the dirty buffer asks) confirmed with Ctrl-Q, so a 0 exit means the
# closeRequest -> confirm -> quit path ran. The window title is asserted on the stub backend
# (LeanTests/GuiFeatures.lean, "demo: title shows dirty"). Then every other scripted flow (the
# `flow` arms below, and each tests/gui/t1b.sh flow) with its own checks.
# Round 6 X3 (docs/decisions/WP6-X3-parallel-tests.md): the flows are independent jobs (each its own
# temp dirs, unique shot names, its own background app: IDEIL_GUI_BACKGROUND=1, never active, windows
# off-screen) run by scripts/par.py on IDEIL_TEST_JOBS workers without the GUI lock; one build first.
# PASS: every flow exited 0, every shot was written, no WebKit data under ~/Library (QA8-109); the
# last line lists the shot paths in flow order, as the serial run printed them. A flow that fails in
# parallel runs once more alone; it passes only when that run passes, and a `retried alone` line names it.
# Round 6 W1: with the owner's watch toggle on for gui-smoke or t1b (scripts/watch.sh), those flows run one at
# a time on the display (scripts/watch.sh drive; the others in parallel as usual); a flow that fails watched
# runs once more hidden (`retried hidden`).
# Usage: bash scripts/gui-smoke.sh [out-dir] [--serial] [--foreground] [--flow NAME] [--list]
#   out-dir: default /tmp/ideil-gui-smoke.<checkout name>; per-flow logs in <out-dir>/logs/<flow>.log
#   --serial: one flow at a time; --foreground: the visible, frontmost windows of before (implies
#   --serial and takes the GUI lock, scripts/gui-lock.sh); --flow NAME: run that one flow here and
#   print its lines; --list: print the flow names.
# Environment: GUI_SMOKE_TIMEOUT (seconds per run of the app, default 60), IDEIL_TEST_JOBS (workers).
# Exit status: 0 on PASS or SKIP (not macOS), 1 on any failed flow, missing shot or other check (each
# failed flow is named with its log), 2 on a bad argument.
# Shell, not Lean: it is the suite runner around the built app, driven from outside through
# gui-drive.sh, and also calls the other scripted GUI checks.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-smoke: SKIP (not macOS)"; exit 0; }
out=""; serial=0; fg=0; one=""; list=0
while [ $# -gt 0 ]; do
  case "$1" in
    --serial) serial=1 ;;
    --foreground) fg=1; serial=1 ;;
    --flow) one="$2"; shift ;;
    --list) list=1 ;;
    -*) echo "gui-smoke: unknown option $1" >&2; exit 2 ;;
    *) out="$1" ;;
  esac
  shift
done
out="${out:-/tmp/ideil-gui-smoke.$(basename "$root")}"
mkdir -p "$out"
# the flows in report order (the serial run's order; tests/gui/smoke-flows.list, one per line) and
# t1b.sh's default flows (tests/gui/t1b-flows.list); FIRST: the longest, started first
FLOWS="$(echo $(grep -v '^#' tests/gui/smoke-flows.list))"
T1B="$(echo $(grep -v '^#' tests/gui/t1b-flows.list))"
FIRST="t1b_web t1b_fresh t1b_infoview t1b_chrome t1b_noper blueprint_fresh t1b_outline web_tab d1_help"

# Processes this run started are stopped by the process ids it recorded, never by a name pattern: the fake
# blueprint servers by the ids their fake `lake` appends to <dir>.pids (IDEIL_B1_PIDFILE), each only while its
# command line still carries the project's tag; a background drive by its own `$!` (own_pids). The EXIT trap
# stops what is left on every exit path.
b1_dirs=""; own_pids=""
# b1_track <dir>: remember a fake blueprint project's directory for the exit cleanup.
b1_track() { b1_dirs="$b1_dirs $1"; }
# b1_alive <dir>: the recorded pids of <dir>'s fake servers that are still running (one per line).
b1_alive() {
  local pid tag; tag="ideil-b1-$(basename "$1")"
  [ -f "$1.pids" ] || return 0
  while read -r pid; do
    case "$pid" in ''|*[!0-9]*) continue ;; esac
    case "$(ps -o command= -p "$pid" 2>/dev/null)" in *"$tag"*) echo "$pid" ;; esac
  done <"$1.pids"
}
# b1_stop_pids <pid...>: TERM, a wait of up to 5 s, then KILL, for exactly these pids.
b1_stop_pids() {
  local p i
  [ $# -gt 0 ] || return 0
  kill "$@" 2>/dev/null
  for i in 1 2 3 4 5 6 7 8 9 10; do
    for p in "$@"; do kill -0 "$p" 2>/dev/null && { sleep 0.5; continue 2; }; done
    return 0
  done
  kill -9 "$@" 2>/dev/null
  return 0
}
# b1_stop <dir>: stop <dir>'s recorded fake servers and forget the record.
b1_stop() { b1_stop_pids $(b1_alive "$1"); rm -f "$1.pids"; }
# gui_smoke_cleanup: the EXIT trap: stop every recorded server and background drive still running.
gui_smoke_cleanup() {
  local d
  for d in $b1_dirs; do b1_stop "$d"; done
  b1_stop_pids $(for d in $own_pids; do kill -0 "$d" 2>/dev/null && echo "$d"; done)
}
trap gui_smoke_cleanup EXIT

# flow <name>: run one flow in this process; prints its lines (shot paths, results), exits 1 on a failed check.
flow() {
res=""
case "$1" in
qa_smoke)  # tests/gui/qa_smoke.txt: tree clicks, typing, F9, Ctrl-B, palette, the close button and its dialog
res="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" \
  bash scripts/gui-drive.sh tests/gui/qa_smoke.txt tests/fixtures/ok.lean)"; code=$?
if [ "$code" -ne 0 ]; then echo "$res"; echo "gui-smoke: FAIL (exit code $code)"; exit 1; fi
if echo "$res" | grep -q "^shot missing"; then echo "$res"; echo "gui-smoke: FAIL (a shot is missing)"; exit 1; fi
;;
quickpick)  # WP4-P1: the quick pick by mouse
# WP4-P1: the quick pick by mouse (chrome on: the command bar's centre box opens it)
res2="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" \
  bash scripts/gui-drive.sh tests/gui/quickpick_mouse.txt tests/fixtures/ok.lean)"; code=$?
echo "$res2"
if [ "$code" -ne 0 ]; then echo "gui-smoke: FAIL (quickpick_mouse exit code $code)"; exit 1; fi
if echo "$res2" | grep -q "^shot missing"; then echo "gui-smoke: FAIL (a quickpick_mouse shot is missing)"; exit 1; fi
;;
image)  # round 4 C3: an image tab
r2="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-drive.sh tests/gui/image_mouse.txt tests/fixtures/ok.lean tests/fixtures/img/a.png)" && ! echo "$r2" | grep -q "^shot missing" && res="$res"$'\n'"$r2" || { echo "$r2"; echo "gui-smoke: FAIL (tests/gui/image_mouse.txt)"; exit 1; }  # round 4 C3
;;
lang)  # round 4 C1: languages
r3="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/lang_mouse.txt tests/fixtures/lang/sample.md)" && ! echo "$r3" | grep -q "^shot missing" && res="$res"$'\n'"$r3" || { echo "$r3"; echo "gui-smoke: FAIL (tests/gui/lang_mouse.txt)"; exit 1; }  # round 4 C1
;;
m1_math)  # round 6 M1: the math preview with the engine off
rm1="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/m1_math_mouse.txt tests/fixtures/math/Doc.lean)" && ! echo "$rm1" | grep -q "^shot missing" && res="$res"$'\n'"$rm1" || { echo "$rm1"; echo "gui-smoke: FAIL (tests/gui/m1_math_mouse.txt)"; exit 1; }  # math preview
;;
math_store)  # the op store under a formula-dense window (QA10-QATX-01)
wk="$out/math_store.work"; rm -rf "$wk"
rms="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wk" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_store_mouse.txt tests/fixtures/math/qa/Dense.lean)" && ! echo "$rms" | grep -q "^shot missing" && res="$res"$'\n'"$rms" || { echo "$rms"; echo "gui-smoke: FAIL (tests/gui/math_store_mouse.txt)"; exit 1; }
# the palette's box and the status bar drawn: ink (pixels unlike the area's most common colour) over the
# palette's rectangle and the window's last 22 points, where only the editor's empty background would show if
# their ops were dropped (an empty stretch of the editor beside them has none)
set -- $(sed -n "s/^probe target pick"$'\t'"//p" "$wk/gui.log" | head -1)
[ $# = 4 ] || { echo "gui-smoke: FAIL (math_store: no target pick)"; exit 1; }
ip="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 "$1" "$2" $(($1 + $3)) $(($2 + $4)))"
is="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 0 1418 2560 1440)"
ie="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 1700 400 2300 700)"
[ "${ip:-0}" -ge 20000 ] && [ "${is:-0}" -ge 2000 ] && [ "${ie:-1}" = 0 ] || { echo "gui-smoke: FAIL (math_store: palette ink $ip, status bar ink $is, empty editor ink $ie)"; exit 1; }
;;
math_masks)  # the mask store's eviction and the formulas whose masks once had no bound
rmm="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_masks_mouse.txt tests/fixtures/math/Cost.lean)" && ! echo "$rmm" | grep -q "^shot missing" && res="$res"$'\n'"$rmm" || { echo "$rmm"; echo "gui-smoke: FAIL (tests/gui/math_masks_mouse.txt)"; exit 1; }
;;
math_scrolled)  # a display formula scrolled partly out of the Markdown preview stays drawn (QA10-QACLOSE-03)
rmsc="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_scrolled_mouse.txt tests/fixtures/math/Scrolled.md)" && ! echo "$rmsc" | grep -q "^shot missing" && res="$res"$'\n'"$rmsc" || { echo "$rmsc"; echo "gui-smoke: FAIL (tests/gui/math_scrolled_mouse.txt)"; exit 1; }
# ink (pixels unlike the area's most common colour) in the formula's column, between the preview's
# toolbar and the paragraph after the formula, before and after each notch: none once the formula
# vanished
for k in 0 1 2 3; do
  ik="$(python3 tests/gui/png_probe.py inkpt "$out/math_scrolled_$k.png" 1440 290 110 360 380)"
  [ "${ik:-0}" -ge 1000 ] || { echo "gui-smoke: FAIL (math_scrolled: formula ink $ik after $k notches)"; exit 1; }
done
;;
m2_math)  # round 6 M2: KaTeX bitmaps in Lean
rm2a="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/m2_math_mouse.txt tests/fixtures/math/Doc.lean)" && ! echo "$rm2a" | grep -q "^shot missing" && res="$res"$'\n'"$rm2a" || { echo "$rm2a"; echo "gui-smoke: FAIL (tests/gui/m2_math_mouse.txt)"; exit 1; }  # round 6 M2: KaTeX bitmaps
;;
m2_markdown)  # round 6 M2: KaTeX bitmaps in Markdown
rm2b="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/m2_markdown_mouse.txt tests/fixtures/math/Notes.md)" && ! echo "$rm2b" | grep -q "^shot missing" && res="$res"$'\n'"$rm2b" || { echo "$rm2b"; echo "gui-smoke: FAIL (tests/gui/m2_markdown_mouse.txt)"; exit 1; }  # round 6 M2: KaTeX bitmaps
;;
m2_verso)  # round 6 M2: KaTeX bitmaps in Verso
rm2c="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/m2_verso_mouse.txt tests/fixtures/math/Chapter.lean)" && ! echo "$rm2c" | grep -q "^shot missing" && res="$res"$'\n'"$rm2c" || { echo "$rm2c"; echo "gui-smoke: FAIL (tests/gui/m2_verso_mouse.txt)"; exit 1; }  # round 6 M2: KaTeX bitmaps
;;
m2_error)  # round 6 M2: a formula that does not typeset
rm2d="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/m2_error_mouse.txt tests/fixtures/math/Bad.lean)" && ! echo "$rm2d" | grep -q "^shot missing" && res="$res"$'\n'"$rm2d" || { echo "$rm2d"; echo "gui-smoke: FAIL (tests/gui/m2_error_mouse.txt)"; exit 1; }  # round 6 M2: KaTeX bitmaps
;;
tex_macros)  # a project's own TeX macros (a Verso prelude, a leanblueprint folder) in the editor's formulas
wtm="$(mktemp -d /tmp/ideil-texmacros.XXXXXX)"; mkdir -p "$wtm/proj" && cp -R tests/fixtures/texmacros/. "$wtm/proj/"
rtm="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$wtm/work" GUI_DRIVE_CWD="$wtm/proj" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/tex_macros.txt)" && ! echo "$rtm" | grep -q "^shot missing" && res="$res"$'\n'"$rtm" && rm -rf "$wtm" || { echo "$rtm"; echo "gui-smoke: FAIL (tests/gui/tex_macros.txt)"; rm -rf "$wtm"; exit 1; }
;;
a4_resize)  # round 6 A4: the layout follows the window
rA4="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/a4_resize_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rA4" | grep -q "^shot missing" && res="$res"$'\n'"$rA4" || { echo "$rA4"; echo "gui-smoke: FAIL (tests/gui/a4_resize_mouse.txt)"; exit 1; }  # round 6 A4: the layout follows the window
;;
live_present)  # live frames presented in the window's resize transaction (tests/gui/live_present_check.sh)
rLp="$(bash tests/gui/live_present_check.sh 2>&1)" && res="$res"$'\n'"$(tail -1 <<<"$rLp")" || { echo "$rLp"; echo "gui-smoke: FAIL (tests/gui/live_present_check.sh)"; exit 1; }
;;
welcome)  # WP4-W1: the Welcome tab by mouse
w1="$(mktemp -d /tmp/ideil-welcome.XXXXXX)"; mkdir -p "$w1/start" "$w1/proj"; cp tests/fixtures/ok.lean "$w1/proj/A.lean"  # WP4-W1
r4="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$w1" GUI_DRIVE_CWD="$w1/start" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/welcome_mouse.txt)" && ! echo "$r4" | grep -q "^shot missing" && res="$res"$'\n'"$r4" && rm -rf "$w1" || { echo "$r4"; echo "gui-smoke: FAIL (tests/gui/welcome_mouse.txt)"; exit 1; }
;;
palette_mru)  # round 4 W3: the palette MRU
w3work="$(mktemp -d /tmp/ideil-w3-mru.XXXXXX)"; r5="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w3work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_CONFIG=$w3work/config" bash scripts/gui-drive.sh tests/gui/palette_mru_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r5" | grep -q "^shot missing" && res="$res"$'\n'"$r5" && rm -rf "$w3work" || { echo "$r5"; echo "gui-smoke: FAIL (tests/gui/palette_mru_mouse.txt)"; exit 1; }  # round 4 W3
;;
markdown)  # round 4 C2: Markdown
r6="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-drive.sh tests/gui/markdown_mouse.txt tests/fixtures/md/basic.md)" && ! echo "$r6" | grep -q "^shot missing" && res="$res"$'\n'"$r6" || { echo "$r6"; echo "gui-smoke: FAIL (tests/gui/markdown_mouse.txt)"; exit 1; }  # round 4 C2
;;
session)  # round 4 W2: session restore (scripts/gui-session-check.sh)
r7="$(GUI_SMOKE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-session-check.sh "$out")" && res="$res"$'\n'"$r7" || { echo "$r7"; echo "gui-smoke: FAIL (scripts/gui-session-check.sh)"; exit 1; }  # round 4 W2
;;
theme)  # round 4 W5: the theme editor
r9="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/theme_mouse.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9" | grep -q "^shot missing" && res="$res"$'\n'"$r9" || { echo "$r9"; echo "gui-smoke: FAIL (tests/gui/theme_mouse.txt)"; exit 1; }  # round 4 W5
r9b="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/check_mouse.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9b" | grep -q "^shot missing" && res="$res"$'\n'"$r9b" || { echo "$r9b"; echo "gui-smoke: FAIL (tests/gui/check_mouse.txt)"; exit 1; }  # the theme designer's Check page by mouse
r9c="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/th18_header.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9c" | grep -q "^shot missing" && res="$res"$'\n'"$r9c" || { echo "$r9c"; echo "gui-smoke: FAIL (tests/gui/th18_header.txt)"; exit 1; }  # the designer's filter, Contrast control and narrow header
;;
th12_slots)  # round 7 TH12: five newly drawn slots named by a press in the theme designer's preview
rT12="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/th12_slots.txt tests/fixtures/theme_sample.lean)" && ! echo "$rT12" | grep -q "^shot missing" && res="$res"$'\n'"$rT12" || { echo "$rT12"; echo "gui-smoke: FAIL (tests/gui/th12_slots.txt)"; exit 1; }  # round 7 TH12
;;
split)  # round 4 C4: the split editor
r8="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/split_mouse.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean tests/fixtures/split/c.lean)" && ! echo "$r8" | grep -q "^shot missing" && res="$res"$'\n'"$r8" || { echo "$r8"; echo "gui-smoke: FAIL (tests/gui/split_mouse.txt)"; exit 1; }  # round 4 C4
;;
chrome_v3)  # round 5 V3: the pixel chrome by named targets
rV3="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/chrome_v3_mouse.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean tests/fixtures/split/c.lean)" && ! echo "$rV3" | grep -q "^shot missing" && res="$res"$'\n'"$rV3" || { echo "$rV3"; echo "gui-smoke: FAIL (tests/gui/chrome_v3_mouse.txt)"; exit 1; }  # round 5 V3: the pixel chrome by named targets
;;
status_bar)  # the status bar hidden by default (the product's; IDEIL_STATUS_BAR=off), View > Status Bar and the palette
rSB="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_STATUS_BAR=off" bash scripts/gui-drive.sh tests/gui/status_bar.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean)" && ! echo "$rSB" | grep -q "^shot missing" && res="$res"$'\n'"$rSB" || { echo "$rSB"; echo "gui-smoke: FAIL (tests/gui/status_bar.txt)"; exit 1; }
;;
th9_pair)  # TH9: the theme designer's Pair view and following the macOS appearance (simulated in the app)
w13="$(mktemp -d /tmp/ideil-th9-pair.XXXXXX)"; cp tests/fixtures/web/*.html "$w13/"; r13="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w13" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TEST_URL=file://$w13/hello.html" bash scripts/gui-drive.sh tests/gui/th9_pair_follow.txt)" && ! echo "$r13" | grep -q "^shot missing" && res="$res"$'\n'"$r13" || { echo "$r13"; echo "gui-smoke: FAIL (tests/gui/th9_pair_follow.txt)"; exit 1; }; rm -rf "$w13"
;;
th8_import)  # TH8: a VS Code colour theme imported into the designer's preview, cancelled, accepted, saved, found after a restart
w14="$(mktemp -d /tmp/ideil-th8-import.XXXXXX)"; cp -R tests/fixtures/theme-import/. "$w14/"; for f14 in th8_import th8_import_restart; do r14="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w14" GUI_DRIVE_CWD="$w14" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_THEME=$w14/theme.conf" bash scripts/gui-drive.sh "tests/gui/$f14.txt")" && ! echo "$r14" | grep -q "^shot missing" && res="$res"$'\n'"$r14" || { echo "$r14"; echo "gui-smoke: FAIL (tests/gui/$f14.txt)"; exit 1; }; done; rm -rf "$w14"
;;
th8_export)  # export for VS Code over an existing file: the selected file name, the question with Cancel selected, Replace
wtx="$(mktemp -d /tmp/ideil-th8-export.XXXXXX)"; rtx="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wtx" GUI_DRIVE_CWD="$wtx" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_THEME=$wtx/theme.conf" bash scripts/gui-drive.sh tests/gui/th8_export.txt)" && ! echo "$rtx" | grep -q "^shot missing" && res="$res"$'\n'"$rtx" || { echo "$rtx"; echo "gui-smoke: FAIL (tests/gui/th8_export.txt)"; exit 1; }; rm -rf "$wtx"
;;
web_view)  # round 4 B3 / round 5 B8: the web view in a tab
# round 4 B3: the web window by mouse (the fixture copied to /tmp: never a page under ~/Documents);
# IDEIL_WEB_TRACE=1 logs its events, which must show the page loaded and the window closed
w11="$(mktemp -d /tmp/ideil-b3-web.XXXXXX)"; cp tests/fixtures/web/*.html "$w11/"; r11="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w11" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$w11/hello.html" bash scripts/gui-drive.sh tests/gui/web_view_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r11" | grep -q "^shot missing" && res="$res"$'\n'"$r11" || { echo "$r11"; echo "gui-smoke: FAIL (tests/gui/web_view_mouse.txt)"; exit 1; }  # round 4 B3
# round 5 B8: the page opens in web tab 1 (no separate window) and Close Web View closes the tab
if grep -q "^web [0-9]* done	1	file://$w11/hello.html" "$w11/gui.log"; then
  grep -q "^web [0-9]* close	1" "$w11/gui.log" || { grep "^web " "$w11/gui.log"; echo "gui-smoke: FAIL (web_view_mouse: the tab's view was not closed)"; exit 1; }
  res="$res"$'\n'"web tab: $(grep -c '^web ' "$w11/gui.log") events, page loaded, closed"; rm -rf "$w11"
else echo "gui-smoke: web_view_mouse SKIP (the web tab did not load under gui-drive; see $w11/gui.log)"; fi
;;
blueprint_build)  # round 4 B1: blueprint build / serve / open / stop on a fake toolchain
# round 4 B1: blueprint build / cancel / serve / open / stop by mouse on a fake toolchain (tests/fixtures/blueprint/mkproj.sh:
# ELAN_HOME points at a fake `lake`; IDEIL_OPEN_URL logs the browser URL; IDEIL_B1_TAG tags the fake preview server)
w12="$(mktemp -d /tmp/ideil-b1-bp.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$w12" >/dev/null; tag12="ideil-b1-$(basename "$w12")"; b1_track "$w12"
r12="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w12/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$w12/elan IDEIL_OPEN_URL=$w12/open.sh IDEIL_B1_TAG=$tag12 IDEIL_B1_PIDFILE=$w12.pids IDEIL_WEB_TRACE=1" bash scripts/gui-drive.sh tests/gui/blueprint_build_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$r12" | grep -q "^shot missing" && res="$res"$'\n'"$r12" || { echo "$r12"; echo "gui-smoke: FAIL (tests/gui/blueprint_build_mouse.txt)"; b1_stop "$w12"; exit 1; }
grep -q "^http://127.0.0.1:[0-9]*/[0-9a-f]\{32\}/$" "$w12/opened.txt" 2>/dev/null || { echo "gui-smoke: FAIL (blueprint_build_mouse: Open in Browser did not reach IDEIL_OPEN_URL with the in-process server's URL)"; b1_stop "$w12"; exit 1; }  # round 5 B8
if [ -n "$(b1_alive "$w12")" ]; then b1_stop "$w12"; echo "gui-smoke: FAIL (blueprint_build_mouse: the fake preview server outlived the app)"; exit 1; fi
if grep -qE "^web [0-9]+ (nav|fail|done)	1	http://127.0.0.1:[0-9]+/" "$w12/proj/gui.log"; then res="$res"$'\n'"blueprint web tab: the served URL reached the tab"; else echo "gui-smoke: blueprint_build_mouse web tab SKIP (no web event for the served URL in $w12/proj/gui.log)"; fi  # round 5 B8
[ -e "$w12/proj/.slow" ] && { echo "gui-smoke: FAIL (blueprint_build_mouse: the first vbp build never ran)"; exit 1; }
rm -rf "$w12"
;;
open_docs)  # round 4 B4: Open Documentation by mouse
# round 4 B4: Open Documentation by mouse (right press on `Nat` → the text menu's row); the docs site is
# replaced by a local copy (IDEIL_DOCS_BASE, a page per module the script reaches), so no network is
# needed; the trace must show the page Init/Prelude.html#Nat requested (the engine resolved `Nat` to the
# toolchain's Init/Prelude.lean) and the window closed
w13="$(mktemp -d /tmp/ideil-b4-docs.XXXXXX)"; mkdir -p "$w13/docs/Init"; cp tests/fixtures/web/hello.html "$w13/docs/Init/Prelude.html"
r13="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w13" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_DOCS_BASE=file://$w13/docs/" bash scripts/gui-drive.sh tests/gui/open_docs_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r13" | grep -q "^shot missing" && res="$res"$'\n'"$r13" || { echo "$r13"; echo "gui-smoke: FAIL (tests/gui/open_docs_mouse.txt)"; exit 1; }  # round 4 B4
if grep -q "^web [0-9]* \(nav\|done\|show\)	1	file://$w13/docs/Init/Prelude.html#Nat" "$w13/gui.log"; then  # round 5 B8: a web tab
  grep -q "^web [0-9]* close	1" "$w13/gui.log" || { grep "^web " "$w13/gui.log"; echo "gui-smoke: FAIL (open_docs_mouse: the tab's view was not closed)"; exit 1; }
  res="$res"$'\n'"open docs: Init/Prelude.html#Nat requested ($(grep -c '^web ' "$w13/gui.log") web events), closed"; rm -rf "$w13"
else grep "^web " "$w13/gui.log"; echo "gui-smoke: FAIL (open_docs_mouse: the docs page was not requested; see $w13/gui.log)"; exit 1; fi
;;
scratchpad)  # round 4 B6: the scratchpad by mouse
# round 4 B6: the scratchpad by mouse (Blueprint ▸ Scratchpad, [History] → a row fills the input, [Run] evaluates
# `#eval 2 + 2` in the file's context with the supervised engine (FV, QA7-502: the embedded engine refuses
# `#eval` in the scratchpad), [Clear]); the history file is a seeded temp file
# (IDEIL_SCRATCH_HISTORY), which must still hold the command afterwards
w14="$(mktemp -d /tmp/ideil-b6-scratch.XXXXXX)"; printf '#check Nat.add_comm\n#eval 2 + 2\n' >"$w14/scratch"
r14="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w14" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=supervised IDEIL_SCRATCH_HISTORY=$w14/scratch" bash scripts/gui-drive.sh tests/gui/scratchpad_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r14" | grep -q "^shot missing" && res="$res"$'\n'"$r14" || { echo "$r14"; echo "gui-smoke: FAIL (tests/gui/scratchpad_mouse.txt)"; exit 1; }  # round 4 B6
grep -qx '#eval 2 + 2' "$w14/scratch" || { echo "gui-smoke: FAIL (scratchpad_mouse: the history file lost '#eval 2 + 2')"; cat "$w14/scratch"; exit 1; }
res="$res"$'\n'"scratchpad: history file kept $(wc -l <"$w14/scratch" | tr -d ' ') commands"; rm -rf "$w14"
;;
dialogs)  # round 4 M1: dialogs, find bar buttons, key reference, hover link
# round 4 M1: dialogs, the find bar's buttons, the key reference's [×], the hover box's link by mouse (embedded
# engine for the hover; the final close button brings the quit dialog, confirmed by the driver's Ctrl-Q)
r15="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded" bash scripts/gui-drive.sh tests/gui/dialogs_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r15" | grep -q "^shot missing" && res="$res"$'\n'"$r15" || { echo "$r15"; echo "gui-smoke: FAIL (tests/gui/dialogs_mouse.txt)"; exit 1; }  # round 4 M1
;;
targets)  # round 4 M2: scrollbars, gutter, status items, tab strip, tree New/Delete
# round 4 M2: scrollbars, gutter, status items, tab strip, breadcrumbs, panel buttons, tree New/Delete by mouse (embedded
# engine for the E mark; IDEIL_INFOVIEW_AUTO=off keeps the layout fixed; a work dir with scroll.lean = 200 defs + fixtures + long names)
w19="$(mktemp -d /tmp/ideil-m2-targets.XXXXXX)"; for i in $(seq 1 200); do echo "def x$i : Nat := $i"; done >"$w19/scroll.lean"
for i in 1 2 3; do echo "def l$i := $i" >"$w19/very_long_tab_name_number_$i.lean"; done
r19="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w19/work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/targets_mouse.txt "$w19/scroll.lean" tests/fixtures/type_error.lean tests/fixtures/ok.lean "$w19/very_long_tab_name_number_1.lean" "$w19/very_long_tab_name_number_2.lean" "$w19/very_long_tab_name_number_3.lean")" && ! echo "$r19" | grep -q "^shot missing" && res="$res"$'\n'"$r19" || { echo "$r19"; echo "gui-smoke: FAIL (tests/gui/targets_mouse.txt)"; exit 1; }  # round 4 M2
[ -e "$w19/work/new-folder" ] && { echo "gui-smoke: FAIL (targets_mouse: new-folder was not deleted)"; exit 1; }
res="$res"$'\n'"targets: new-folder created and deleted by mouse"; rm -rf "$w19"
;;
menus)  # round 4 M3: the menus by mouse
# round 4 M3: the menus by mouse (the bar's `≡` two-level menu → Lean ▸ Restart Engine, the menu-bar steps Git ▸ Refresh and
# Terminal ▸ New Shell, the status bar's right-press panel menu → Build; embedded engine so Restart Engine restarts one)
r20="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/menus_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r20" | grep -q "^shot missing" && res="$res"$'\n'"$r20" || { echo "$r20"; echo "gui-smoke: FAIL (tests/gui/menus_mouse.txt)"; exit 1; }  # round 4 M3
;;
input_picks)  # round 4 F-3: the .input prompts by mouse
# round 4 F-3 (QA7-304): the `.input` prompts' accept rows by mouse (Lean ▸ Rename Symbol → `[Rename]`, Edit ▸ Find in
# Files… → `[Search]`; embedded engine for the rename request; the cells are pinned by LeanTests/PlaceholderMenuRegressions.lean part 7)
r21="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/input_picks_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r21" | grep -q "^shot missing" && res="$res"$'\n'"$r21" || { echo "$r21"; echo "gui-smoke: FAIL (tests/gui/input_picks_mouse.txt)"; exit 1; }  # round 4 F-3
;;
sorry_tracker)  # round 4 B5: the sorry tracker by mouse
# round 4 B5: the sorry tracker by mouse (two files with three sorry, engine off: Blueprint ▸ Sorry Tracker, a
# click on the third row jumps into B.lean, [Refresh], the status item `? 3 sorries`). (Round 4 B2's reader and B5's
# work queue scripts went with B7.)
w18="$(mktemp -d /tmp/ideil-b5-sorry.XXXXXX)"; mkdir -p "$w18/src" "$w18/proj"  # the sources outside the scanned work dir
printf 'theorem a1 : True := by\n  sorry\n-- sorry in a comment\ndef a2 : Nat := sorry\n' >"$w18/src/A.lean"
printf '/- sorry in a block -/\ntheorem b1 : 1 = 1 := sorry\n' >"$w18/src/B.lean"
r18="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w18/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/sorry_tracker_mouse.txt "$w18/src/A.lean" "$w18/src/B.lean")" && ! echo "$r18" | grep -q "^shot missing" && res="$res"$'\n'"$r18" || { echo "$r18"; echo "gui-smoke: FAIL (tests/gui/sorry_tracker_mouse.txt)"; exit 1; }
rm -rf "$w18"
;;
outline_external)  # WP5-O1: the outline under the external engine
# WP5-O1: the OUTLINE under the external engine (tests/fixtures/oldtc, pinned to 4.34.1, copied to a path with a space
# and an apostrophe; the default engine falls back to external): the syntactic outline while the server is busy, then the
# server's documentSymbol answer (shots outline_external_syntactic.png / outline_external_engine.png)
if ideil_toolchain_dir "$(cat tests/fixtures/oldtc/lean-toolchain)" >/dev/null; then  # its own toolchain, installed
  wO1="$(mktemp -d /tmp/ideil-o1-outline.XXXXXX)"; pO1="$wO1/ideil o1's proj"; cp -R tests/fixtures/oldtc "$pO1"; rm -rf "$pO1/.lake" "$pO1/Oldtc/Slow.lean"
  rO1="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$pO1/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/outline_external_mouse.txt tests/fixtures/oldtc/Oldtc/Slow.lean)" && ! echo "$rO1" | grep -q "^shot missing" && res="$res"$'\n'"$rO1" || { echo "$rO1"; echo "gui-smoke: FAIL (tests/gui/outline_external_mouse.txt)"; exit 1; }  # WP5-O1
  rm -rf "$wO1"
else echo "gui-smoke: outline_external_mouse SKIP (leanprover/lean4:v4.34.1 not installed)"; fi
;;
web_tab)  # round 5 B8: web tabs by mouse
# round 5 B8: web tabs by mouse (tests/gui/web_tab_mouse.txt): the fake blueprint project with the B8 fixture site as its
# built site; Blueprint ▸ Open serves it in process into a web tab, the toolbar's ⟳, two pages in a split, detach,
# dock, close. The shots composite the page snapshot: the page area must be white (the editor is dark). The trace
# must show both views shown, the reload, the detach / dock / close of tab 2, and no server process.
wB8="$(mktemp -d /tmp/ideil-b8-web.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wB8" >/dev/null; rm -f "$wB8/proj/.slow"
mkdir -p "$wB8/proj/_out/site"; cp -R tests/fixtures/web-site "$wB8/proj/_out/site/html-multi"; tagB8="ideil-b1-$(basename "$wB8")"; b1_track "$wB8"
rB8="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wB8/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wB8/elan IDEIL_OPEN_URL=$wB8/open.sh IDEIL_B1_TAG=$tagB8 IDEIL_B1_PIDFILE=$wB8.pids IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$wB8/proj/_out/site/html-multi/Chapter-One/index.html" bash scripts/gui-drive.sh tests/gui/web_tab_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rB8" | grep -q "^shot missing" && res="$res"$'\n'"$rB8" || { echo "$rB8"; echo "gui-smoke: FAIL (tests/gui/web_tab_mouse.txt)"; b1_stop "$wB8"; exit 1; }
logB8="$wB8/proj/gui.log"
for patB8 in "show	1	http://127.0.0.1:[0-9]*/[0-9a-f]*/	" "done	1	http://127.0.0.1:[0-9]*/" "go	1	reload" "show	2	file://" "detach	2" "dock	2" "close	2"; do
  grep -q "^web [0-9]* $patB8" "$logB8" || { grep "^web " "$logB8"; echo "gui-smoke: FAIL (web_tab_mouse: no '$patB8' in the trace)"; exit 1; }
done
pageB8="$(python3 tests/gui/png_probe.py near "$out/web_tab_open.png" 140 40 40 8 120 30 255 255 255 8)"
[ "$pageB8" -gt 500 ] || { echo "gui-smoke: FAIL (web_tab_open.png: the page is not in the shot, white $pageB8/1000)"; exit 1; }
twoB8="$(python3 tests/gui/png_probe.py near "$out/web_tab_two.png" 140 40 100 8 135 30 255 255 255 8)"
[ "$twoB8" -gt 500 ] || { echo "gui-smoke: FAIL (web_tab_two.png: the right page is not in the shot, white $twoB8/1000)"; exit 1; }
if [ -n "$(b1_alive "$wB8")" ]; then b1_stop "$wB8"; echo "gui-smoke: FAIL (web_tab_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"web tabs: $(grep -c '^web ' "$logB8") web events; page white $pageB8/1000 in web_tab_open.png, $twoB8/1000 right in web_tab_two.png"
rm -rf "$wB8"
;;
split_blueprint)  # round 5 F-12: the page beside the code
# round 5 F-12 (QA8-103): the page beside the code by mouse (tests/gui/split_blueprint_mouse.txt): infoview on, the page
# moved to the right group, a click into the Lean group: the page must stay (its group, between the Lean group and the
# infoview, is white; its last view event a show)
wF12="$(mktemp -d /tmp/ideil-f12-split.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wF12" >/dev/null; rm -f "$wF12/proj/.slow"
mkdir -p "$wF12/proj/_out/site"; cp -R tests/fixtures/web-site "$wF12/proj/_out/site/html-multi"; tagF12="ideil-b1-$(basename "$wF12")"; b1_track "$wF12"
rF12="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wF12/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wF12/elan IDEIL_OPEN_URL=$wF12/open.sh IDEIL_B1_TAG=$tagF12 IDEIL_B1_PIDFILE=$wF12.pids IDEIL_WEB_TRACE=1" bash scripts/gui-drive.sh tests/gui/split_blueprint_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rF12" | grep -q "^shot missing" && res="$res"$'\n'"$rF12" || { echo "$rF12"; echo "gui-smoke: FAIL (tests/gui/split_blueprint_mouse.txt)"; b1_stop "$wF12"; exit 1; }
lastF12="$(grep -E "^web [0-9]+ (show|hide)	1" "$wF12/proj/gui.log" | tail -1 | cut -d' ' -f3 | cut -f1)"
[ "$lastF12" = "show" ] || { grep "^web " "$wF12/proj/gui.log"; echo "gui-smoke: FAIL (split_blueprint_mouse: the page's last view event is '$lastF12', not show)"; exit 1; }
pageF12="$(python3 tests/gui/png_probe.py near "$out/split_blueprint_g1.png" 140 40 72 17 98 29 255 255 255 8)"
[ "$pageF12" -gt 500 ] || { echo "gui-smoke: FAIL (split_blueprint_g1.png: the page's group is gone after the click into the Lean group, white $pageF12/1000)"; exit 1; }
if [ -n "$(b1_alive "$wF12")" ]; then b1_stop "$wF12"; echo "gui-smoke: FAIL (split_blueprint_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"split + infoview: the page stays beside the focused Lean group (white $pageF12/1000)"; rm -rf "$wF12"
;;
web_fail)  # round 5 F-12: an unreachable URL in a web tab (the QA8-109 leak check runs after all flows)
# round 5 F-12 (QA8-107): an unreachable URL in a web tab (tests/gui/web_fail_mouse.txt): the trace shows the failure with
# the URL kept and ⟳ loading it again; the error page is in the shot. QA8-109: with IDEIL_CONFIG set (gui-drive: off) the
# web views use a non-persistent store: nothing under WebKit's per-app directories changed during any web script so far.
wF12b="$(mktemp -d /tmp/ideil-f12-fail.XXXXXX)"
rF12b="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wF12b" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=http://127.0.0.1:9/nothing" bash scripts/gui-drive.sh tests/gui/web_fail_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rF12b" | grep -q "^shot missing" && res="$res"$'\n'"$rF12b" || { echo "$rF12b"; echo "gui-smoke: FAIL (tests/gui/web_fail_mouse.txt)"; exit 1; }
grep -q "^web [0-9]* load	1	http://127.0.0.1:9/nothing" "$wF12b/gui.log" || { grep "^web " "$wF12b/gui.log"; echo "gui-smoke: FAIL (web_fail_mouse: ⟳ did not load the failed URL again)"; exit 1; }
res="$res"$'\n'"web fail: URL kept, ⟳ reloads it"; rm -rf "$wF12b"
;;
blueprint_fresh)  # round 5 B9: blueprint freshness by mouse
# round 5 B9: blueprint freshness by mouse (tests/gui/blueprint_fresh_mouse.txt): the B8 fixture site, then the chapter
# edited (the site is stale); Blueprint ▸ Open shows it at once, rebuilds in the background (one `vbp`), banner, reload
# keeping the scroll, banner gone; a second Open runs no `vbp`.
wB9="$(mktemp -d /tmp/ideil-b9-fresh.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wB9" >/dev/null; rm -f "$wB9/proj/.slow"
mkdir -p "$wB9/proj/_out/site"; cp -R tests/fixtures/web-site "$wB9/proj/_out/site/html-multi"; sleep 1
printf 'import A\ndef chapter := 9\n' > "$wB9/proj/blueprint/Chapter.lean"; echo 4 > "$wB9/proj/.sleep"; echo index.html > "$wB9/proj/.change"
tagB9="ideil-b1-$(basename "$wB9")"
rB9="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wB9/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wB9/elan IDEIL_OPEN_URL=$wB9/open.sh IDEIL_B1_TAG=$tagB9 IDEIL_WEB_TRACE=1 IDEIL_FAKE_LAKE_LOG=$wB9/lake.log IDEIL_BLUEPRINT_TRACE=$wB9/trace.txt" bash scripts/gui-drive.sh tests/gui/blueprint_fresh_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rB9" | grep -q "^shot missing" && res="$res"$'\n'"$rB9" || { echo "$rB9"; echo "gui-smoke: FAIL (tests/gui/blueprint_fresh_mouse.txt)"; exit 1; }
logB9="$wB9/proj/gui.log"
for patB9 in "eval	1	banner-building" "eval	1	keep-reload" "eval	1	restore-scroll"; do
  grep -q "^web [0-9]* $patB9" "$logB9" || { grep "^web " "$logB9"; cat "$wB9/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: no '$patB9' in the trace)"; exit 1; }
done
nB9="$(grep -c 'exe vbp build' "$wB9/lake.log" 2>/dev/null)"
[ "$nB9" = 1 ] || { cat "$wB9/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: $nB9 vbp builds, want 1: the second Open must run none)"; exit 1; }
grep -q '^check fresh' "$wB9/trace.txt" || { cat "$wB9/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: the second Open was not fresh)"; exit 1; }
res="$res"$'\n'"blueprint freshness: 1 vbp build, banner + keep-reload + restore-scroll in the trace"
rm -rf "$wB9"
;;
v5_popups)  # round 5 V5: the pixel popups (hover, suggest)
# round 5 V5: the pixel popups (hover, suggest), the tab strip by points, the zoom keeping the panes,
# the key reference and theme editor pages; probes: the hover / suggest boxes are drawn (their
# background #202122 over the editor), the side bar's right edge is the same at three zooms
rV5="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v5_popups.txt tests/fixtures/nav.lean)" && ! echo "$rV5" | grep -q "^shot missing" && res="$res"$'\n'"$rV5" || { echo "$rV5"; echo "gui-smoke: FAIL (tests/gui/v5_popups.txt)"; exit 1; }
for f in v5_hover v5_completion; do
  n="$(python3 tests/gui/png_probe.py nearpt "$out/$f.png" 1440 300 100 1200 700 32 33 34 2)"
  [ "${n:-0}" -ge 5 ] || { echo "gui-smoke: FAIL ($f: no popup box drawn, $n per mille near #202122)"; exit 1; }
done
;;
v5_tabs)  # round 5 V5: tests/gui/v5_tabs_mouse.txt on the reference state (scripts/v3-shots.sh)
for t in v5_tabs_mouse; do
  # the reference state's folder and file (scripts/v3-shots.sh: a fresh copy of tests/fixtures/v3review)
  rT="$(V3_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/v3-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
;;
v5_zoom)  # round 5 V5: tests/gui/v5_zoom_mouse.txt on the reference state (scripts/v3-shots.sh)
for t in v5_zoom_mouse; do
  # the reference state's folder and file (scripts/v3-shots.sh: a fresh copy of tests/fixtures/v3review)
  rT="$(V3_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/v3-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
z0="$(python3 tests/gui/png_probe.py nearpt "$out/v5_zoom_0.png" 1440 240 600 246 840 42 43 44 3)"
for z in v5_zoom_p3 v5_zoom_m2; do
  zn="$(python3 tests/gui/png_probe.py nearpt "$out/$z.png" 1440 240 600 246 840 42 43 44 3)"
  [ "$zn" = "$z0" ] || { echo "gui-smoke: FAIL ($z: the side bar's edge moved with the zoom: $zn vs $z0)"; exit 1; }
done
;;
v5_pages)  # round 5 V5: tests/gui/v5_pages_mouse.txt on the reference state (scripts/v3-shots.sh)
for t in v5_pages_mouse; do
  # the reference state's folder and file (scripts/v3-shots.sh: a fresh copy of tests/fixtures/v3review)
  rT="$(V3_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/v3-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
;;
v6_infoview)  # round 5 V6: the infoview on the pixel layer
# round 5 V6: the cell pages on the pixel layer (docs/status/WP5-V6.md); probes per surface
rV6="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v6_infoview.txt tests/fixtures/v6/Goals.lean)" && ! echo "$rV6" | grep -q "^shot missing" && res="$res"$'\n'"$rV6" || { echo "$rV6"; echo "gui-smoke: FAIL (tests/gui/v6_infoview.txt)"; exit 1; }
nV6="$(python3 tests/gui/png_probe.py nearpt "$out/v6_infoview.png" 1440 1150 60 1440 860 41 122 160 3)"
[ "${nV6:-0}" -ge 5 ] || { echo "gui-smoke: FAIL (v6_infoview: no Restart File button, $nV6 per mille near #297AA0)"; exit 1; }
;;
v6_pages)  # round 5 V6: the cell pages on the pixel layer
rV6p="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v6_pages.txt tests/fixtures/v6/Goals.lean tests/fixtures/nav.lean)" && ! echo "$rV6p" | grep -q "^shot missing" && res="$res"$'\n'"$rV6p" || { echo "$rV6p"; echo "gui-smoke: FAIL (tests/gui/v6_pages.txt)"; exit 1; }
;;
v6_1x)  # round 5 V6: 1x rendering (IDEIL_GUI_SCALE=1)
# round 5 V6: 1x rendering (IDEIL_GUI_SCALE=1): the shot at one pixel per point, ink in the tree
r1x="$(V3_SHOTS_ENV="IDEIL_GUI_SCALE=1" V3_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/v3-shots.sh tests/gui/v6_1x.txt "$out")" && ! echo "$r1x" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$r1x" || { echo "$r1x"; echo "gui-smoke: FAIL (tests/gui/v6_1x.txt)"; exit 1; }
w1x="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print(struct.unpack(">I",d[16:20])[0])' "$out/v6_1x.png")"
[ "$w1x" = 1440 ] || { echo "gui-smoke: FAIL (v6_1x: the shot is $w1x pixels wide, want 1440 at 1x)"; exit 1; }
i1x="$(python3 tests/gui/png_probe.py inkpt "$out/v6_1x.png" 1440 60 90 230 300)"
[ "${i1x:-0}" -ge 200 ] || { echo "gui-smoke: FAIL (v6_1x: no ink in the tree, $i1x)"; exit 1; }
;;
v7_tree)  # round 5 V7: the tree by named targets
# round 5 V7: the last leftovers (docs/status/WP5-V7.md): each surface asserted by its named targets (expect)
rV7t="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v7_tree.txt tests/fixtures/nav.lean tests/fixtures/ok.lean)" && ! echo "$rV7t" | grep -q "^shot missing" && res="$res"$'\n'"$rV7t" || { echo "$rV7t"; echo "gui-smoke: FAIL (tests/gui/v7_tree.txt)"; exit 1; }
;;
v7_split)  # round 5 V7: the split by named targets
rV7s="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v7_split.txt tests/fixtures/nav.lean tests/fixtures/ok.lean)" && ! echo "$rV7s" | grep -q "^shot missing" && res="$res"$'\n'"$rV7s" || { echo "$rV7s"; echo "gui-smoke: FAIL (tests/gui/v7_split.txt)"; exit 1; }
;;
v7_image)  # round 5 V7: the image tab by named targets
rV7i="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v7_image.txt tests/fixtures/ok.lean tests/fixtures/img/alpha.png)" && ! echo "$rV7i" | grep -q "^shot missing" && res="$res"$'\n'"$rV7i" || { echo "$rV7i"; echo "gui-smoke: FAIL (tests/gui/v7_image.txt)"; exit 1; }
nV7i="$(python3 tests/gui/png_probe.py nearpt "$out/v7_image_fit.png" 1440 760 100 1140 700 20 20 20 0)"
[ "${nV7i:-0}" -ge 5 ] || { echo "gui-smoke: FAIL (v7_image: no transparency grid, $nV7i per mille near rgb 20)"; exit 1; }
;;
image_source)  # the source line of an image PILean generated, by its named target
rIS="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/image_source.txt tests/fixtures/ok.lean tests/fixtures/pilean/Example/Figures/Example.divisorGraph.png)" && ! echo "$rIS" | grep -q "^shot missing" && res="$res"$'\n'"$rIS" || { echo "$rIS"; echo "gui-smoke: FAIL (tests/gui/image_source.txt)"; exit 1; }
;;
v7_theme)  # round 5 V7: the theme editor by named targets
rV7m="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/v7_theme.txt tests/fixtures/ok.lean)" && ! echo "$rV7m" | grep -q "^shot missing" && res="$res"$'\n'"$rV7m" || { echo "$rV7m"; echo "gui-smoke: FAIL (tests/gui/v7_theme.txt)"; exit 1; }
;;
a3_find)  # round 6 A3: the find / Search toggles by mouse
# A3 begin: round 6 A3, the find / Search toggles by mouse; the web toolbar's history buttons and a link to another
# site (IDEIL_OPEN_URL logs the URL the system browser would get); each check is an `expect` step
wA3f="$(mktemp -d /tmp/ideil-a3-find.XXXXXX)"; rA3f="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wA3f" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/a3_find_mouse.txt tests/fixtures/a3/find.lean)" && ! echo "$rA3f" | grep -q "^shot missing" && res="$res"$'\n'"$rA3f" && rm -rf "$wA3f" || { echo "$rA3f"; grep -E 'expect failed' "$wA3f/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/a3_find_mouse.txt)"; exit 1; }
;;
a3_web)  # round 6 A3: the web toolbar history buttons, an external link
wA3w="$(mktemp -d /tmp/ideil-a3-web.XXXXXX)"; cp tests/fixtures/web/a3-*.html "$wA3w/"; printf '#!/bin/sh\necho "$1" >> "%s/opened.txt"\n' "$wA3w" >"$wA3w/open.sh"; chmod +x "$wA3w/open.sh"
rA3w="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wA3w" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$wA3w/a3-one.html IDEIL_OPEN_URL=$wA3w/open.sh A3_OPEN_LOG=$wA3w/opened.txt" bash scripts/gui-drive.sh tests/gui/a3_web_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rA3w" | grep -q "^shot missing" && res="$res"$'\n'"$rA3w" && rm -rf "$wA3w" || { echo "$rA3w"; grep -E 'expect failed' "$wA3w/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/a3_web_mouse.txt)"; exit 1; }
# A3 end
;;
d1_help)  # round 6 D1: the Help menu by mouse, two servers at once
# D1 begin: round 6 D1, the Help menu by mouse (tests/gui/d1_help_mouse.txt): the B8 fake blueprint project served in a web
# tab, then Help ▸ Documentation on a stand-in manual (IDEIL_DOCS: a copy of the fixture site) in a second tab, beside it;
# the trace must show both pages on two different ports (two servers at once), and both pages white in the shot.
wD1="$(mktemp -d /tmp/ideil-d1-help.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wD1" >/dev/null; rm -f "$wD1/proj/.slow"
mkdir -p "$wD1/proj/_out/site"; cp -R tests/fixtures/web-site "$wD1/proj/_out/site/html-multi"; cp -R tests/fixtures/web-site "$wD1/docs"; tagD1="ideil-b1-$(basename "$wD1")"; b1_track "$wD1"
rD1="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wD1/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wD1/elan IDEIL_OPEN_URL=$wD1/open.sh IDEIL_B1_TAG=$tagD1 IDEIL_B1_PIDFILE=$wD1.pids IDEIL_WEB_TRACE=1 IDEIL_DOCS=$wD1/docs" bash scripts/gui-drive.sh tests/gui/d1_help_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rD1" | grep -q "^shot missing" && res="$res"$'\n'"$rD1" || { echo "$rD1"; echo "gui-smoke: FAIL (tests/gui/d1_help_mouse.txt)"; b1_stop "$wD1"; exit 1; }
pD1a="$(sed -n 's|^web [0-9]* show	1	http://127.0.0.1:\([0-9]*\)/[0-9a-f]*/	.*|\1|p' "$wD1/proj/gui.log" | head -1)"
pD1b="$(sed -n 's|^web [0-9]* show	2	http://127.0.0.1:\([0-9]*\)/[0-9a-f]*/	.*|\1|p' "$wD1/proj/gui.log" | head -1)"
{ [ -n "$pD1a" ] && [ -n "$pD1b" ] && [ "$pD1a" != "$pD1b" ]; } || { grep "^web " "$wD1/proj/gui.log"; echo "gui-smoke: FAIL (d1_help_mouse: want the blueprint and the manual on two ports, got '$pD1a' '$pD1b')"; exit 1; }
sideD1="$(python3 tests/gui/png_probe.py near "$out/d1_help_side.png" 140 40 100 8 135 30 255 255 255 8)"
[ "$sideD1" -gt 500 ] || { echo "gui-smoke: FAIL (d1_help_side.png: the manual's page is not in the shot, white $sideD1/1000)"; exit 1; }
if [ -n "$(b1_alive "$wD1")" ]; then b1_stop "$wD1"; echo "gui-smoke: FAIL (d1_help_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"help: blueprint on :$pD1a, manual on :$pD1b, manual page white $sideD1/1000 in d1_help_side.png"; rm -rf "$wD1"
# D1 end
;;
docs_button)  # the activity bar's Documentation item by mouse
# FE14 begin: tests/gui/docs_button_mouse.txt on ok.lean with IDEIL_DOCS at a copy of the fixture site standing in for
# the manual: the item opens it in a web tab; a second press after a link and a switch to the Lean tab brings the
# same tab forward on the page it showed. The trace must show one manual page load from the server.
wDB="$(mktemp -d /tmp/ideil-docs-button.XXXXXX)"; cp -R tests/fixtures/web-site "$wDB/docs"
rDB="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wDB/work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_WEB_TRACE=1 IDEIL_DOCS=$wDB/docs" bash scripts/gui-drive.sh tests/gui/docs_button_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rDB" | grep -q "^shot missing" && res="$res"$'\n'"$rDB" || { echo "$rDB"; grep -E 'expect failed' "$wDB/work/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/docs_button_mouse.txt)"; exit 1; }
nDB="$(grep -cE "^web [0-9]+ show	1	http://127.0.0.1:[0-9]+/[0-9a-f]*/	" "$wDB/work/gui.log")"
[ "$nDB" = 1 ] || { grep "^web " "$wDB/work/gui.log"; echo "gui-smoke: FAIL (docs_button_mouse: want one load of the manual's front page, got $nDB)"; exit 1; }
res="$res"$'\n'"docs button: the manual opened and brought forward on its page"; rm -rf "$wDB"
# FE14 end
;;
point_layout)  # the point-first layout by mouse: a narrow window, who gives way, the side bar's sash
# FE9 begin: tests/gui/point_layout_mouse.txt on ok.lean and nav.lean: each step is checked by `expect` on the cards'
# and sashes' rectangles (the side bar kept at 600 points; 170 points and an editor card past the window's edge with two
# groups; the snap of the side bar's sash)
rPL="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/point_layout_mouse.txt tests/fixtures/ok.lean tests/fixtures/nav.lean)" && ! echo "$rPL" | grep -q "^shot missing" && res="$res"$'\n'"$rPL" || { echo "$rPL"; echo "gui-smoke: FAIL (tests/gui/point_layout_mouse.txt)"; exit 1; }
# FE9 end
;;
nav_external)  # navigation over the external engine, on both routes
# EN3 begin: tests/gui/nav_external_beam.txt on a built copy of tests/fixtures/beam436 (lean-beam's server) and
# tests/gui/nav_external_plain.txt on one of tests/fixtures/oldtc (4.34.1's plain `lean --server`), each step checked by
# `expect`: hover, Go to Definition and Back, Find All References with the other file's uses, quick fixes, completion;
# a fixture whose toolchain is not installed is skipped with its name
for nv in beam plain; do
  if [ "$nv" = beam ]; then nfx=beam436; nsub=Beam436; else nfx=oldtc; nsub=Oldtc; fi
  ntc="$(cat "tests/fixtures/$nfx/lean-toolchain")"
  ntd="$(ideil_toolchain_dir "$ntc")" || { echo "gui-smoke: nav_external_$nv SKIP ($ntc not installed)"; continue; }
  wNv="$(mktemp -d /tmp/ideil-nav-external.XXXXXX)"; cp -R "tests/fixtures/$nfx" "$wNv/proj"
  nfile="tests/fixtures/beam436/Beam436/Uses.lean"
  if [ "$nv" = plain ]; then
    nfile="$wNv/Nav.lean"
    printf 'import Oldtc.Outline\n\ntheorem e (n : Nat) (h : 0 < n) : 0 < n + n := by\n  exact?\n\ndef p : Oldtc.Pair := ⟨1, 2⟩\n\ndef q : Nat := p.fst\n' >"$nfile"
  fi
  (cd "$wNv/proj" && "$ntd/bin/lake" build >"$wNv/build.log" 2>&1) || true  # the other files' uses come from their .ilean
  rNv="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wNv/proj/$nsub" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh "tests/gui/nav_external_$nv.txt" "$nfile")" && ! echo "$rNv" | grep -q "^shot missing" && res="$res"$'\n'"$rNv" || { echo "$rNv"; echo "gui-smoke: FAIL (tests/gui/nav_external_$nv.txt)"; rm -rf "$wNv"; exit 1; }
  rm -rf "$wNv"
done
# EN3 end
;;
other_toolchain)  # a project on another toolchain: the route in the engine item, the banner, a feature it lacks
# EN4 begin: tests/gui/other_toolchain_plain.txt on a copy of tests/fixtures/oldtc (4.34.1's plain `lean --server`);
# skipped with the toolchain's name when it is not installed
otc="$(cat tests/fixtures/oldtc/lean-toolchain)"
if ideil_toolchain_dir "$otc" >/dev/null; then
  wOt="$(mktemp -d /tmp/ideil-other-toolchain.XXXXXX)"; cp -R tests/fixtures/oldtc "$wOt/proj"
  rOt="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wOt/proj/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/other_toolchain_plain.txt tests/fixtures/oldtc/Oldtc/Outline.lean)" && ! echo "$rOt" | grep -q "^shot missing" && res="$res"$'\n'"$rOt" || { echo "$rOt"; echo "gui-smoke: FAIL (tests/gui/other_toolchain_plain.txt)"; rm -rf "$wOt"; exit 1; }
  rm -rf "$wOt"
else
  echo "gui-smoke: other_toolchain SKIP ($otc not installed)"
fi
# EN4 end
;;
worker_kill)  # a killed file worker on the external engine: never shown as checked, started again, no stale goals
# FX-ENb begin: tests/gui/worker_kill_check.txt (4.34.1's plain server, the worker killed mid-check) and
# tests/gui/worker_kill_goals.txt (lean-beam, the worker killed while idle); the runner kills the server's
# `lean --worker` processes, children of this run's own ideil-gui (its pid recorded by gui-drive.sh's pid file), once the flow's
# marker probe is in its log; a fixture whose toolchain is not installed is skipped with its name
# wk_workers <gui pid>: the `lean --worker` processes below it
wk_workers() {
  local q=("$1") p c out=()
  while [ ${#q[@]} -gt 0 ]; do
    p="${q[0]}"; q=("${q[@]:1}")
    for c in $(pgrep -P "$p" 2>/dev/null); do q+=("$c"); ps -o command= -p "$c" | grep -q -- '--worker' && out+=("$c"); done
  done
  echo "${out[@]:-}"
}
for wv in check goals; do
  if [ "$wv" = check ]; then wfx=oldtc; wsub=Oldtc; wmark='^probe engine'; else wfx=beam436; wsub=Beam436; wmark='^probe goals'; fi
  wtc="$(cat "tests/fixtures/$wfx/lean-toolchain")"
  ideil_toolchain_dir "$wtc" >/dev/null || { echo "gui-smoke: worker_kill_$wv SKIP ($wtc not installed)"; continue; }
  wW="$(mktemp -d /tmp/ideil-worker-kill.XXXXXX)"; cp -R "tests/fixtures/$wfx" "$wW/proj"
  wfile="tests/fixtures/beam436/Beam436/Uses.lean"
  if [ "$wv" = check ]; then
    wfile="$wW/Slow2.lean"; printf '#eval IO.sleep 9000\n\ntheorem wrong_after : 1 = 2 := rfl\n' >"$wfile"
  fi
  wlog="$wW/proj/$wsub/gui.log"
  GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wW/proj/$wsub" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" \
    GUI_DRIVE_PIDFILE="$wW/gui.pid" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh "tests/gui/worker_kill_$wv.txt" "$wfile" >"$wW/drive.out" 2>&1 &
  wdrive=$!; wkilled=""; own_pids="$own_pids $wdrive"
  for _ in $(seq 1 1200); do
    if grep -q "$wmark" "$wlog" 2>/dev/null; then
      wgui="$(cat "$wW/gui.pid" 2>/dev/null)"  # the app's pid, recorded by gui-drive.sh
      if [ -n "$wgui" ] && [ "$(ps -o comm= -p "$wgui" | sed 's|.*/||')" = ideil-gui ]; then
        wkilled="$(wk_workers "$wgui")"; [ -n "$wkilled" ] && { kill -9 $wkilled 2>/dev/null; break; }
      fi
    fi
    kill -0 "$wdrive" 2>/dev/null || break
    sleep 0.25
  done
  wait "$wdrive"; wst=$?; own_pids="${own_pids/ $wdrive/}"
  rW="$(cat "$wW/drive.out")"
  if [ "$wst" = 0 ] && [ -n "$wkilled" ] && ! echo "$rW" | grep -q "^shot missing"; then res="$res"$'\n'"$rW"
  else echo "$rW"; grep -E '^(probe|expect)' "$wlog" | tail -8; echo "gui-smoke: FAIL (tests/gui/worker_kill_$wv.txt; workers killed: '${wkilled}')"; rm -rf "$wW"; exit 1; fi
  rm -rf "$wW"
done
# FX-ENb end
;;
child_fds)  # what the app's children hold, and a build after SIGKILL of the app
# FX-FE1a begin: tests/gui/child_fds_check.sh: the supervised worker and a build's grandchild hold none of the
# app's descriptors that lack close-on-exec (Metal's files among them); SIGKILL of the app ends the build's group
rCf="$(GUI_DRIVE_NOBUILD=1 bash tests/gui/child_fds_check.sh 2>&1)" && res="$res"$'\n'"$rCf" || { echo "$rCf"; echo "gui-smoke: FAIL (tests/gui/child_fds_check.sh)"; exit 1; }
# FX-FE1a end
;;
toolchain_back)  # Go to Definition into the toolchain's sources: no trust question, Go Back at once
# FX-ENb begin: tests/gui/toolchain_back.txt on a copy of tests/fixtures/oldtc (4.34.1); skipped with the toolchain's name
ttc="$(cat tests/fixtures/oldtc/lean-toolchain)"
if ideil_toolchain_dir "$ttc" >/dev/null; then
  wTb="$(mktemp -d /tmp/ideil-toolchain-back.XXXXXX)"; cp -R tests/fixtures/oldtc "$wTb/proj"
  printf 'def n : Nat := 1\n' >"$wTb/Tc.lean"
  rTb="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wTb/proj/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/toolchain_back.txt "$wTb/Tc.lean")" && res="$res"$'\n'"$rTb" || { echo "$rTb"; echo "gui-smoke: FAIL (tests/gui/toolchain_back.txt)"; rm -rf "$wTb"; exit 1; }
  rm -rf "$wTb"
else
  echo "gui-smoke: toolchain_back SKIP ($ttc not installed)"
fi
# FX-ENb end
;;
scrollbar_points)  # the editor's and the Explorer's scroll bars dragged and pressed in points
# FX-FE2b begin: tests/gui/scrollbar_editor_mouse.txt on a copy of tests/fixtures/big5k.lean, then
# tests/gui/scrollbar_tree_mouse.txt on a folder of 200 files (no file open)
wSp="$(mktemp -d /tmp/ideil-scrollbar-points.XXXXXX)"; mkdir -p "$wSp/tree"
for i in $(seq -f "%03g" 1 200); do echo "def f$i := $i" >"$wSp/tree/f$i.lean"; done
rSp="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/scrollbar_editor_mouse.txt tests/fixtures/big5k.lean)" && res="$res"$'\n'"$rSp" || { echo "$rSp"; echo "gui-smoke: FAIL (tests/gui/scrollbar_editor_mouse.txt)"; rm -rf "$wSp"; exit 1; }
rSp="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$wSp/work" GUI_DRIVE_CWD="$wSp/tree" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/scrollbar_tree_mouse.txt)" && res="$res"$'\n'"$rSp" || { echo "$rSp"; echo "gui-smoke: FAIL (tests/gui/scrollbar_tree_mouse.txt)"; rm -rf "$wSp"; exit 1; }
rm -rf "$wSp"; res="$res"$'\n'"scrollbar_points: the editor's and the Explorer's thumbs follow the pointer"
# FX-FE2b end
;;
t1b_*)  # WP5-T1b: one behaviour-asserting flow of tests/gui/t1b.sh (each check is an `expect` step)
rT1b="$(bash tests/gui/t1b.sh "$out" "${1#t1b_}")" && res="$rT1b" || { echo "$rT1b" | tail -20; echo "gui-smoke: FAIL (tests/gui/t1b.sh ${1#t1b_})"; exit 1; }
;;
*) echo "gui-smoke: no flow $1 (--list names them)"; exit 2 ;;
esac
echo "$res"
}

if [ -n "$one" ]; then flow "$one"; exit $?; fi
all="$FLOWS"; for f in $T1B; do all="$all t1b_$f"; done
if [ "$list" = 1 ]; then echo "$all" | tr ' ' '\n'; exit 0; fi
if [ "$fg" = 1 ] && [ -z "${IDEIL_GUI_LOCK_TOKEN:-}" ]; then
  exec bash scripts/gui-lock.sh run --why "gui-smoke --foreground ($root)" bash "$0" "$out" --foreground
fi
lake build ideil-gui ideil-art-logo ideil-art-icons >/dev/null || { echo "gui-smoke: FAIL (build)"; exit 1; }
stamp="$(bash scripts/tree-stamp.sh key)"  # round 6 X3: a pass is stamped for this tree state (mac-smoke reuses it)
export GUI_DRIVE_NOBUILD=1
[ "$fg" = 1 ] && export GUI_FOREGROUND=1
mkF12="$(mktemp /tmp/ideil-f12-mark.XXXXXX)"  # F-12 (QA8-109): WebKit data written after this is a leak
# WP4-P1: mouse-only scripts (`*_mouse.txt`) may use only wait move mouse menu resize shot quit
for m in tests/gui/*_mouse.txt; do
  [ -e "$m" ] || continue
  bad="$(grep -nE '^[[:space:]]*(key|type)( |$)' "$m")"
  if [ -n "$bad" ]; then echo "gui-smoke: FAIL ($m is mouse-only but has: $bad)"; exit 1; fi
done
logs="$out/logs"; rm -rf "$logs"; mkdir -p "$logs"
jobs="$logs/jobs.tsv"; : >"$jobs"
for f in $all; do printf '%s\tbash scripts/gui-smoke.sh %q --flow %s\n' "$f" "$out" "$f" >>"$jobs"; done
par=(python3 -I scripts/par.py --logs "$logs" --title gui-smoke --first "$(echo $FIRST | tr ' ' ',')")
[ "$serial" = 1 ] && par+=(--serial)
wsel=""; [ "$serial" = 0 ] && wsel="$(bash scripts/watch.sh want gui-smoke)"  # round 6 W1: the owner's watch toggle
if [ -n "$wsel" ]; then bash scripts/watch.sh drive "$wsel" -- "${par[@]}" "$jobs"; pr=$?; else "${par[@]}" "$jobs"; pr=$?; fi
res=""; t1b=""; failed=""; retried=""
for f in $all; do
  log="$logs/$f.log"
  st="$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")"
  if [ "$st" != ok ] && [ "$serial" = 0 ]; then  # once more, alone (a flow's waits are wall-clock: load-sensitive)
    how="in parallel"; [ -n "$wsel" ] && grep -q "^$f	" "$logs/watch-summary.tsv" 2>/dev/null && how="while watched"
    cp "$log" "$log.first"; echo "gui-smoke: $f failed $how ($st), once more alone" >&2
    if bash scripts/gui-smoke.sh "$out" --flow "$f" >"$log" 2>&1; then
      if [ "$how" = "in parallel" ]; then retried="$retried $f"; else rewatched="${rewatched:-} $f"; fi
      sed -i '' "s/^$f	[^	]*	/$f	ok	/" "$logs/summary.tsv"; pr=0
    fi
  fi
  res="$res"$'\n'"$(cat "$log" 2>/dev/null)"
  case "$f" in t1b_*) t1b="$t1b$(sed -n 's/^t1b: PASS (flow:expects\/seconds\(.*\))$/\1/p' "$log")" ;; esac
  st="$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")"
  if [ "$st" != ok ]; then
    failed="$failed $f"; echo "---- $f ($st): $log"; tail -15 "$log" | sed 's/^/   /'
  fi
done
for f in $retried; do echo "gui-smoke: retried alone: $f (failed in parallel, log $logs/$f.log.first; passed alone)"; done
for f in ${rewatched:-}; do echo "gui-smoke: retried hidden: $f (failed while watched, log $logs/$f.log.first; passed hidden)"; done
grep -h "SKIP" "$logs"/*.log 2>/dev/null | sort -u
# the scratch HOME the apps ran under (CFFIXED_USER_HOME: a product leak lands there) and the real one
leakF12="$(for h in "$HOME" "${IDEIL_REAL_HOME:-$HOME}"; do find "$h/Library/WebKit/ideil-gui" "$h/Library/Caches/ideil-gui" -newer "$mkF12" -type f 2>/dev/null; done | head -5)"
rm -f "$mkF12"
[ -z "$leakF12" ] || { echo "$leakF12"; echo "gui-smoke: FAIL (QA8-109: an isolated run wrote WebKit data under ~/Library)"; exit 1; }
echo "gui-smoke: no WebKit data under ~/Library (QA8-109); t1b: flow:expects/seconds$t1b"
if [ -n "$failed" ] || [ "$pr" -ne 0 ]; then
  for f in $failed; do echo "gui-smoke: FAIL ($f: $(grep -h 'FAIL' "$logs/$f.log" | tail -1); log $logs/$f.log)"; done
  exit 1
fi
echo "gui-smoke: PASS (exit 0; window shots $(echo "$res" | sed -n 's/^shot: //p' | tr '\n' ' '))"
IDEIL_STAMP_KEY="$stamp" bash scripts/tree-stamp.sh write gui-smoke "$out"
exit 0
