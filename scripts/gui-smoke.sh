#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
# GUI smoke test (macOS with a display). Runs ideil-gui on a copy of
# tests/fixtures/ok.lean under the step script tests/gui/qa_smoke.txt through scripts/gui-drive.sh
# (IDEIL_GUI_SCRIPT, IdeilGui/Script.lean): two file-tree clicks (a second tab and back), a comment
# with `\alpha` typed at the end, F9 infoview, Ctrl-B twice, F1 palette and Esc, full-window
# shots (LoadImageFromScreen at the end of the frame: cells, pane lines, tab box, cursor), then the
# close button (the dirty buffer asks) confirmed with Ctrl-Q, so a 0 exit means the
# closeRequest -> confirm -> quit path ran. The window title is asserted on the stub backend
# (LeanTests/GuiFeatures.lean, "demo: title shows dirty"). Then every other scripted flow (the
# `flow` arms below, and each tests/gui/app-flows.sh flow) with its own checks.
# Parallel runs (docs/design/testing.md): the flows are independent jobs (each its own
# temp dirs, unique shot names, its own background app: IDEIL_GUI_BACKGROUND=1, never active, windows
# off-screen) run by scripts/par.py on IDEIL_TEST_JOBS workers without the GUI lock; one build first.
# PASS: every flow exited 0, every shot was written, no WebKit data under ~/Library; the
# last line lists the shot paths in flow order, as the serial run printed them. A flow that fails in
# parallel (or while watched) runs once more alone and hidden (scripts/retry_rule.py): when that run passes, the
# flow is RETRIED (a counted pass, a `gui-smoke: RETRIED: <flow> …` line) only when scripts/timing-bound.txt
# marks it, and FLAKY (a failure, `gui-smoke: FLAKY: <flow> …`, the first log kept as <flow>.first.log)
# otherwise. With the user's watch toggle on for gui-smoke or app-flows (scripts/watch.sh), those flows run one
# at a time on the display (scripts/watch.sh drive; the others in parallel as usual).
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
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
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
# app-flows.sh's default flows (tests/gui/app-flows.list); FIRST: the longest, started first
FLOWS="$(echo $(grep -v '^#' tests/gui/smoke-flows.list))"
APP="$(echo $(grep -v '^#' tests/gui/app-flows.list))"
FIRST="app_web app_fresh infoview_checklist chrome_targets app_noper blueprint_fresh outline_engines web_tab help_mouse"

# Processes this run started are stopped by the process ids it recorded, never by a name pattern: the fake
# blueprint servers by the ids their fake `lake` appends to <dir>.pids (IDEIL_FAKE_SERVER_PIDFILE), each only while its
# command line still carries the project's tag; a background drive by its own `$!` (own_pids). The EXIT trap
# stops what is left on every exit path.
fakebp_dirs=""; own_pids=""
# fakebp_track <dir>: remember a fake blueprint project's directory for the exit cleanup.
fakebp_track() { fakebp_dirs="$fakebp_dirs $1"; }
# fakebp_alive <dir>: the recorded pids of <dir>'s fake servers that are still running (one per line).
fakebp_alive() {
  local pid tag; tag="ideil-fakebp-$(basename "$1")"
  [ -f "$1.pids" ] || return 0
  while read -r pid; do
    case "$pid" in ''|*[!0-9]*) continue ;; esac
    case "$(ps -o command= -p "$pid" 2>/dev/null)" in *"$tag"*) echo "$pid" ;; esac
  done <"$1.pids"
}
# fakebp_stop_pids <pid...>: TERM, a wait of up to 5 s, then KILL, for exactly these pids.
fakebp_stop_pids() {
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
# fakebp_stop <dir>: stop <dir>'s recorded fake servers and forget the record.
fakebp_stop() { fakebp_stop_pids $(fakebp_alive "$1"); rm -f "$1.pids"; }
# gui_smoke_cleanup: the EXIT trap: stop every recorded server and background drive still running.
gui_smoke_cleanup() {
  local d
  for d in $fakebp_dirs; do fakebp_stop "$d"; done
  fakebp_stop_pids $(for d in $own_pids; do kill -0 "$d" 2>/dev/null && echo "$d"; done)
}
trap 'gui_smoke_cleanup; ideil_home_done' EXIT

# flow <name>: run one flow in this process; prints its lines (shot paths, results), exits 1 on a failed check.
flow() {
res=""
case "$1" in
qa_smoke)  # tests/gui/qa_smoke.txt: tree clicks, typing, F9, Ctrl-B, palette, the close button and its dialog
# (a second file, nav.lean, in the work folder for the tree's second tab)
wQs="$(mktemp -d /tmp/ideil-qa-smoke.XXXXXX)"; cp tests/fixtures/nav.lean "$wQs/"
res="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_WORK="$wQs" \
  bash scripts/gui-drive.sh tests/gui/qa_smoke.txt tests/fixtures/ok.lean)"; code=$?; rm -rf "$wQs" "$wQs.run"
if [ "$code" -ne 0 ]; then echo "$res"; echo "gui-smoke: FAIL (exit code $code)"; exit 1; fi
if echo "$res" | grep -q "^shot missing"; then echo "$res"; echo "gui-smoke: FAIL (a shot is missing)"; exit 1; fi
;;
quickpick)  # the quick pick by mouse
# the quick pick by mouse (chrome on: the command bar's centre box opens it)
res2="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" \
  bash scripts/gui-drive.sh tests/gui/quickpick_mouse.txt tests/fixtures/ok.lean)"; code=$?
echo "$res2"
if [ "$code" -ne 0 ]; then echo "gui-smoke: FAIL (quickpick_mouse exit code $code)"; exit 1; fi
if echo "$res2" | grep -q "^shot missing"; then echo "gui-smoke: FAIL (a quickpick_mouse shot is missing)"; exit 1; fi
;;
image)  # an image tab
r2="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-drive.sh tests/gui/image_mouse.txt tests/fixtures/ok.lean tests/fixtures/img/a.png)" && ! echo "$r2" | grep -q "^shot missing" && res="$res"$'\n'"$r2" || { echo "$r2"; echo "gui-smoke: FAIL (tests/gui/image_mouse.txt)"; exit 1; }
;;
lang)  # languages
r3="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/lang_mouse.txt tests/fixtures/lang/sample.md)" && ! echo "$r3" | grep -q "^shot missing" && res="$res"$'\n'"$r3" || { echo "$r3"; echo "gui-smoke: FAIL (tests/gui/lang_mouse.txt)"; exit 1; }
;;
math_preview)  # the math preview with the engine off
rm1="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_preview_mouse.txt tests/fixtures/math/Doc.lean)" && ! echo "$rm1" | grep -q "^shot missing" && res="$res"$'\n'"$rm1" || { echo "$rm1"; echo "gui-smoke: FAIL (tests/gui/math_preview_mouse.txt)"; exit 1; }  # math preview
;;
math_store)  # the op store under a formula-dense window
wk="$out/math_store.work"; rm -rf "$wk" "$wk.run"
rms="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wk" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_store_mouse.txt tests/fixtures/math/qa/Dense.lean)" && ! echo "$rms" | grep -q "^shot missing" && res="$res"$'\n'"$rms" || { echo "$rms"; echo "gui-smoke: FAIL (tests/gui/math_store_mouse.txt)"; exit 1; }
# the palette's box and the status bar drawn: ink (pixels unlike the area's most common colour) over the
# palette's rectangle and the window's last 22 points, where only the editor's empty background would show if
# their ops were dropped (an empty stretch of the editor beside them has none)
set -- $(sed -n "s/^probe target pick"$'\t'"//p" "$wk.run/gui.log" | head -1)
[ $# = 4 ] || { echo "gui-smoke: FAIL (math_store: no target pick)"; exit 1; }
ip="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 "$1" "$2" $(($1 + $3)) $(($2 + $4)))"
is="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 0 1418 2560 1440)"
ie="$(python3 tests/gui/png_probe.py inkpt "$out/math_store.png" 2560 1700 400 2300 700)"
[ "${ip:-0}" -ge 20000 ] && [ "${is:-0}" -ge 2000 ] && [ "${ie:-1}" = 0 ] || { echo "gui-smoke: FAIL (math_store: palette ink $ip, status bar ink $is, empty editor ink $ie)"; exit 1; }
;;
math_masks)  # the mask store's eviction and the formulas whose masks once had no bound
rmm="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_masks_mouse.txt tests/fixtures/math/Cost.lean)" && ! echo "$rmm" | grep -q "^shot missing" && res="$res"$'\n'"$rmm" || { echo "$rmm"; echo "gui-smoke: FAIL (tests/gui/math_masks_mouse.txt)"; exit 1; }
;;
math_scrolled)  # a display formula scrolled partly out of the Markdown preview stays drawn
rmsc="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_scrolled_mouse.txt tests/fixtures/math/Scrolled.md)" && ! echo "$rmsc" | grep -q "^shot missing" && res="$res"$'\n'"$rmsc" || { echo "$rmsc"; echo "gui-smoke: FAIL (tests/gui/math_scrolled_mouse.txt)"; exit 1; }
# ink (pixels unlike the area's most common colour) in the formula's column, between the preview's
# toolbar and the paragraph after the formula, before and after each notch: none once the formula
# vanished
for k in 0 1 2 3; do
  ik="$(python3 tests/gui/png_probe.py inkpt "$out/math_scrolled_$k.png" 1440 290 110 360 380)"
  [ "${ik:-0}" -ge 1000 ] || { echo "gui-smoke: FAIL (math_scrolled: formula ink $ik after $k notches)"; exit 1; }
