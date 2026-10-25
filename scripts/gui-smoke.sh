#!/usr/bin/env bash
# WP-14 GUI smoke test (macOS with a display). Builds ideil-gui and opens a copy of
# tests/fixtures/ok.lean in a real raylib window with IDEIL_GUI_DEMO=1 (scripted keys: type a
# comment at the end, move into the proof, F9 for the infoview). The app saves its own
# canvas as a PNG after GUI_SMOKE_SHOT_MS and closes itself after GUI_SMOKE_QUIT_MS; we also try
# `screencapture` (needs Screen Recording permission for the terminal; best effort).
# PASS: the process stayed up until its own quit, exited 0, and wrote a non-empty PNG.
# Usage: bash scripts/gui-smoke.sh [canvas.png]   (default /tmp/ideil-gui.png)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
# shellcheck disable=SC1091
source scripts/env.sh
out="${1:-/tmp/ideil-gui.png}"
screen="${out%.png}-screen.png"
shot_ms="${GUI_SMOKE_SHOT_MS:-8000}"
quit_ms="${GUI_SMOKE_QUIT_MS:-10000}"
[ "$(uname -s)" = "Darwin" ] || { echo "gui-smoke: SKIP (not macOS)"; exit 0; }
lake build ideil-gui >/dev/null || { echo "gui-smoke: FAIL (build)"; exit 1; }
work="$(mktemp -d)"
cp tests/fixtures/ok.lean "$work/ok.lean"
log="$work/gui.log"
rm -f "$out" "$screen"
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
wait "$pid"; code=$?
rm -rf "$work"
if [ "$code" -ne 0 ]; then echo "gui-smoke: FAIL (exit code $code)"; exit 1; fi
if [ ! -s "$out" ]; then echo "gui-smoke: FAIL (no canvas PNG at $out)"; exit 1; fi
if [ -s "$screen" ]; then extra="; screen capture $screen"
else extra="; screencapture unavailable (no Screen Recording permission?)"; fi
echo "gui-smoke: PASS (window up ${quit_ms} ms, exit 0; canvas $out$extra)"
exit 0
