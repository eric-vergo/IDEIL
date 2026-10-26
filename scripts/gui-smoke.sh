#!/usr/bin/env bash
# WP-14 GUI smoke test (macOS with a display). Builds ideil-gui and opens a copy of
# tests/fixtures/ok.lean in a real raylib window with IDEIL_GUI_DEMO=1 (IdeilGui/Demo.lean: type
# a comment with `\alpha` at the end, move into the proof, F9 infoview, Ctrl-B twice, F1 palette
# and Esc, Ctrl-= / Ctrl-- zoom). The app saves its own canvas as a PNG after GUI_SMOKE_SHOT_MS;
# after GUI_SMOKE_QUIT_MS it presses its close button once (the dirty buffer asks) and confirms
# with Ctrl-Q, so a 0 exit means the closeRequest -> confirm -> quit path ran. We also try
# `screencapture` (needs Screen Recording permission for the terminal; best effort), of the
# whole screen and of the window alone (WP3-U1: decorations are not in the canvas PNG). The window
# title is asserted on the stub backend (LeanTests/GuiFeatures.lean, "demo: title shows dirty").
# PASS: the process stayed up until its own quit, exited 0 within 20 s of it, and wrote a PNG.
# Usage: bash scripts/gui-smoke.sh [canvas.png]   (default /tmp/ideil-gui.png)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
# shellcheck disable=SC1091
source scripts/env.sh
out="${1:-/tmp/ideil-gui.png}"
screen="${out%.png}-screen.png"
window="${out%.png}-window.png"
shot_ms="${GUI_SMOKE_SHOT_MS:-8000}"
quit_ms="${GUI_SMOKE_QUIT_MS:-10000}"
[ "$(uname -s)" = "Darwin" ] || { echo "gui-smoke: SKIP (not macOS)"; exit 0; }
lake build ideil-gui >/dev/null || { echo "gui-smoke: FAIL (build)"; exit 1; }
work="$(mktemp -d)"
cp tests/fixtures/ok.lean "$work/ok.lean"
log="$work/gui.log"
rm -f "$out" "$screen" "$window"
IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_GUI_DEMO=1 IDEIL_GUI_SHOT="$out" IDEIL_GUI_SHOT_MS="$shot_ms" \
  IDEIL_GUI_QUIT_MS="$quit_ms" ./.lake/build/bin/ideil-gui "$work/ok.lean" >"$log" 2>&1 &
pid=$!
sleep $(( shot_ms / 1000 ))
if ! kill -0 "$pid" 2>/dev/null; then
  wait "$pid"; code=$?
  echo "gui-smoke: FAIL (ideil-gui exited early, code $code)"; grep -v Connection "$log" | head -20
  rm -rf "$work"; exit 1
fi
screencapture -x "$screen" 2>/dev/null || true
# WP3-U1: the canvas PNG has the cells only; the decorations (pane lines, tab boxes) are drawn
# over it in window points. Best effort: capture just the window (bounds from System Events,
# which needs Accessibility permission; the capture needs Screen Recording permission).
bounds="$(osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid) to get {position, size} of window 1" 2>/dev/null | tr -d ' ')"
if [ -n "$bounds" ]; then screencapture -x -R"$bounds" "$window" 2>/dev/null || true; fi
# watchdog: the close + confirm must end the process
( sleep $(( (quit_ms - shot_ms) / 1000 + 20 )); kill "$pid" 2>/dev/null ) &
dog=$!
wait "$pid"; code=$?
kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
rm -rf "$work"
if [ "$code" -ne 0 ]; then echo "gui-smoke: FAIL (exit code $code)"; exit 1; fi
if [ ! -s "$out" ]; then echo "gui-smoke: FAIL (no canvas PNG at $out)"; exit 1; fi
if [ -s "$screen" ]; then extra="; screen capture $screen"
else extra="; screencapture unavailable (no Screen Recording permission?)"; fi
if [ -s "$window" ]; then extra="$extra; window capture $window"; fi
echo "gui-smoke: PASS (window up ${quit_ms} ms, exit 0; canvas $out$extra)"
exit 0