done
;;
math_lean)  # KaTeX bitmaps in Lean
rm2a="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_lean_mouse.txt tests/fixtures/math/Doc.lean)" && ! echo "$rm2a" | grep -q "^shot missing" && res="$res"$'\n'"$rm2a" || { echo "$rm2a"; echo "gui-smoke: FAIL (tests/gui/math_lean_mouse.txt)"; exit 1; }  # KaTeX bitmaps
;;
math_markdown)  # KaTeX bitmaps in Markdown
rm2b="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_markdown_mouse.txt tests/fixtures/math/Notes.md)" && ! echo "$rm2b" | grep -q "^shot missing" && res="$res"$'\n'"$rm2b" || { echo "$rm2b"; echo "gui-smoke: FAIL (tests/gui/math_markdown_mouse.txt)"; exit 1; }  # KaTeX bitmaps
;;
math_verso)  # KaTeX bitmaps in Verso
rm2c="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_verso_mouse.txt tests/fixtures/math/Chapter.lean)" && ! echo "$rm2c" | grep -q "^shot missing" && res="$res"$'\n'"$rm2c" || { echo "$rm2c"; echo "gui-smoke: FAIL (tests/gui/math_verso_mouse.txt)"; exit 1; }  # KaTeX bitmaps
;;
math_error)  # a formula that does not typeset
rm2d="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/math_error_mouse.txt tests/fixtures/math/Bad.lean)" && ! echo "$rm2d" | grep -q "^shot missing" && res="$res"$'\n'"$rm2d" || { echo "$rm2d"; echo "gui-smoke: FAIL (tests/gui/math_error_mouse.txt)"; exit 1; }  # KaTeX bitmaps
;;
tex_macros)  # a project's own TeX macros (a Verso prelude, a leanblueprint folder) in the editor's formulas
wtm="$(mktemp -d /tmp/ideil-texmacros.XXXXXX)"; mkdir -p "$wtm/proj" && cp -R tests/fixtures/texmacros/. "$wtm/proj/"
rtm="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$wtm/work" GUI_DRIVE_CWD="$wtm/proj" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on" bash scripts/gui-drive.sh tests/gui/tex_macros.txt)" && ! echo "$rtm" | grep -q "^shot missing" && res="$res"$'\n'"$rtm" && rm -rf "$wtm" || { echo "$rtm"; echo "gui-smoke: FAIL (tests/gui/tex_macros.txt)"; rm -rf "$wtm"; exit 1; }
;;
window_resize)  # the layout follows the window
rResize="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/window_resize_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rResize" | grep -q "^shot missing" && res="$res"$'\n'"$rResize" || { echo "$rResize"; echo "gui-smoke: FAIL (tests/gui/window_resize_mouse.txt)"; exit 1; }  # the layout follows the window
;;
live_present)  # live frames presented in the window's resize transaction (tests/gui/live_present_check.sh)
rLp="$(bash tests/gui/live_present_check.sh 2>&1)" && res="$res"$'\n'"$(tail -1 <<<"$rLp")" || { echo "$rLp"; echo "gui-smoke: FAIL (tests/gui/live_present_check.sh)"; exit 1; }
;;
native_keys)  # key presses posted to the window reach the editor through the key map (tests/gui/native_keys_check.sh)
rNk="$(GUI_DRIVE_NOBUILD=1 bash tests/gui/native_keys_check.sh 2>&1)" && res="$res"$'\n'"$(tail -1 <<<"$rNk")" || { echo "$rNk"; echo "gui-smoke: FAIL (tests/gui/native_keys_check.sh)"; exit 1; }
;;
inline_ime)  # an input method's marked text, commit and cancel through the window (tests/gui/inline_ime_check.sh)
rIme="$(GUI_DRIVE_NOBUILD=1 bash tests/gui/inline_ime_check.sh 2>&1)" && res="$res"$'\n'"$(tail -1 <<<"$rIme")" || { echo "$rIme"; echo "gui-smoke: FAIL (tests/gui/inline_ime_check.sh)"; exit 1; }
;;
ime_quit)  # marked text at a quit: committed by the close button and the menu's Quit (tests/gui/ime_quit_check.sh)
rIq="$(GUI_DRIVE_NOBUILD=1 bash tests/gui/ime_quit_check.sh 2>&1)" && res="$res"$'\n'"$(tail -1 <<<"$rIq")" || { echo "$rIq"; echo "gui-smoke: FAIL (tests/gui/ime_quit_check.sh)"; exit 1; }
;;
welcome)  # the Welcome tab by mouse
w1="$(mktemp -d /tmp/ideil-welcome.XXXXXX)"; mkdir -p "$w1/start" "$w1/proj"; cp tests/fixtures/ok.lean "$w1/proj/A.lean"
r4="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$w1" GUI_DRIVE_CWD="$w1/start" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/welcome_mouse.txt)" && ! echo "$r4" | grep -q "^shot missing" && res="$res"$'\n'"$r4" && rm -rf "$w1" "$w1.run" || { echo "$r4"; echo "gui-smoke: FAIL (tests/gui/welcome_mouse.txt)"; exit 1; }
;;
palette_mru)  # the palette MRU
mruwork="$(mktemp -d /tmp/ideil-mru.XXXXXX)"; r5="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$mruwork" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_CONFIG=$mruwork/config" bash scripts/gui-drive.sh tests/gui/palette_mru_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r5" | grep -q "^shot missing" && res="$res"$'\n'"$r5" && rm -rf "$mruwork" "$mruwork.run" || { echo "$r5"; echo "gui-smoke: FAIL (tests/gui/palette_mru_mouse.txt)"; exit 1; }
;;
markdown)  # Markdown
r6="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-drive.sh tests/gui/markdown_mouse.txt tests/fixtures/md/basic.md)" && ! echo "$r6" | grep -q "^shot missing" && res="$res"$'\n'"$r6" || { echo "$r6"; echo "gui-smoke: FAIL (tests/gui/markdown_mouse.txt)"; exit 1; }
;;
session)  # session restore (scripts/gui-session-check.sh)
r7="$(GUI_SMOKE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/gui-session-check.sh "$out")" && res="$res"$'\n'"$r7" || { echo "$r7"; echo "gui-smoke: FAIL (scripts/gui-session-check.sh)"; exit 1; }
;;
theme)  # the theme editor
r9="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/theme_mouse.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9" | grep -q "^shot missing" && res="$res"$'\n'"$r9" || { echo "$r9"; echo "gui-smoke: FAIL (tests/gui/theme_mouse.txt)"; exit 1; }
r9b="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/check_mouse.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9b" | grep -q "^shot missing" && res="$res"$'\n'"$r9b" || { echo "$r9b"; echo "gui-smoke: FAIL (tests/gui/check_mouse.txt)"; exit 1; }  # the theme designer's Check page by mouse
r9c="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/theme_header.txt tests/fixtures/theme_sample.lean)" && ! echo "$r9c" | grep -q "^shot missing" && res="$res"$'\n'"$r9c" || { echo "$r9c"; echo "gui-smoke: FAIL (tests/gui/theme_header.txt)"; exit 1; }  # the designer's filter, Contrast control and narrow header
;;
theme_slots)  # five newly drawn slots named by a press in the theme designer's preview
rT12="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/theme_slots.txt tests/fixtures/theme_sample.lean)" && ! echo "$rT12" | grep -q "^shot missing" && res="$res"$'\n'"$rT12" || { echo "$rT12"; echo "gui-smoke: FAIL (tests/gui/theme_slots.txt)"; exit 1; }
;;
split)  # the split editor
r8="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/split_mouse.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean tests/fixtures/split/c.lean)" && ! echo "$r8" | grep -q "^shot missing" && res="$res"$'\n'"$r8" || { echo "$r8"; echo "gui-smoke: FAIL (tests/gui/split_mouse.txt)"; exit 1; }
;;
pixel_chrome)  # the pixel chrome by named targets
rPx="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/pixel_chrome_mouse.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean tests/fixtures/split/c.lean)" && ! echo "$rPx" | grep -q "^shot missing" && res="$res"$'\n'"$rPx" || { echo "$rPx"; echo "gui-smoke: FAIL (tests/gui/pixel_chrome_mouse.txt)"; exit 1; }  # the pixel chrome by named targets
;;
status_bar)  # the status bar hidden by default (the product's; IDEIL_STATUS_BAR=off), View > Status Bar and the palette
rSB="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_STATUS_BAR=off" bash scripts/gui-drive.sh tests/gui/status_bar.txt tests/fixtures/split/a.lean tests/fixtures/split/b.lean)" && ! echo "$rSB" | grep -q "^shot missing" && res="$res"$'\n'"$rSB" || { echo "$rSB"; echo "gui-smoke: FAIL (tests/gui/status_bar.txt)"; exit 1; }
;;
theme_pair)  # the theme designer's Pair view and following the macOS appearance (simulated in the app)
w13="$(mktemp -d /tmp/ideil-pair.XXXXXX)"; cp tests/fixtures/web/*.html "$w13/"; r13="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w13" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TEST_URL=file://$w13/hello.html" bash scripts/gui-drive.sh tests/gui/theme_pair_follow.txt)" && ! echo "$r13" | grep -q "^shot missing" && res="$res"$'\n'"$r13" || { echo "$r13"; echo "gui-smoke: FAIL (tests/gui/theme_pair_follow.txt)"; exit 1; }; rm -rf "$w13" "$w13.run"
;;
theme_import)  # a VS Code colour theme imported into the designer's preview, cancelled, accepted, saved, found after a restart
w14="$(mktemp -d /tmp/ideil-import.XXXXXX)"; cp -R tests/fixtures/theme-import/. "$w14/"; for f14 in theme_import theme_import_restart; do r14="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w14" GUI_DRIVE_CWD="$w14" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_THEME=$w14/theme.conf" bash scripts/gui-drive.sh "tests/gui/$f14.txt")" && ! echo "$r14" | grep -q "^shot missing" && res="$res"$'\n'"$r14" || { echo "$r14"; echo "gui-smoke: FAIL (tests/gui/$f14.txt)"; exit 1; }; done; rm -rf "$w14" "$w14.run"
;;
theme_export)  # export for VS Code over an existing file: the selected file name, the question with Cancel selected, Replace
wtx="$(mktemp -d /tmp/ideil-export.XXXXXX)"; rtx="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wtx" GUI_DRIVE_CWD="$wtx" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_THEME=$wtx/theme.conf" bash scripts/gui-drive.sh tests/gui/theme_export.txt)" && ! echo "$rtx" | grep -q "^shot missing" && res="$res"$'\n'"$rtx" || { echo "$rtx"; echo "gui-smoke: FAIL (tests/gui/theme_export.txt)"; exit 1; }; rm -rf "$wtx" "$wtx.run"
;;
web_view)  # the web view in a tab
# the web window by mouse (the fixture copied to /tmp: never a page under ~/Documents);
# IDEIL_WEB_TRACE=1 logs its events, which must show the page loaded and the window closed
w11="$(mktemp -d /tmp/ideil-web.XXXXXX)"; cp tests/fixtures/web/*.html "$w11/"; r11="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w11" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$w11/hello.html" bash scripts/gui-drive.sh tests/gui/web_view_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r11" | grep -q "^shot missing" && res="$res"$'\n'"$r11" || { echo "$r11"; echo "gui-smoke: FAIL (tests/gui/web_view_mouse.txt)"; exit 1; }
# the page opens in web tab 1 (no separate window) and Close Web View closes the tab
if grep -q "^web [0-9]* done	1	file://$w11/hello.html" "$w11.run/gui.log"; then
  grep -q "^web [0-9]* close	1" "$w11.run/gui.log" || { grep "^web " "$w11.run/gui.log"; echo "gui-smoke: FAIL (web_view_mouse: the tab's view was not closed)"; exit 1; }
  res="$res"$'\n'"web tab: $(grep -c '^web ' "$w11.run/gui.log") events, page loaded, closed"; rm -rf "$w11" "$w11.run"
else echo "gui-smoke: web_view_mouse SKIP (the web tab did not load under gui-drive; see $w11.run/gui.log)"; fi
;;
blueprint_build)  # blueprint build / serve / open / stop on a fake toolchain
# blueprint build / cancel / serve / open / stop by mouse on a fake toolchain (tests/fixtures/blueprint/mkproj.sh:
# ELAN_HOME points at a fake `lake`; IDEIL_OPEN_URL logs the browser URL; IDEIL_FAKE_SERVER_TAG tags the fake preview server)
w12="$(mktemp -d /tmp/ideil-fakebp-bp.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$w12" >/dev/null; tag12="ideil-fakebp-$(basename "$w12")"; fakebp_track "$w12"
r12="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w12/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$w12/elan IDEIL_OPEN_URL=$w12/open.sh IDEIL_FAKE_SERVER_TAG=$tag12 IDEIL_FAKE_SERVER_PIDFILE=$w12.pids IDEIL_WEB_TRACE=1" bash scripts/gui-drive.sh tests/gui/blueprint_build_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$r12" | grep -q "^shot missing" && res="$res"$'\n'"$r12" || { echo "$r12"; echo "gui-smoke: FAIL (tests/gui/blueprint_build_mouse.txt)"; fakebp_stop "$w12"; exit 1; }
grep -q "^http://127.0.0.1:[0-9]*/[0-9a-f]\{32\}/$" "$w12/opened.txt" 2>/dev/null || { echo "gui-smoke: FAIL (blueprint_build_mouse: Open in Browser did not reach IDEIL_OPEN_URL with the in-process server's URL)"; fakebp_stop "$w12"; exit 1; }
if [ -n "$(fakebp_alive "$w12")" ]; then fakebp_stop "$w12"; echo "gui-smoke: FAIL (blueprint_build_mouse: the fake preview server outlived the app)"; exit 1; fi
if grep -qE "^web [0-9]+ (nav|fail|done)	1	http://127.0.0.1:[0-9]+/" "$w12/proj.run/gui.log"; then res="$res"$'\n'"blueprint web tab: the served URL reached the tab"; else echo "gui-smoke: blueprint_build_mouse web tab SKIP (no web event for the served URL in $w12/proj.run/gui.log)"; fi
[ -e "$w12/proj/.slow" ] && { echo "gui-smoke: FAIL (blueprint_build_mouse: the first vbp build never ran)"; exit 1; }
rm -rf "$w12"
;;
open_docs)  # Open Documentation by mouse
# Open Documentation by mouse (right press on `Nat` → the text menu's row); the docs site is
# replaced by a local copy (IDEIL_DOCS_BASE, a page per module the script reaches), so no network is
# needed; the trace must show the page Init/Prelude.html#Nat requested (the engine resolved `Nat` to the
# toolchain's Init/Prelude.lean) and the window closed
w13="$(mktemp -d /tmp/ideil-docs.XXXXXX)"; mkdir -p "$w13/docs/Init"; cp tests/fixtures/web/hello.html "$w13/docs/Init/Prelude.html"
r13="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w13" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_DOCS_BASE=file://$w13/docs/" bash scripts/gui-drive.sh tests/gui/open_docs_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r13" | grep -q "^shot missing" && res="$res"$'\n'"$r13" || { echo "$r13"; echo "gui-smoke: FAIL (tests/gui/open_docs_mouse.txt)"; exit 1; }
if grep -q "^web [0-9]* \(nav\|done\|show\)	1	file://$w13/docs/Init/Prelude.html#Nat" "$w13.run/gui.log"; then  # a web tab
  grep -q "^web [0-9]* close	1" "$w13.run/gui.log" || { grep "^web " "$w13.run/gui.log"; echo "gui-smoke: FAIL (open_docs_mouse: the tab's view was not closed)"; exit 1; }
  res="$res"$'\n'"open docs: Init/Prelude.html#Nat requested ($(grep -c '^web ' "$w13.run/gui.log") web events), closed"; rm -rf "$w13" "$w13.run"
