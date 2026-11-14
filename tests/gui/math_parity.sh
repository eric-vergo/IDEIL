#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The pixel comparison of formulas drawn by LeAnTeX with the same formulas drawn by KaTeX in WebKit
# (docs/decisions/WP7-TX4-lean-math.md), against stored KaTeX shots so that it needs no web view: the
# fixtures tests/fixtures/math/PathsOnly.lean (every kind of path of the display list alone), Paths.lean and
# PathsB.lean (the same with glyphs and rules around them) and Unicode.lean (characters KaTeX's fonts lack,
# drawn in the font that has them) are shot with IDEIL_MATH_ENGINE=lean in a 900 x 560 point window at
# IDEIL_GUI_SCALE=1 and 2, as hidden background instances (no GUI lock), and each shot is compared by
# tests/gui/math_parity.py with the stored KaTeX shot of the same fixture and scale,
# tests/fixtures/math/katex-ref/<fixture>-<scale>x.png (per formula: the share of ink pixels without a
# match within a device pixel: at most 1.5 % for the paths alone, 3 % (2x) and 5 % (1x) with glyphs, more
# for characters drawn in another font than WebKit's, below).
#   bash tests/gui/math_parity.sh [out-dir]          exit 0 on PASS, 1 on a difference or a failed run
#   bash tests/gui/math_parity.sh --regen [out-dir]  shoot every fixture with IDEIL_MATH_ENGINE=katex (the web
#        view must be there) and store the shots as the references, with the KaTeX version that drew them
#        (vendor/katex/katex.min.js) and the commit in tests/fixtures/math/katex-ref/SOURCE.txt
# Shell, not Lean: it runs the built app from outside and compares its shots with a Python probe.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "math-parity: SKIP (not macOS)"; exit 0; }
regen=0; [ "${1:-}" = "--regen" ] && { regen=1; shift; }
out="${1:-/tmp/ideil-math-parity.$(basename "$root")}"
ref=tests/fixtures/math/katex-ref
rm -rf "$out"; mkdir -p "$out"
bad=0
# shot FIXTURE N ENGINE SCALE: one run of the step script, its shot at $out/<fixture>-<engine>-<scale>/parity.png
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
# IDEiL's atlas on whole ones (a pixel's worth of shape at 1x); Unicode's characters come from
# another font than WebKit's (CoreText's cascade from the KaTeX face; WebKit tries KaTeX's CSS font
# list first), so their shapes differ while their places match: measured 5.9 % (1x) and 14.3 % (2x)
# at worst, and 55 % with KaTeX's stand-in advances (the glyphs overlapping)
fixtures=("PathsOnly 4 0.015 0.015" "Paths 2 0.05 0.03" "PathsB 4 0.05 0.03" "Unicode 3 0.08 0.18")
if [ $regen = 1 ]; then
  mkdir -p "$ref"
  for f in "${fixtures[@]}"; do
    set -- $f
    for s in 1 2; do
      shot "$1" "$2" katex "$s" && cp "$out/$1-katex-$s/parity.png" "$ref/$1-${s}x.png" || bad=1
    done
  done
  ver="$(grep -o 'version:"[0-9.]*"' vendor/katex/katex.min.js | head -1 | sed 's/version:"\(.*\)"/\1/')"
  printf '%s\n' "KaTeX ${ver:-unknown} in WebKit (IDEIL_MATH_ENGINE=katex), drawn by tests/gui/math_parity.sh --regen" \
    "at IDEiL commit $(git rev-parse --short HEAD), 900 x 560 points, IDEIL_GUI_SCALE=1 and 2." > "$ref/SOURCE.txt"
  [ $bad = 0 ] && echo "math-parity: references written ($ref, KaTeX ${ver:-unknown})" || { echo "math-parity: FAIL (regen)"; exit 1; }
  exit 0
fi
for f in "${fixtures[@]}"; do
  set -- $f
  for s in 1 2; do
    tol=$3; [ "$s" = 2 ] && tol=$4
    [ -f "$ref/$1-${s}x.png" ] || { echo "math-parity: FAIL (no reference $ref/$1-${s}x.png)"; bad=1; continue; }
    shot "$1" "$2" lean "$s" || { bad=1; continue; }
    # the formulas' column band (past the comment's `/-!`, the blocks indented four cells) and rows
    # (the text area), in device pixels
    r="$(python3 -I tests/gui/math_parity.py "$ref/$1-${s}x.png" "$out/$1-lean-$s/parity.png" \
      --x0 $((322 * s)) --x1 $((880 * s)) --y0 $((60 * s)) --y1 $((520 * s)) --min-gap $((12 * s)) \
      --reach "$s" --tol "$tol")" || bad=1
    echo "$r" | sed "s/^/$1 ${s}x: /"
  done
done
[ $bad = 0 ] && echo "math-parity: PASS" || { echo "math-parity: FAIL"; exit 1; }
