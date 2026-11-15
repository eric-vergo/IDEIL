#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the test-only window recorder tests/tools/wincap/wincap.swift with the installed swiftc into
# .lake/build/tools/wincap (or the path given), outside `lake build` and never linked into IDEiL.
# Skips the build when the binary is newer than the source.
#   bash tests/tools/wincap/build.sh [<out>]      prints the binary's path; exit 1 when swiftc fails
# Shell, not Lean: it runs the Swift compiler, which Lake does not drive.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../../.." && pwd)"
out="${1:-$root/.lake/build/tools/wincap}"; src="$here/wincap.swift"
mkdir -p "$(dirname "$out")"
if [ ! -x "$out" ] || [ "$src" -nt "$out" ]; then
  swiftc -O -parse-as-library -warnings-as-errors -o "$out" "$src" \
    -framework ScreenCaptureKit -framework CoreMedia -framework AppKit >&2 || { echo "wincap build: FAIL" >&2; exit 1; }
fi
echo "$out"