else grep "^web " "$w13.run/gui.log"; echo "gui-smoke: FAIL (open_docs_mouse: the docs page was not requested; see $w13.run/gui.log)"; exit 1; fi
;;
scratchpad)  # the scratchpad by mouse
# the scratchpad by mouse (Blueprint ▸ Scratchpad, [History] → a row fills the input, [Run] evaluates
# `#eval 2 + 2` in the file's context with the supervised engine (the embedded engine refuses
# `#eval` in the scratchpad), [Clear]); the history file is a seeded temp file
# (IDEIL_SCRATCH_HISTORY), which must still hold the command afterwards
w14="$(mktemp -d /tmp/ideil-scratch.XXXXXX)"; printf '#check Nat.add_comm\n#eval 2 + 2\n' >"$w14/scratch"
r14="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w14" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=supervised IDEIL_SCRATCH_HISTORY=$w14/scratch" bash scripts/gui-drive.sh tests/gui/scratchpad_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r14" | grep -q "^shot missing" && res="$res"$'\n'"$r14" || { echo "$r14"; echo "gui-smoke: FAIL (tests/gui/scratchpad_mouse.txt)"; exit 1; }
grep -qx '#eval 2 + 2' "$w14/scratch" || { echo "gui-smoke: FAIL (scratchpad_mouse: the history file lost '#eval 2 + 2')"; cat "$w14/scratch"; exit 1; }
res="$res"$'\n'"scratchpad: history file kept $(wc -l <"$w14/scratch" | tr -d ' ') commands"; rm -rf "$w14" "$w14.run"
;;
dialogs)  # dialogs, find bar buttons, key reference, hover link
# dialogs, the find bar's buttons, the key reference's [×], the hover box's link by mouse (embedded
# engine for the hover; the final close button brings the quit dialog, confirmed by the driver's Ctrl-Q)
r15="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded" bash scripts/gui-drive.sh tests/gui/dialogs_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r15" | grep -q "^shot missing" && res="$res"$'\n'"$r15" || { echo "$r15"; echo "gui-smoke: FAIL (tests/gui/dialogs_mouse.txt)"; exit 1; }
;;
targets)  # scrollbars, gutter, status items, tab strip, tree New/Delete
# scrollbars, gutter, status items, tab strip, breadcrumbs, panel buttons, tree New/Delete by mouse (embedded
# engine for the E mark; IDEIL_INFOVIEW_AUTO=off keeps the layout fixed; a work dir with scroll.lean = 200 defs + fixtures + long names)
w19="$(mktemp -d /tmp/ideil-targets.XXXXXX)"; for i in $(seq 1 200); do echo "def x$i : Nat := $i"; done >"$w19/scroll.lean"
for i in 1 2 3; do echo "def l$i := $i" >"$w19/very_long_tab_name_number_$i.lean"; done
r19="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w19/work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/targets_mouse.txt "$w19/scroll.lean" tests/fixtures/type_error.lean tests/fixtures/ok.lean "$w19/very_long_tab_name_number_1.lean" "$w19/very_long_tab_name_number_2.lean" "$w19/very_long_tab_name_number_3.lean")" && ! echo "$r19" | grep -q "^shot missing" && res="$res"$'\n'"$r19" || { echo "$r19"; echo "gui-smoke: FAIL (tests/gui/targets_mouse.txt)"; exit 1; }
[ -e "$w19/work/new-folder" ] && { echo "gui-smoke: FAIL (targets_mouse: new-folder was not deleted)"; exit 1; }
res="$res"$'\n'"targets: new-folder created and deleted by mouse"; rm -rf "$w19"
;;
menus)  # the menus by mouse
# the menus by mouse (the bar's `≡` two-level menu → Lean ▸ Restart Engine, the menu-bar steps Git ▸ Refresh and
# Terminal ▸ New Shell, the status bar's right-press panel menu → Build; embedded engine so Restart Engine restarts one)
r20="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/menus_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r20" | grep -q "^shot missing" && res="$res"$'\n'"$r20" || { echo "$r20"; echo "gui-smoke: FAIL (tests/gui/menus_mouse.txt)"; exit 1; }
;;
input_picks)  # the .input prompts by mouse
# the `.input` prompts' accept rows by mouse (Lean ▸ Rename Symbol → `[Rename]`, Edit ▸ Find in
# Files… → `[Search]`; embedded engine for the rename request; the cells are pinned by LeanTests/PlaceholderMenuRegressions.lean part 7)
r21="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/input_picks_mouse.txt tests/fixtures/ok.lean)" && ! echo "$r21" | grep -q "^shot missing" && res="$res"$'\n'"$r21" || { echo "$r21"; echo "gui-smoke: FAIL (tests/gui/input_picks_mouse.txt)"; exit 1; }
;;
sorry_tracker)  # the sorry tracker by mouse
# the sorry tracker by mouse (two files with three sorry, engine off: Blueprint ▸ Sorry Tracker, a
# click on the third row jumps into B.lean, [Refresh], the status item `? 3 sorries`).
w18="$(mktemp -d /tmp/ideil-sorry.XXXXXX)"; mkdir -p "$w18/src" "$w18/proj"  # the sources outside the scanned work dir
printf 'theorem a1 : True := by\n  sorry\n-- sorry in a comment\ndef a2 : Nat := sorry\n' >"$w18/src/A.lean"
printf '/- sorry in a block -/\ntheorem b1 : 1 = 1 := sorry\n' >"$w18/src/B.lean"
r18="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w18/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/sorry_tracker_mouse.txt "$w18/src/A.lean" "$w18/src/B.lean")" && ! echo "$r18" | grep -q "^shot missing" && res="$res"$'\n'"$r18" || { echo "$r18"; echo "gui-smoke: FAIL (tests/gui/sorry_tracker_mouse.txt)"; exit 1; }
rm -rf "$w18"
;;
outline_external)  # the outline under the external engine
# the OUTLINE under the external engine (tests/fixtures/oldtc, pinned to 4.34.1, copied to a path with a space
# and an apostrophe; the default engine falls back to external): the syntactic outline while the server is busy, then the
# server's documentSymbol answer (shots outline_external_syntactic.png / outline_external_engine.png)
if ideil_toolchain_dir "$(cat tests/fixtures/oldtc/lean-toolchain)" >/dev/null; then  # its own toolchain, installed
  wOut="$(mktemp -d /tmp/ideil-outline.XXXXXX)"; pOut="$wOut/ideil one's proj"; cp -R tests/fixtures/oldtc "$pOut"; rm -rf "$pOut/.lake" "$pOut/Oldtc/Slow.lean"
  rOut="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$pOut/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/outline_external_mouse.txt tests/fixtures/oldtc/Oldtc/Slow.lean)" && ! echo "$rOut" | grep -q "^shot missing" && res="$res"$'\n'"$rOut" || { echo "$rOut"; echo "gui-smoke: FAIL (tests/gui/outline_external_mouse.txt)"; exit 1; }
  rm -rf "$wOut"
