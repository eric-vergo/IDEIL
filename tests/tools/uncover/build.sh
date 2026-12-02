#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the test-only program tests/tools/uncover/uncover.m against the built Metal backend
# (.lake/build/c/libideil_r_metal.a, and libideil_native.a for its image decoder) into
# .lake/build/tools/uncover (or the path given), outside `lake build` and never linked into IDEiL.
# Rebuilds when the source or an archive is newer than the binary.
#   bash tests/tools/uncover/build.sh [<out>]   prints the binary's path; exit 1 when an archive is
#                                               missing (lake build ideil-gui) or clang fails
# Shell, not Lean: it runs the system's clang, which Lake does not drive for test-only tools.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../../.." && pwd)"
out="${1:-$root/.lake/build/tools/uncover}"; src="$here/uncover.m"
r="$root/.lake/build/c/libideil_r_metal.a"; n="$root/.lake/build/c/libideil_native.a"
[ -f "$r" ] && [ -f "$n" ] || { echo "uncover build: no $r or $n (lake build ideil-gui)" >&2; exit 1; }
mkdir -p "$(dirname "$out")"
if [ ! -x "$out" ] || [ "$src" -nt "$out" ] || [ "$r" -nt "$out" ] || [ "$n" -nt "$out" ]; then
  cc -Werror -Wall -fobjc-arc -o "$out" "$src" "$r" "$n" -framework AppKit -framework QuartzCore \
    -framework Metal -framework ImageIO -framework IOSurface -framework CoreGraphics >&2 ||
    { echo "uncover build: FAIL" >&2; exit 1; }
fi
echo "$out"
