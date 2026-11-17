#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The pixel comparison of formulas drawn by LeAnTeX with the same formulas drawn by KaTeX in WebKit
# (docs/decisions/WP7-TX4-lean-math.md), against stored KaTeX shots so that it needs no web view: the
# fixtures tests/fixtures/math/PathsOnly.lean (every kind of path of the display list alone), Paths.lean and
# PathsB.lean (the same with glyphs and rules around them) and Unicode.lean (characters KaTeX's fonts lack,
# drawn in the font that has them) are shot in a 900 x 560 point window at IDEIL_GUI_SCALE=1 and 2, as
# hidden background instances (no GUI lock), and each shot is compared by
# tests/gui/math_parity.py with the stored KaTeX shot of the same fixture and scale,
# tests/fixtures/math/katex-ref/<fixture>-<scale>x.png (per formula: the share of ink pixels without a
# match within a device pixel: at most 1.5 % for the paths alone, 3 % (2x) and 5 % (1x) with glyphs, more
# for characters drawn in another font than WebKit's, below).
#   bash tests/gui/math_parity.sh [out-dir]   exit 0 on PASS, 1 on a difference or a failed run, 2 when
#        out-dir exists and is not a folder this script made (it holds .math-parity-out): the script
#        empties only such a folder, never one it did not make (a typo cannot delete the user's files)
#   bash tests/gui/math_parity.sh --regen     refuses (exit 2): the references were shot with KaTeX in the
#        web view that IDEiL does not have; tests/fixtures/math/katex-ref/SOURCE.txt says how and when. New
#        references need KaTeX 0.19.1 in a browser, outside IDEiL.
# Shell, not Lean: it runs the built app from outside and compares its shots with a Python probe.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "math-parity: SKIP (not macOS)"; exit 0; }
ref=tests/fixtures/math/katex-ref
if [ "${1:-}" = "--regen" ]; then
  echo "math-parity: --regen is no longer possible: the stored references were shot with KaTeX in IDEiL's web" \
    "view, which was removed (LeAnTeX is the only math engine). How they were made: $ref/SOURCE.txt:" >&2
  sed 's/^/  /' "$ref/SOURCE.txt" >&2
  exit 2
fi
out="${1:-/tmp/ideil-math-parity.$(basename "$root")}"
mark=.math-parity-out
# the output folder: made here (with the mark), or emptied when an earlier run made it; anything else
# (a folder or file without the mark, a link) is refused before anything is deleted
if [ -L "$out" ] || { [ -e "$out" ] && [ ! -f "$out/$mark" ]; }; then
  echo "math-parity: refused: $out exists and was not made by this script (no $mark in it)" >&2
  exit 2
fi
rm -rf "$out"; mkdir -p "$out" && : > "$out/$mark" || { echo "math-parity: FAIL (cannot make $out)"; exit 2; }
bad=0
# shot FIXTURE N SCALE: one run of the step script, its shot at $out/<fixture>-<scale>/parity.png
shot() {
  local dir="$out/$1-$3"
  sed "s/MATH_N/$2/" tests/gui/math_parity_mouse.txt > "$out/$1-$2.txt"
  GUI_DRIVE_NOBUILD=1 GUI_DRIVE_OUT="$dir" GUI_DRIVE_TIMEOUT=90 \
    GUI_DRIVE_ENV="IDEIL_MATH_PREVIEW=on IDEIL_GUI_SCALE=$3" \
    bash scripts/gui-drive.sh "$out/$1-$2.txt" "tests/fixtures/math/$1.lean" > "$dir.log" 2>&1 &&
    [ -f "$dir/parity.png" ] || { echo "math-parity: FAIL (run $1 at ${3}x, $dir.log)"; return 1; }
}
# fixture, formulas, tolerance at 1x and at 2x: the paths alone (PathsOnly: their glyphs are
# phantoms), then with their glyphs, where WebKit places glyphs at fractions of a device pixel and
# IDEiL's atlas on whole ones (a pixel's worth of shape at 1x); Unicode's characters come from
# another font than WebKit's (CoreText's cascade from the KaTeX face; WebKit tries KaTeX's CSS font
# list first), so their shapes differ while their places match: measured 5.9 % (1x) and 14.3 % (2x)
# at worst, and 55 % with KaTeX's stand-in advances (the glyphs overlapping)
fixtures=("PathsOnly 4 0.015 0.015" "Paths 2 0.05 0.03" "PathsB 4 0.05 0.03" "Unicode 3 0.08 0.18")
for f in "${fixtures[@]}"; do
  set -- $f
  for s in 1 2; do
    tol=$3; [ "$s" = 2 ] && tol=$4
    [ -f "$ref/$1-${s}x.png" ] || { echo "math-parity: FAIL (no reference $ref/$1-${s}x.png)"; bad=1; continue; }
    shot "$1" "$2" "$s" || { bad=1; continue; }
    # the formulas' column band (past the comment's `/-!`, the blocks indented four cells) and rows
    # (the text area), in device pixels
    r="$(python3 -I tests/gui/math_parity.py "$ref/$1-${s}x.png" "$out/$1-$s/parity.png" \
      --x0 $((322 * s)) --x1 $((880 * s)) --y0 $((60 * s)) --y1 $((520 * s)) --min-gap $((12 * s)) \
      --reach "$s" --tol "$tol")" || bad=1
    echo "$r" | sed "s/^/$1 ${s}x: /"
  done
done
[ $bad = 0 ] && echo "math-parity: PASS" || { echo "math-parity: FAIL"; exit 1; }