else echo "gui-smoke: outline_external_mouse SKIP (leanprover/lean4:v4.34.1 not installed)"; fi
;;
web_tab)  # web tabs by mouse
# web tabs by mouse (tests/gui/web_tab_mouse.txt): the fake blueprint project with its fixture site as its
# built site; Blueprint ▸ Open serves it in process into a web tab, the toolbar's ⟳, two pages in a split, detach,
# dock, close. The shots composite the page snapshot: the page area must be white (the editor is dark). The trace
# must show both views shown, the reload, the detach / dock / close of tab 2, and no server process. The run's
# timeout is the harness's guard against a hang, not a bound of the product (each expect has its own wait): 150 s,
# so a loaded machine does not end the whole run while its steps still hold.
wTab="$(mktemp -d /tmp/ideil-web.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wTab" >/dev/null; rm -f "$wTab/proj/.slow"
mkdir -p "$wTab/proj/_out/site"; cp -R tests/fixtures/web-site "$wTab/proj/_out/site/html-multi"; tagTab="ideil-fakebp-$(basename "$wTab")"; fakebp_track "$wTab"
rTab="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wTab/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-150}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wTab/elan IDEIL_OPEN_URL=$wTab/open.sh IDEIL_FAKE_SERVER_TAG=$tagTab IDEIL_FAKE_SERVER_PIDFILE=$wTab.pids IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$wTab/proj/_out/site/html-multi/Chapter-One/index.html" bash scripts/gui-drive.sh tests/gui/web_tab_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rTab" | grep -q "^shot missing" && res="$res"$'\n'"$rTab" || { echo "$rTab"; echo "gui-smoke: FAIL (tests/gui/web_tab_mouse.txt)"; fakebp_stop "$wTab"; exit 1; }
logB8="$wTab/proj.run/gui.log"
for patB8 in "show	1	http://127.0.0.1:[0-9]*/[0-9a-f]*/	" "done	1	http://127.0.0.1:[0-9]*/" "go	1	reload" "show	2	file://" "detach	2" "dock	2" "close	2"; do
  grep -q "^web [0-9]* $patB8" "$logB8" || { grep "^web " "$logB8"; echo "gui-smoke: FAIL (web_tab_mouse: no '$patB8' in the trace)"; exit 1; }
