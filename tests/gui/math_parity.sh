#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The pixel comparison of formulas drawn by LeAnTeX with the same formulas drawn by KaTeX in WebKit
# (the math preview's two engines, docs/decisions/WP7-TX4-lean-math.md): the fixtures
# tests/fixtures/math/PathsOnly.lean (every kind of path of the display list alone), Paths.lean and
# PathsB.lean (the same with glyphs and rules around them) are shot with IDEIL_MATH_ENGINE=katex
# and =lean, in a 900 × 560 point window at IDEIL_GUI_SCALE=1 and 2, as hidden background
# instances (no GUI lock), and each pair is compared by
# tests/gui/math_parity.py (per formula: the share of ink pixels without a match within a device
# pixel: at most 1.5 % for the paths alone, 3 % (2x) and 5 % (1x) with the glyphs around them).
#   bash tests/gui/math_parity.sh [out-dir]    exit 0 on PASS, 1 on a difference or a failed run
# Shell, not Lean: it runs the built app from outside and compares its shots with a Python probe.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "math-parity: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-math-parity.$(basename "$root")}"
rm -rf "$out"; mkdir -p "$out"
bad=0
# shot FIXTURE N ENGINE SCALE: one run of the step script, its shot at $out/<fixture>-<engine>-<scale>.png
shot() {
  local dir="$out/$1-$3-$4"
  sed "s/MATH_N/$2/" tests/gui/math_parity_mouse.txt > "$out/$1-$2.txt"
  GUI_DRIVE_NOBUILD=1 GUI_DRIVE_OUT="$dir" GUI_DRIVE_TIMEOUT=90 \
    GUI_DRIVE_ENV="IDEIL_MATH_PREVIEW=on IDEIL_MATH_ENGINE=$3 IDEIL_GUI_SCALE=$4" \
    bash scripts/gui-drive.sh "$out/$1-$2.txt" "tests/fixtures/math/$1.lean" > "$dir.log" 2>&1 &&
    [ -f "$dir/parity.png" ] || { echo "math-parity: FAIL (run $1 $3 at ${4}x, $dir.log)"; return 1; }
}
# fixture, formulas, tolerance at 1x and at 2x: the paths alone (PathsOnly: their glyphs are
# phantoms), then with their glyphs, where WebKit places glyphs at fractions of a device pixel and
# IDEiL's atlas on whole ones (a pixel's worth of shape at 1x)
for f in "PathsOnly 4 0.015 0.015" "Paths 2 0.05 0.03" "PathsB 4 0.05 0.03"; do
  set -- $f
  for s in 1 2; do
    tol=$3; [ "$s" = 2 ] && tol=$4
    shot "$1" "$2" katex "$s" && shot "$1" "$2" lean "$s" || { bad=1; continue; }
    # the formulas' column band (past the comment's `/-!`, the blocks indented four cells) and rows
    # (the text area), in device pixels
    r="$(python3 -I tests/gui/math_parity.py "$out/$1-katex-$s/parity.png" "$out/$1-lean-$s/parity.png" \
      --x0 $((322 * s)) --x1 $((880 * s)) --y0 $((60 * s)) --y1 $((520 * s)) --min-gap $((12 * s)) \
      --reach "$s" --tol "$tol")" || bad=1
    echo "$r" | sed "s/^/$1 ${s}x: /"
  done
done
[ $bad = 0 ] && echo "math-parity: PASS" || { echo "math-parity: FAIL"; exit 1; }
