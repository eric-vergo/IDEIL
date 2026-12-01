#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Build the test-only window and layer probe tests/tools/layerdump/layerdump.m into a dylib at
# .lake/build/tools/layerdump.dylib (or the path given), outside `lake build` and never linked into
# IDEiL; it is loaded only by DYLD_INSERT_LIBRARIES into a test run (tests/gui/flicker_run.sh).
# Skips the build when the dylib is newer than the source.
#   bash tests/tools/layerdump/build.sh [<out>]   prints the dylib's path; exit 1 when clang fails
# Shell, not Lean: it runs the system's clang, which Lake does not drive for test-only tools.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../../.." && pwd)"
out="${1:-$root/.lake/build/tools/layerdump.dylib}"; src="$here/layerdump.m"
mkdir -p "$(dirname "$out")"
if [ ! -f "$out" ] || [ "$src" -nt "$out" ]; then
  cc -Werror -Wall -fobjc-arc -dynamiclib -o "$out" "$src" \
    -framework AppKit -framework QuartzCore -framework OpenGL >&2 || { echo "layerdump build: FAIL" >&2; exit 1; }
fi
echo "$out"