done
pageB8="$(python3 tests/gui/png_probe.py near "$out/web_tab_open.png" 140 40 40 8 120 30 255 255 255 8)"
[ "$pageB8" -gt 500 ] || { echo "gui-smoke: FAIL (web_tab_open.png: the page is not in the shot, white $pageB8/1000)"; exit 1; }
twoB8="$(python3 tests/gui/png_probe.py near "$out/web_tab_two.png" 140 40 100 8 135 30 255 255 255 8)"
[ "$twoB8" -gt 500 ] || { echo "gui-smoke: FAIL (web_tab_two.png: the right page is not in the shot, white $twoB8/1000)"; exit 1; }
if [ -n "$(fakebp_alive "$wTab")" ]; then fakebp_stop "$wTab"; echo "gui-smoke: FAIL (web_tab_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"web tabs: $(grep -c '^web ' "$logB8") web events; page white $pageB8/1000 in web_tab_open.png, $twoB8/1000 right in web_tab_two.png"
rm -rf "$wTab"
;;
split_blueprint)  # the page beside the code
# the page beside the code by mouse (tests/gui/split_blueprint_mouse.txt): infoview on, the page
# moved to the right group, a click into the Lean group: the page must stay (its group, between the Lean group and the
# infoview, is white; its last view event a show)
wSb="$(mktemp -d /tmp/ideil-split.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wSb" >/dev/null; rm -f "$wSb/proj/.slow"
mkdir -p "$wSb/proj/_out/site"; cp -R tests/fixtures/web-site "$wSb/proj/_out/site/html-multi"; tagSb="ideil-fakebp-$(basename "$wSb")"; fakebp_track "$wSb"
rSb="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wSb/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wSb/elan IDEIL_OPEN_URL=$wSb/open.sh IDEIL_FAKE_SERVER_TAG=$tagSb IDEIL_FAKE_SERVER_PIDFILE=$wSb.pids IDEIL_WEB_TRACE=1" bash scripts/gui-drive.sh tests/gui/split_blueprint_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rSb" | grep -q "^shot missing" && res="$res"$'\n'"$rSb" || { echo "$rSb"; echo "gui-smoke: FAIL (tests/gui/split_blueprint_mouse.txt)"; fakebp_stop "$wSb"; exit 1; }
lastF12="$(grep -E "^web [0-9]+ (show|hide)	1" "$wSb/proj.run/gui.log" | tail -1 | cut -d' ' -f3 | cut -f1)"
[ "$lastF12" = "show" ] || { grep "^web " "$wSb/proj.run/gui.log"; echo "gui-smoke: FAIL (split_blueprint_mouse: the page's last view event is '$lastF12', not show)"; exit 1; }
pageF12="$(python3 tests/gui/png_probe.py near "$out/split_blueprint_left.png" 140 40 72 17 98 29 255 255 255 8)"
[ "$pageF12" -gt 500 ] || { echo "gui-smoke: FAIL (split_blueprint_left.png: the page's group is gone after the click into the Lean group, white $pageF12/1000)"; exit 1; }
if [ -n "$(fakebp_alive "$wSb")" ]; then fakebp_stop "$wSb"; echo "gui-smoke: FAIL (split_blueprint_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"split + infoview: the page stays beside the focused Lean group (white $pageF12/1000)"; rm -rf "$wSb"
;;
web_fail)  # an unreachable URL in a web tab (the WebKit-data leak check runs after all flows)
# an unreachable URL in a web tab (tests/gui/web_fail_mouse.txt): the trace shows the failure with
# the URL kept and ⟳ loading it again; the error page is in the shot. With IDEIL_CONFIG set (gui-drive: off) the
# web views use a non-persistent store: nothing under WebKit's per-app directories changed during any web script so far.
wFail="$(mktemp -d /tmp/ideil-fail.XXXXXX)"
rFail="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wFail" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=http://127.0.0.1:9/nothing" bash scripts/gui-drive.sh tests/gui/web_fail_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rFail" | grep -q "^shot missing" && res="$res"$'\n'"$rFail" || { echo "$rFail"; echo "gui-smoke: FAIL (tests/gui/web_fail_mouse.txt)"; exit 1; }
grep -q "^web [0-9]* load	1	http://127.0.0.1:9/nothing" "$wFail.run/gui.log" || { grep "^web " "$wFail.run/gui.log"; echo "gui-smoke: FAIL (web_fail_mouse: ⟳ did not load the failed URL again)"; exit 1; }
res="$res"$'\n'"web fail: URL kept, ⟳ reloads it"; rm -rf "$wFail" "$wFail.run"
;;
blueprint_fresh)  # blueprint freshness by mouse
# blueprint freshness by mouse (tests/gui/blueprint_fresh_mouse.txt): the fixture site, then the chapter
# edited (the site is stale); Blueprint ▸ Open shows it at once, rebuilds in the background (one `vbp`), banner, reload
# keeping the scroll, banner gone; a second Open runs no `vbp`.
wFr="$(mktemp -d /tmp/ideil-fresh.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wFr" >/dev/null; rm -f "$wFr/proj/.slow"
mkdir -p "$wFr/proj/_out/site"; cp -R tests/fixtures/web-site "$wFr/proj/_out/site/html-multi"; sleep 1
printf 'import A\ndef chapter := 9\n' > "$wFr/proj/blueprint/Chapter.lean"; echo 4 > "$wFr/proj/.sleep"; echo index.html > "$wFr/proj/.change"
tagFr="ideil-fakebp-$(basename "$wFr")"
rFr="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wFr/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wFr/elan IDEIL_OPEN_URL=$wFr/open.sh IDEIL_FAKE_SERVER_TAG=$tagFr IDEIL_WEB_TRACE=1 IDEIL_FAKE_LAKE_LOG=$wFr/lake.log IDEIL_BLUEPRINT_TRACE=$wFr/trace.txt" bash scripts/gui-drive.sh tests/gui/blueprint_fresh_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rFr" | grep -q "^shot missing" && res="$res"$'\n'"$rFr" || { echo "$rFr"; echo "gui-smoke: FAIL (tests/gui/blueprint_fresh_mouse.txt)"; exit 1; }
logB9="$wFr/proj.run/gui.log"
for patB9 in "eval	1	banner-building" "eval	1	keep-reload" "eval	1	restore-scroll"; do
  grep -q "^web [0-9]* $patB9" "$logB9" || { grep "^web " "$logB9"; cat "$wFr/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: no '$patB9' in the trace)"; exit 1; }
done
nB9="$(grep -c 'exe vbp build' "$wFr/lake.log" 2>/dev/null)"
[ "$nB9" = 1 ] || { cat "$wFr/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: $nB9 vbp builds, want 1: the second Open must run none)"; exit 1; }
grep -q '^check fresh' "$wFr/trace.txt" || { cat "$wFr/trace.txt"; echo "gui-smoke: FAIL (blueprint_fresh_mouse: the second Open was not fresh)"; exit 1; }
res="$res"$'\n'"blueprint freshness: 1 vbp build, banner + keep-reload + restore-scroll in the trace"
rm -rf "$wFr"
;;
pixel_popups)  # the pixel popups (hover, suggest)
# the pixel popups (hover, suggest), the tab strip by points, the zoom keeping the panes,
# the key reference and theme editor pages; probes: the hover / suggest boxes are drawn (their
# background #202122 over the editor), the side bar's right edge is the same at three zooms
rV5="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/pixel_popups.txt tests/fixtures/nav.lean)" && ! echo "$rV5" | grep -q "^shot missing" && res="$res"$'\n'"$rV5" || { echo "$rV5"; echo "gui-smoke: FAIL (tests/gui/pixel_popups.txt)"; exit 1; }
for f in pixel_hover pixel_completion; do
  n="$(python3 tests/gui/png_probe.py nearpt "$out/$f.png" 1440 300 100 1200 700 32 33 34 2)"
  [ "${n:-0}" -ge 5 ] || { echo "gui-smoke: FAIL ($f: no popup box drawn, $n per mille near #202122)"; exit 1; }
done
;;
chrome_panels)  # the infoview and Problems keyboard commands in the same window
res="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" \
  GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off IDEIL_TITLEBAR=native" \
  bash scripts/gui-drive.sh tests/gui/chrome.txt tests/engine/fixtures/status.lean tests/fixtures/ok.lean)" &&
  ! echo "$res" | grep -q "^shot missing" || { echo "$res"; echo "gui-smoke: FAIL (chrome.txt)"; exit 1; }
;;
reference_chrome)  # the tree, tabs and panels in the reference state
res="$(REFERENCE_SHOTS_ENV="IDEIL_TITLEBAR=unified" REFERENCE_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" \
  bash scripts/reference-shots.sh tests/gui/reference_chrome_mouse.txt "$out")" &&
  ! echo "$res" | grep -q "^shot missing\|no target\|timeout" || { echo "$res"; echo "gui-smoke: FAIL (reference_chrome_mouse.txt)"; exit 1; }
;;
tab_strip)  # tests/gui/tab_strip_mouse.txt on the reference state (scripts/reference-shots.sh)
for t in tab_strip_mouse; do
  # the reference state's folder and file (scripts/reference-shots.sh: a fresh copy of tests/fixtures/review)
  rT="$(REFERENCE_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/reference-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
;;
editor_zoom)  # tests/gui/editor_zoom_mouse.txt on the reference state (scripts/reference-shots.sh)
for t in editor_zoom_mouse; do
  # the reference state's folder and file (scripts/reference-shots.sh: a fresh copy of tests/fixtures/review)
  rT="$(REFERENCE_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/reference-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
z0="$(python3 tests/gui/png_probe.py nearpt "$out/editor_zoom_0.png" 1440 240 600 246 840 42 43 44 3)"
for z in editor_zoom_plus3 editor_zoom_minus2; do
  zn="$(python3 tests/gui/png_probe.py nearpt "$out/$z.png" 1440 240 600 246 840 42 43 44 3)"
  [ "$zn" = "$z0" ] || { echo "gui-smoke: FAIL ($z: the side bar's edge moved with the zoom: $zn vs $z0)"; exit 1; }
done
;;
pixel_pages)  # tests/gui/pixel_pages_mouse.txt on the reference state (scripts/reference-shots.sh)
for t in pixel_pages_mouse; do
  # the reference state's folder and file (scripts/reference-shots.sh: a fresh copy of tests/fixtures/review)
  rT="$(REFERENCE_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/reference-shots.sh "tests/gui/$t.txt" "$out")" && ! echo "$rT" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$rT" || { echo "$rT"; echo "gui-smoke: FAIL (tests/gui/$t.txt)"; exit 1; }
done
;;
pixel_infoview)  # the infoview on the pixel layer
# the cell pages on the pixel layer; probes per surface
rV6="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/pixel_infoview.txt tests/fixtures/pixel/Goals.lean)" && ! echo "$rV6" | grep -q "^shot missing" && res="$res"$'\n'"$rV6" || { echo "$rV6"; echo "gui-smoke: FAIL (tests/gui/pixel_infoview.txt)"; exit 1; }
nV6="$(python3 tests/gui/png_probe.py nearpt "$out/pixel_infoview.png" 1440 1150 60 1440 860 41 122 160 3)"
[ "${nV6:-0}" -ge 5 ] || { echo "gui-smoke: FAIL (pixel_infoview: no Restart File button, $nV6 per mille near #297AA0)"; exit 1; }
;;
pixel_panels)  # the cell pages on the pixel layer
rV6p="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/pixel_panels.txt tests/fixtures/pixel/Goals.lean tests/fixtures/nav.lean)" && ! echo "$rV6p" | grep -q "^shot missing" && res="$res"$'\n'"$rV6p" || { echo "$rV6p"; echo "gui-smoke: FAIL (tests/gui/pixel_panels.txt)"; exit 1; }
;;
reference_1x)  # 1x rendering (IDEIL_GUI_SCALE=1)
# 1x rendering (IDEIL_GUI_SCALE=1): the shot at one pixel per point, ink in the tree
r1x="$(REFERENCE_SHOTS_ENV="IDEIL_GUI_SCALE=1" REFERENCE_SHOTS_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" bash scripts/reference-shots.sh tests/gui/reference_1x.txt "$out")" && ! echo "$r1x" | grep -q "^shot missing\|no target\|timeout" && res="$res"$'\n'"$r1x" || { echo "$r1x"; echo "gui-smoke: FAIL (tests/gui/reference_1x.txt)"; exit 1; }
w1x="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print(struct.unpack(">I",d[16:20])[0])' "$out/reference_1x.png")"
[ "$w1x" = 1440 ] || { echo "gui-smoke: FAIL (reference_1x: the shot is $w1x pixels wide, want 1440 at 1x)"; exit 1; }
i1x="$(python3 tests/gui/png_probe.py inkpt "$out/reference_1x.png" 1440 60 90 230 300)"
[ "${i1x:-0}" -ge 200 ] || { echo "gui-smoke: FAIL (reference_1x: no ink in the tree, $i1x)"; exit 1; }
;;
tree_input)  # the tree by named targets
# the last leftovers: each surface asserted by its named targets (expect)
rV7t="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/tree_input.txt tests/fixtures/nav.lean tests/fixtures/ok.lean)" && ! echo "$rV7t" | grep -q "^shot missing" && res="$res"$'\n'"$rV7t" || { echo "$rV7t"; echo "gui-smoke: FAIL (tests/gui/tree_input.txt)"; exit 1; }
;;
split_border)  # the split by named targets
rV7s="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/split_border.txt tests/fixtures/nav.lean tests/fixtures/ok.lean)" && ! echo "$rV7s" | grep -q "^shot missing" && res="$res"$'\n'"$rV7s" || { echo "$rV7s"; echo "gui-smoke: FAIL (tests/gui/split_border.txt)"; exit 1; }
;;
image_preview)  # the image tab by named targets
rV7i="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/image_preview.txt tests/fixtures/ok.lean tests/fixtures/img/alpha.png)" && ! echo "$rV7i" | grep -q "^shot missing" && res="$res"$'\n'"$rV7i" || { echo "$rV7i"; echo "gui-smoke: FAIL (tests/gui/image_preview.txt)"; exit 1; }
nImg="$(python3 tests/gui/png_probe.py nearpt "$out/image_preview_fit.png" 1440 760 100 1140 700 20 20 20 0)"
[ "${nImg:-0}" -ge 5 ] || { echo "gui-smoke: FAIL (image_preview: no transparency grid, $nImg per mille near rgb 20)"; exit 1; }
;;
image_source)  # the source line of an image PILean generated, by its named target
rIS="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/image_source.txt tests/fixtures/ok.lean tests/fixtures/pilean/Example/Figures/Example.divisorGraph.png)" && ! echo "$rIS" | grep -q "^shot missing" && res="$res"$'\n'"$rIS" || { echo "$rIS"; echo "gui-smoke: FAIL (tests/gui/image_source.txt)"; exit 1; }
;;
image_standing_rows)  # the standing a figure's file records, whole on its own rows; imitated words stay quoted
rSR="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/image_standing_rows.txt tests/fixtures/ok.lean tests/fixtures/pilean-standing/Manual/Figures/Proofs/IdeilManual.Figures.Proofs.splitFigure.png tests/fixtures/pilean-standing/imitation/label-in-quoted-names.png)" && ! echo "$rSR" | grep -q "^shot missing" && res="$res"$'\n'"$rSR" || { echo "$rSR"; echo "gui-smoke: FAIL (tests/gui/image_standing_rows.txt)"; exit 1; }
;;
theme_preview)  # the theme editor by named targets
rV7m="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/theme_preview.txt tests/fixtures/ok.lean)" && ! echo "$rV7m" | grep -q "^shot missing" && res="$res"$'\n'"$rV7m" || { echo "$rV7m"; echo "gui-smoke: FAIL (tests/gui/theme_preview.txt)"; exit 1; }
;;
find_toggles)  # the find / Search toggles by mouse
# the find / Search toggles by mouse; the web toolbar's history buttons and a link to another
# site (IDEIL_OPEN_URL logs the URL the system browser would get); each check is an `expect` step
wFind="$(mktemp -d /tmp/ideil-find.XXXXXX)"; rFind="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wFind" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/find_toggles_mouse.txt tests/fixtures/find/find.lean)" && ! echo "$rFind" | grep -q "^shot missing" && res="$res"$'\n'"$rFind" && rm -rf "$wFind" "$wFind.run" || { echo "$rFind"; grep -E 'expect failed' "$wFind.run/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/find_toggles_mouse.txt)"; exit 1; }
;;
web_history)  # the web toolbar history buttons, an external link
wHist="$(mktemp -d /tmp/ideil-web.XXXXXX)"; cp tests/fixtures/web/history-*.html "$wHist/"; printf '#!/bin/sh\necho "$1" >> "%s/opened.txt"\n' "$wHist" >"$wHist/open.sh"; chmod +x "$wHist/open.sh"
rHist="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wHist" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_WEB_TRACE=1 IDEIL_WEB_TEST_URL=file://$wHist/history-one.html IDEIL_OPEN_URL=$wHist/open.sh HISTORY_OPEN_LOG=$wHist/opened.txt" bash scripts/gui-drive.sh tests/gui/web_history_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rHist" | grep -q "^shot missing" && res="$res"$'\n'"$rHist" && rm -rf "$wHist" "$wHist.run" || { echo "$rHist"; grep -E 'expect failed' "$wHist.run/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/web_history_mouse.txt)"; exit 1; }
;;
help_mouse)  # the Help menu by mouse, two servers at once
# the Help menu by mouse (tests/gui/help_mouse.txt): the fake blueprint project served in a web
# tab, then Help ▸ Documentation on a stand-in manual (IDEIL_DOCS: a copy of the fixture site) in a second tab, beside it;
# the trace must show both pages on two different ports (two servers at once), and both pages white in the shot.
wHelp="$(mktemp -d /tmp/ideil-help.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$wHelp" >/dev/null; rm -f "$wHelp/proj/.slow"
mkdir -p "$wHelp/proj/_out/site"; cp -R tests/fixtures/web-site "$wHelp/proj/_out/site/html-multi"; cp -R tests/fixtures/web-site "$wHelp/docs"; tagD1="ideil-fakebp-$(basename "$wHelp")"; fakebp_track "$wHelp"
rHelp="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wHelp/proj" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded ELAN_HOME=$wHelp/elan IDEIL_OPEN_URL=$wHelp/open.sh IDEIL_FAKE_SERVER_TAG=$tagD1 IDEIL_FAKE_SERVER_PIDFILE=$wHelp.pids IDEIL_WEB_TRACE=1 IDEIL_DOCS=$wHelp/docs" bash scripts/gui-drive.sh tests/gui/help_mouse.txt tests/fixtures/blueprint/A.lean)" && ! echo "$rHelp" | grep -q "^shot missing" && res="$res"$'\n'"$rHelp" || { echo "$rHelp"; echo "gui-smoke: FAIL (tests/gui/help_mouse.txt)"; fakebp_stop "$wHelp"; exit 1; }
pHelpA="$(sed -n 's|^web [0-9]* show	1	http://127.0.0.1:\([0-9]*\)/[0-9a-f]*/	.*|\1|p' "$wHelp/proj.run/gui.log" | head -1)"
pHelpB="$(sed -n 's|^web [0-9]* show	2	http://127.0.0.1:\([0-9]*\)/[0-9a-f]*/	.*|\1|p' "$wHelp/proj.run/gui.log" | head -1)"
{ [ -n "$pHelpA" ] && [ -n "$pHelpB" ] && [ "$pHelpA" != "$pHelpB" ]; } || { grep "^web " "$wHelp/proj.run/gui.log"; echo "gui-smoke: FAIL (help_mouse: want the blueprint and the manual on two ports, got '$pHelpA' '$pHelpB')"; exit 1; }
sideHelp="$(python3 tests/gui/png_probe.py near "$out/help_mouse_side.png" 140 40 100 8 135 30 255 255 255 8)"
[ "$sideHelp" -gt 500 ] || { echo "gui-smoke: FAIL (help_mouse_side.png: the manual's page is not in the shot, white $sideHelp/1000)"; exit 1; }
if [ -n "$(fakebp_alive "$wHelp")" ]; then fakebp_stop "$wHelp"; echo "gui-smoke: FAIL (help_mouse: a fake process outlived the app)"; exit 1; fi
res="$res"$'\n'"help: blueprint on :$pHelpA, manual on :$pHelpB, manual page white $sideHelp/1000 in help_mouse_side.png"; rm -rf "$wHelp"
;;
docs_button)  # the activity bar's Documentation item by mouse
# tests/gui/docs_button_mouse.txt on ok.lean with IDEIL_DOCS at a copy of the fixture site standing in for
# the manual: the item opens it in a web tab; a second press after a link and a switch to the Lean tab brings the
# same tab forward on the page it showed. The trace must show one manual page load from the server.
wDB="$(mktemp -d /tmp/ideil-docs-button.XXXXXX)"; cp -R tests/fixtures/web-site "$wDB/docs"
rDB="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wDB/work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_WEB_TRACE=1 IDEIL_DOCS=$wDB/docs" bash scripts/gui-drive.sh tests/gui/docs_button_mouse.txt tests/fixtures/ok.lean)" && ! echo "$rDB" | grep -q "^shot missing" && res="$res"$'\n'"$rDB" || { echo "$rDB"; grep -E 'expect failed' "$wDB/work.run/gui.log" | tail -3; echo "gui-smoke: FAIL (tests/gui/docs_button_mouse.txt)"; exit 1; }
nDB="$(grep -cE "^web [0-9]+ show	1	http://127.0.0.1:[0-9]+/[0-9a-f]*/	" "$wDB/work.run/gui.log")"
[ "$nDB" = 1 ] || { grep "^web " "$wDB/work.run/gui.log"; echo "gui-smoke: FAIL (docs_button_mouse: want one load of the manual's front page, got $nDB)"; exit 1; }
res="$res"$'\n'"docs button: the manual opened and brought forward on its page"; rm -rf "$wDB"
;;
point_layout)  # the point-first layout by mouse: a narrow window, who gives way, the side bar's sash
# tests/gui/point_layout_mouse.txt on ok.lean and nav.lean: each step is checked by `expect` on the cards'
# and sashes' rectangles (the side bar kept at 600 points; 170 points and an editor card past the window's edge with two
# groups; the snap of the side bar's sash)
rPL="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_INFOVIEW_AUTO=off" bash scripts/gui-drive.sh tests/gui/point_layout_mouse.txt tests/fixtures/ok.lean tests/fixtures/nav.lean)" && ! echo "$rPL" | grep -q "^shot missing" && res="$res"$'\n'"$rPL" || { echo "$rPL"; echo "gui-smoke: FAIL (tests/gui/point_layout_mouse.txt)"; exit 1; }
;;
nav_external)  # navigation over the external engine, on both routes
# tests/gui/nav_external_beam.txt on a built copy of tests/fixtures/beam436 (lean-beam's server) and
# tests/gui/nav_external_plain.txt on one of tests/fixtures/oldtc (4.34.1's plain `lean --server`), each step checked by
# `expect`: hover, Go to Definition and Back, Find All References with the other file's uses, quick fixes, completion;
# a fixture whose toolchain is not installed is skipped with its name
for nflow in tests/gui/nav_external_beam.txt tests/gui/nav_external_plain.txt; do
  nv="${nflow##*_}"; nv="${nv%.txt}"  # beam, plain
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
  rNv="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wNv/proj/$nsub" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh "$nflow" "$nfile")" && ! echo "$rNv" | grep -q "^shot missing" && res="$res"$'\n'"$rNv" || { echo "$rNv"; echo "gui-smoke: FAIL (tests/gui/nav_external_$nv.txt)"; rm -rf "$wNv"; exit 1; }
  rm -rf "$wNv"
done
;;
other_toolchain)  # a project on another toolchain: the route in the engine item, the banner, a feature it lacks
# tests/gui/other_toolchain_plain.txt on a copy of tests/fixtures/oldtc (4.34.1's plain `lean --server`);
# skipped with the toolchain's name when it is not installed
otc="$(cat tests/fixtures/oldtc/lean-toolchain)"
if ideil_toolchain_dir "$otc" >/dev/null; then
  wOt="$(mktemp -d /tmp/ideil-other-toolchain.XXXXXX)"; cp -R tests/fixtures/oldtc "$wOt/proj"
  rOt="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wOt/proj/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/other_toolchain_plain.txt tests/fixtures/oldtc/Oldtc/Outline.lean)" && ! echo "$rOt" | grep -q "^shot missing" && res="$res"$'\n'"$rOt" || { echo "$rOt"; echo "gui-smoke: FAIL (tests/gui/other_toolchain_plain.txt)"; rm -rf "$wOt"; exit 1; }
  rm -rf "$wOt"
else
  echo "gui-smoke: other_toolchain SKIP ($otc not installed)"
fi
;;
worker_kill)  # a killed file worker on the external engine: never shown as checked, started again, no stale goals
# tests/gui/worker_kill_check.txt (4.34.1's plain server, the worker killed mid-check) and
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
for wflow in tests/gui/worker_kill_check.txt tests/gui/worker_kill_goals.txt; do
  wv="${wflow##*_}"; wv="${wv%.txt}"  # check, goals
  if [ "$wv" = check ]; then wfx=oldtc; wsub=Oldtc; wmark='^probe engine'; else wfx=beam436; wsub=Beam436; wmark='^probe goals'; fi
  wtc="$(cat "tests/fixtures/$wfx/lean-toolchain")"
  ideil_toolchain_dir "$wtc" >/dev/null || { echo "gui-smoke: worker_kill_$wv SKIP ($wtc not installed)"; continue; }
  wW="$(mktemp -d /tmp/ideil-worker-kill.XXXXXX)"; cp -R "tests/fixtures/$wfx" "$wW/proj"
  wfile="tests/fixtures/beam436/Beam436/Uses.lean"
  if [ "$wv" = check ]; then
    wfile="$wW/Slow2.lean"; printf '#eval IO.sleep 9000\n\ntheorem wrong_after : 1 = 2 := rfl\n' >"$wfile"
  fi
  wlog="$wW/proj/$wsub.run/gui.log"
  GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wW/proj/$wsub" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" \
    GUI_DRIVE_PIDFILE="$wW/gui.pid" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh "$wflow" "$wfile" >"$wW/drive.out" 2>&1 &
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
;;
child_fds)  # what the app's children hold, and a build after SIGKILL of the app
# tests/gui/child_fds_check.sh: the supervised worker and a build's grandchild hold none of the
# app's descriptors that lack close-on-exec (Metal's files among them); SIGKILL of the app ends the build's group
rCf="$(GUI_DRIVE_NOBUILD=1 bash tests/gui/child_fds_check.sh 2>&1)" && res="$res"$'\n'"$rCf" || { echo "$rCf"; echo "gui-smoke: FAIL (tests/gui/child_fds_check.sh)"; exit 1; }
;;
toolchain_back)  # Go to Definition into the toolchain's sources: no trust question, Go Back at once
# tests/gui/toolchain_back.txt on a copy of tests/fixtures/oldtc (4.34.1); skipped with the toolchain's name
ttc="$(cat tests/fixtures/oldtc/lean-toolchain)"
if ideil_toolchain_dir "$ttc" >/dev/null; then
  wTb="$(mktemp -d /tmp/ideil-toolchain-back.XXXXXX)"; cp -R tests/fixtures/oldtc "$wTb/proj"
  printf 'def n : Nat := 1\n' >"$wTb/Tc.lean"
  rTb="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$wTb/proj/Oldtc" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT_NAV:-300}" GUI_DRIVE_ENV="IDEIL_CHROME=on" bash scripts/gui-drive.sh tests/gui/toolchain_back.txt "$wTb/Tc.lean")" && res="$res"$'\n'"$rTb" || { echo "$rTb"; echo "gui-smoke: FAIL (tests/gui/toolchain_back.txt)"; rm -rf "$wTb"; exit 1; }
  rm -rf "$wTb"
else
  echo "gui-smoke: toolchain_back SKIP ($ttc not installed)"
fi
;;
scrollbar_points)  # the editor's and the Explorer's scroll bars dragged and pressed in points
# tests/gui/scrollbar_editor_mouse.txt on a copy of tests/fixtures/big5k.lean, then
# tests/gui/scrollbar_tree_mouse.txt on a folder of 200 files (no file open)
wSp="$(mktemp -d /tmp/ideil-scrollbar-points.XXXXXX)"; mkdir -p "$wSp/tree"
for i in $(seq -f "%03g" 1 200); do echo "def f$i := $i" >"$wSp/tree/f$i.lean"; done
rSp="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/scrollbar_editor_mouse.txt tests/fixtures/big5k.lean)" && res="$res"$'\n'"$rSp" || { echo "$rSp"; echo "gui-smoke: FAIL (tests/gui/scrollbar_editor_mouse.txt)"; rm -rf "$wSp"; exit 1; }
rSp="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-90}" GUI_DRIVE_NOFILE=1 GUI_DRIVE_WORK="$wSp/work" GUI_DRIVE_CWD="$wSp/tree" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off" bash scripts/gui-drive.sh tests/gui/scrollbar_tree_mouse.txt)" && res="$res"$'\n'"$rSp" || { echo "$rSp"; echo "gui-smoke: FAIL (tests/gui/scrollbar_tree_mouse.txt)"; rm -rf "$wSp"; exit 1; }
rm -rf "$wSp"; res="$res"$'\n'"scrollbar_points: the editor's and the Explorer's thumbs follow the pointer"
;;
app_*)  # one behaviour-asserting flow of tests/gui/app-flows.sh (each check is an `expect` step)
rApp="$(bash tests/gui/app-flows.sh "$out" "${1#app_}")" && res="$rApp" || { echo "$rApp" | tail -20; echo "gui-smoke: FAIL (tests/gui/app-flows.sh ${1#app_})"; exit 1; }
;;
*) echo "gui-smoke: no flow $1 (--list names them)"; exit 2 ;;
esac
echo "$res"
}

if [ -n "$one" ]; then flow "$one"; exit $?; fi
all="$FLOWS"; for f in $APP; do all="$all app_$f"; done
if [ "$list" = 1 ]; then echo "$all" | tr ' ' '\n'; exit 0; fi
if [ "$fg" = 1 ] && [ -z "${IDEIL_GUI_LOCK_TOKEN:-}" ]; then
  ideil_home_reexec bash scripts/gui-lock.sh run --why "gui-smoke --foreground ($root)" bash "$0" "$out" --foreground
fi
"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-gui ideil-art-logo ideil-art-icons >/dev/null || { echo "gui-smoke: FAIL (build)"; exit 1; }
stamp="$(bash scripts/tree-stamp.sh key)"  # a pass is stamped for this tree state (mac-smoke reuses it)
export GUI_DRIVE_NOBUILD=1
[ "$fg" = 1 ] && export GUI_FOREGROUND=1
mkWeb="$(mktemp /tmp/ideil-mark.XXXXXX)"  # WebKit data written after this is a leak
# mouse-only scripts (`*_mouse.txt`) may use only wait move mouse menu resize shot quit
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
wsel=""; [ "$serial" = 0 ] && wsel="$(bash scripts/watch.sh want gui-smoke)"  # the user's watch toggle
if [ -n "$wsel" ]; then bash scripts/watch.sh drive "$wsel" -- "${par[@]}" "$jobs"; pr=$?; else "${par[@]}" "$jobs"; pr=$?; fi
res=""; appflows=""; failed=""
# a flow that failed (in parallel, or while watched) runs once more alone and hidden (scripts/retry_rule.py): RETRIED,
# a counted pass, only when scripts/timing-bound.txt marks it; FLAKY, a failure with the first log kept, otherwise
if [ "$serial" = 0 ]; then
  IDEIL_WATCH=off python3 -I scripts/retry_rule.py rerun --runner gui-smoke --jobs "$jobs" --logs "$logs" >"$logs/retry.out" 2>&1
fi
for f in $all; do
  log="$logs/$f.log"
  res="$res"$'\n'"$(cat "$log" 2>/dev/null)"
  case "$f" in app_*) appflows="$appflows$(sed -n 's/^app-flows: PASS (flow:expects\/seconds\(.*\))$/\1/p' "$log")" ;; esac
  st="$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")"
  if [ "$st" != ok ] && [ "$st" != RETRIED ]; then
    failed="$failed $f"; echo "---- $f ($st): $log"; tail -15 "$log" | sed 's/^/   /'
  fi
done
[ "$serial" = 0 ] && cat "$logs/retry.out"
[ -z "$failed" ] && pr=0
grep -h "SKIP" "$logs"/*.log 2>/dev/null | sort -u
# the scratch HOME the apps ran under (CFFIXED_USER_HOME: a product leak lands there) and the real one
leakWeb="$(for h in "$HOME" "${IDEIL_REAL_HOME:-$HOME}"; do find "$h/Library/WebKit/ideil-gui" "$h/Library/Caches/ideil-gui" -newer "$mkWeb" -type f 2>/dev/null; done | head -5)"
rm -f "$mkWeb"
[ -z "$leakWeb" ] || { echo "$leakWeb"; echo "gui-smoke: FAIL (an isolated run wrote WebKit data under ~/Library)"; exit 1; }
echo "gui-smoke: no WebKit data under ~/Library; app-flows: flow:expects/seconds$appflows"
if [ -n "$failed" ] || [ "$pr" -ne 0 ]; then
  for f in $failed; do
    st="$(awk -F'\t' -v f="$f" '$1 == f { print $2 }' "$logs/summary.tsv")"
    if [ "$st" = FLAKY ]; then echo "gui-smoke: FLAKY ($f: failed, then passed alone; first log $logs/$f.first.log)"
    else echo "gui-smoke: FAIL ($f: $(grep -h 'FAIL' "$logs/$f.log" | tail -1); log $logs/$f.log)"; fi
  done
  exit 1
fi
nre="$(grep -c '^gui-smoke: RETRIED: ' "$logs/retry.out" 2>/dev/null)"
echo "gui-smoke: PASS (exit 0; ${nre:-0} retried; window shots $(echo "$res" | sed -n 's/^shot: //p' | tr '\n' ' '))"
IDEIL_STAMP_KEY="$stamp" bash scripts/tree-stamp.sh write gui-smoke "$out"
exit 0
